--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/FadeInFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Java's time is timeField.

-- Fades in a black overlay.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Element = require("../../arc/scene/Element")
local Fill = require("../../arc/graphics/g2d/Fill")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Touchable = require("../../arc/scene/event/Touchable")

local f32 = Num.f32

local FadeInFragment = {}
FadeInFragment.__index = FadeInFragment

local duration = 40

export type FadeInFragment = typeof(setmetatable({} :: { timeField: number }, FadeInFragment))

function FadeInFragment.new(): FadeInFragment
	return setmetatable({ timeField = 0 }, FadeInFragment)
end

function FadeInFragment.build(self: FadeInFragment, parent: any)
	local element: any = Element.new()
	element:setFillParent(true)
	element.touchableField = Touchable.disabled

	function element.draw(_: any)
		Draw.color(0, 0, 0, Mathf.clamp(f32(1 - self.timeField)))
		Fill.crect(0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
		Draw.color()
	end

	function element.act(own: any, delta: number)
		Element.act(own, delta)
		self.timeField = f32(self.timeField + f32(1 / duration))
		if self.timeField > 1 then
			own:remove()
		end
	end

	parent:addChild(element)
end

return table.freeze(FadeInFragment)
