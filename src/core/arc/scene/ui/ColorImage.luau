--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/ColorImage.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Element = require("../Element")
local Image = require("./Image")

local ColorImage: any = setmetatable({}, Image)
ColorImage.__index = ColorImage
ColorImage.__newindex = Element.__newindex

export type ColorImage = any

function ColorImage.construct(self: any, set: any)
	Image.construct(self)
	self.set = Color.new(set)
end

function ColorImage.new(set: any): ColorImage
	local self = setmetatable({}, ColorImage)
	ColorImage.construct(self, set)
	return self
end

function ColorImage.draw(self: ColorImage)
	self:setColor(self.set)
	Image.draw(self)
end

Class.define(ColorImage, {
	name = "arc.scene.ui.ColorImage",
	kind = "class",
	super = "arc.scene.ui.Image",
	opaque = true,
})
return table.freeze(ColorImage) :: any
