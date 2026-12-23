--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/PixmapRegion.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads that differ in how many arguments they take are one method.

-- Defines a region of a pixmap, like a TextureRegion.
local Pixmaps = require("../Pixmaps")

local PixmapRegion = {}
PixmapRegion.__index = PixmapRegion

export type PixmapRegion = typeof(setmetatable(
	{} :: { pixmap: any, x: number, y: number, width: number, height: number },
	PixmapRegion
))

-- new(pixmap): all of it. new(pixmap, x, y, width, height).
function PixmapRegion.new(pixmap: any, x: number?, y: number?, width: number?, height: number?): PixmapRegion
	local self = setmetatable({ pixmap = pixmap, x = 0, y = 0, width = 0, height = 0 }, PixmapRegion)
	return self:set(pixmap, x, y, width, height)
end

-- Returns the RGBA value at a region position. get(x, y, color) also sets the color to it.
function PixmapRegion.get(self: PixmapRegion, x: number, y: number, color: any?): number
	local c = self.pixmap:get(self.x + x, self.y + y)
	if color ~= nil then
		color:setInt(c)
	end
	return c
end

-- Returns the RGBA value at a region position without bounds checks.
function PixmapRegion.getRaw(self: PixmapRegion, x: number, y: number): number
	return self.pixmap:getRaw(self.x + x, self.y + y)
end

-- Returns the alpha value at a region position, 0 - 255.
function PixmapRegion.getA(self: PixmapRegion, x: number, y: number): number
	return self.pixmap:getA(self.x + x, self.y + y)
end

-- set(pixmap): all of it. set(pixmap, x, y, width, height).
function PixmapRegion.set(
	self: PixmapRegion,
	pixmap: any,
	x: number?,
	y: number?,
	width: number?,
	height: number?
): PixmapRegion
	self.pixmap = pixmap
	self.x = x or 0
	self.y = y or 0
	self.width = width or pixmap.width
	self.height = height or pixmap.height
	return self
end

-- crop(): allocates a new pixmap based on this region data. crop(x, y, width, height): with specific offsets.
function PixmapRegion.crop(self: PixmapRegion, x: number?, y: number?, width: number?, height: number?): any
	return Pixmaps.crop(self.pixmap, self.x + (x or 0), self.y + (y or 0), width or self.width, height or self.height)
end

return PixmapRegion
