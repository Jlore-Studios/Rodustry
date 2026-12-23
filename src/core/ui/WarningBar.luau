--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/WarningBar.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Slanted stripes between two lines.
local Class = require("../java/Class")
local Draw = require("../arc/graphics/g2d/Draw")
local Element = require("../arc/scene/Element")
local Fill = require("../arc/graphics/g2d/Fill")
local Lines = require("../arc/graphics/g2d/Lines")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")

local f32, toInt = Num.f32, Num.toInt

local WarningBar: any = setmetatable({}, Element)
WarningBar.__index = WarningBar
WarningBar.__newindex = Element.__newindex

export type WarningBar = any

function WarningBar.construct(self: any)
	Element.construct(self)
	self.barWidth = 40
	self.spacing = self.barWidth * 2
	self.skew = self.barWidth
	self:setColor(Pal.accent)
end

function WarningBar.new(): WarningBar
	local self = setmetatable({}, WarningBar)
	WarningBar.construct(self)
	return self
end

function WarningBar.draw(self: WarningBar)
	local x, y, width, height = self.x, self.y, self.width, self.height
	local barWidth, spacing, skew = self.barWidth, self.spacing, self.skew
	Draw.color(self.color)
	Draw.alpha(self.parentAlpha)

	local amount = toInt(f32(width / spacing)) + 2

	for i = 0, amount - 1 do
		local rx = x + (i - 1) * spacing
		Fill.quad(rx, y, rx + skew, y + height, rx + skew + barWidth, y + height, rx + barWidth, y)
	end
	Lines.stroke(Scl.scl(3))
	Lines.line(x, y, x + width, y)
	Lines.line(x, y + height, x + width, y + height)

	Draw.reset()
end

Class.define(WarningBar, {
	name = "mindustry.ui.WarningBar",
	kind = "class",
	super = "arc.scene.Element",
	make = "0",
	opaque = true,
})

return table.freeze(WarningBar) :: any
