--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/PerformanceFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local Element = require("../../arc/scene/Element") :: any
local Fill = require("../../arc/graphics/g2d/Fill")
local Fonts = require("../Fonts") :: any
local GlyphLayout = require("../../arc/graphics/g2d/GlyphLayout")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local PerfCounter = require("../../core/PerfCounter") :: any
local Pools = require("../../arc/util/pooling/Pools")
local Rect = require("../../arc/math/geom/Rect")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles") :: any
local Touchable = require("../../arc/scene/event/Touchable")

local f32 = Num.f32

local counterToColor: { [any]: any } = {
	[PerfCounter.buildingUpdate] = Pal.items,
	[PerfCounter.powerUpdate] = Pal.powerLight,
	[PerfCounter.unitUpdate] = Color.royal,
	[PerfCounter.ui] = Pal.remove,
	[PerfCounter.render] = Pal.reactorPurple,
	[PerfCounter.stateUpdate] = Color.cyan,
	[PerfCounter.other] = Color.pink,
	[PerfCounter.entityMisc] = Color.sky,
	[PerfCounter.bulletUpdate] = Pal.redDust,
}

local function colorOf(counter: any): any
	return counterToColor[counter] or Color.white
end

local PerfBar: any = setmetatable({}, Element)
PerfBar.__index = PerfBar
PerfBar.__newindex = Element.__newindex

function PerfBar.new(): any
	local self = setmetatable({}, PerfBar)
	Element.construct(self)
	return self
end

function PerfBar.draw(self: any)
	local x, y, width, height = self.x, self.y, self.width, self.height
	local mouse = self:screenToLocalCoordinates(Core.input:mouse()):add(x, y)
	local sum = 0
	for _, counter in PerfCounter.displayedCounters do
		sum = f32(sum + counter:valueMs())
	end
	local total = Num.max(sum, PerfCounter.frame:valueMs())
	local accumulator = 0
	local hoveredCounter: any = nil

	Draw.color(Color.darkGray)
	Fill.crect(x, y, width, height)

	for _, counter in PerfCounter.displayedCounters do
		local value = counter:valueMs()
		Draw.color(colorOf(counter))

		local rx, ry = f32(x + f32(f32(accumulator / total) * width)), y
		local rw, rh = f32(f32(width * value) / total), height

		Fill.crect(rx, ry, rw, rh)
		if Rect.contains(rx, ry, rw, rh, mouse.x, mouse.y) then
			hoveredCounter = counter
		end
		accumulator = f32(accumulator + value)
	end
	Draw.color()

	if hoveredCounter ~= nil then
		local offset = Scl.scl(30)
		local name = Strings.insertSpaces(Strings.capitalize(hoveredCounter.name))
		local text = `{name}: {Strings.fixed(hoveredCounter:valueMs(), 1)}`
		local layout: any = Pools.obtain(GlyphLayout, GlyphLayout.new)
		layout:setText(Fonts.outline, text)
		Draw.color(0, 0, 0, 0.5)
		local pad = Scl.scl(4)
		Fill.crect(
			f32(f32(mouse.x + offset) - pad),
			f32(f32(f32(mouse.y - offset) - layout.height) - pad),
			f32(layout.width + pad * 2),
			f32(layout.height + pad * 2)
		)
		Draw.color()
		Fonts.outline:draw(text, f32(mouse.x + offset), f32(mouse.y - offset))
		Pools.free(layout)
	end
end

Class.define(PerfBar, {
	name = "mindustry.ui.fragments.PerformanceFragment$PerfBar",
	kind = "class",
	super = "arc.scene.Element",
	make = "0",
	opaque = true,
})

local PerformanceFragment = {}
PerformanceFragment.__index = PerformanceFragment

export type PerformanceFragment = typeof(setmetatable({}, PerformanceFragment))

function PerformanceFragment.new(): PerformanceFragment
	return setmetatable({}, PerformanceFragment)
end

function PerformanceFragment.build(_self: PerformanceFragment, parent: any)
	parent:fill(function(t: any)
		t:visible(function(): boolean
			t:toFront()
			return Core.settings:getBool("showperformance")
		end)
		t.touchableField = Touchable.disabled
		t:top():left()

		local outer = t:table(Styles.black8, function(i: any)
			i:margin(6)
			i:add(PerfBar.new()):size(400, 50)
		end):padBottom(8)

		t:row()

		t:table(Styles.black8, function(i: any)
			i:margin(3)
			i:left():top()

			local function show(counter: any)
				i:label(function(): string
					return `{counter.name}: {Strings.fixed(counter:valueMs(), 1)}`
				end)
					:style(Styles.outlineLabel)
					:color(colorOf(counter))
					:with(function(l: any)
						l:setFontScale(1)
					end)
					:row()
			end

			i:defaults():left()
			for _, counter in PerfCounter.displayedCounters do
				show(counter)
			end

			i:add():height(30):row()

			for _, counter in PerfCounter.all do
				if table.find(PerfCounter.displayedCounters, counter) == nil then
					show(counter)
				end
			end
		end):left()

		outer:get():toFront()
	end)
end

return PerformanceFragment
