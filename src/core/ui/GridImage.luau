--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/GridImage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A grid of lines, one between every two cells of an image of imageWidth by imageHeight, or one every few cells where
-- they'd be closer than 10.
local Class = require("../java/Class")
local Element = require("../arc/scene/Element")
local Fill = require("../arc/graphics/g2d/Fill")
local Num = require("../java/Num")

local f32, toInt = Num.f32, Num.toInt

local GridImage: any = setmetatable({}, Element)
GridImage.__index = GridImage
GridImage.__newindex = Element.__newindex

export type GridImage = any

function GridImage.construct(self: any, w: number, h: number)
	Element.construct(self)
	self.imageWidth = w
	self.imageHeight = h
end

function GridImage.new(w: number, h: number): GridImage
	local self = setmetatable({}, GridImage)
	GridImage.construct(self, w, h)
	return self
end

function GridImage.draw(self: GridImage)
	local xspace = f32(self:getWidth() / self.imageWidth)
	local yspace = f32(self:getHeight() / self.imageHeight)
	local s = 1

	local minspace = 10

	local jumpx = toInt(f32(Num.max(minspace, xspace) / xspace))
	local jumpy = toInt(f32(Num.max(minspace, yspace) / yspace))

	for x = 0, self.imageWidth, jumpx do
		Fill.crect(
			toInt(f32(f32(self.x + f32(xspace * x)) - s)),
			self.y - s,
			2,
			self:getHeight() + (if x == self.imageWidth then 1 else 0)
		)
	end

	for y = 0, self.imageHeight, jumpy do
		Fill.crect(self.x - s, toInt(f32(f32(self.y + f32(y * yspace)) - s)), self:getWidth(), 2)
	end
end

function GridImage.setImageSize(self: GridImage, w: number, h: number)
	self.imageWidth = w
	self.imageHeight = h
end

Class.define(GridImage, {
	name = "mindustry.ui.GridImage",
	kind = "class",
	super = "arc.scene.Element",
	opaque = true,
})

return table.freeze(GridImage) :: any
