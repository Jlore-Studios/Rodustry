--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/GridImage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an element is a plain table with its bounds, not a scene's.

-- A grid of lines, one between every two cells of an image of imageWidth by imageHeight, or one every few cells where
-- they'd be closer than 10. setBounds is Element's, and draw() draws with Fill.
local Fill = require("../arc/graphics/g2d/Fill")
local Num = require("../java/Num")

local f32, toInt = Num.f32, Num.toInt

local GridImage = {}
GridImage.__index = GridImage

export type GridImage = typeof(setmetatable(
	{} :: { imageWidth: number, imageHeight: number, x: number, y: number, width: number, height: number },
	GridImage
))

function GridImage.new(w: number, h: number): GridImage
	return setmetatable({ imageWidth = w, imageHeight = h, x = 0, y = 0, width = 0, height = 0 }, GridImage)
end

function GridImage.setBounds(self: GridImage, x: number, y: number, width: number, height: number)
	self.x = f32(x)
	self.y = f32(y)
	self.width = f32(width)
	self.height = f32(height)
end

function GridImage.draw(self: GridImage)
	local xspace = f32(self.width / self.imageWidth)
	local yspace = f32(self.height / self.imageHeight)
	local s = 1

	local minspace = 10

	local jumpx = toInt(f32(Num.max(minspace, xspace) / xspace))
	local jumpy = toInt(f32(Num.max(minspace, yspace) / yspace))

	for x = 0, self.imageWidth, jumpx do
		Fill.crect(
			toInt(f32(f32(self.x + f32(xspace * x)) - s)),
			self.y - s,
			2,
			self.height + (if x == self.imageWidth then 1 else 0)
		)
	end

	for y = 0, self.imageHeight, jumpy do
		Fill.crect(self.x - s, toInt(f32(f32(self.y + f32(y * yspace)) - s)), self.width, 2)
	end
end

function GridImage.setImageSize(self: GridImage, w: number, h: number)
	self.imageWidth = w
	self.imageHeight = h
end

return GridImage
