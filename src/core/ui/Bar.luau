--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Bar.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the bar's own name is nameText, and its field blink is blinkField.

-- A bar that fills with what a function gives, and has a text.
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Element = require("../arc/scene/Element")
local Fonts = require("./Fonts")
local GlyphLayout = require("../arc/graphics/g2d/GlyphLayout")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pools = require("../arc/util/pooling/Pools")
local Rect = require("../arc/math/geom/Rect")
local Scl = require("../arc/scene/ui/layout/Scl")
local ScissorStack = require("../arc/graphics/g2d/ScissorStack")
local Tex = require("../gen/Tex")

local f32 = Num.f32
local INFINITY = math.huge

local Bar: any = setmetatable({}, Element)
Bar.__index = Bar
Bar.__newindex = Element.__newindex

export type Bar = any

local scissor = Rect.new()

function Bar.construct(self: any, name: any, color: any, fraction: (() -> number)?)
	Element.construct(self)
	self.fraction = nil
	self.nameText = ""
	self.value, self.lastValue, self.blinkField, self.outlineRadius = 0, 0, 0, 0
	self.blinkColor, self.outlineColor = Color.new(), Color.new()
	if fraction == nil then
		return
	end
	self.fraction = fraction
	if type(name) == "function" then
		self.value = Mathf.clamp(f32(fraction()))
		self.lastValue = self.value
		self:update(function()
			self.nameText = name()
			self.blinkColor:set(color())
			self:setColor(color())
		end)
	else
		self.nameText = (Core.bundle :: any):get(name, name)
		self.blinkColor:set(color)
		self.value = f32(fraction())
		self.lastValue = self.value
		self:setColor(color)
	end
end

-- new(name, color, fraction), new(name, color, fraction) with functions for the name and the color, and new().
function Bar.new(name: any, color: any, fraction: (() -> number)?): Bar
	local self = setmetatable({}, Bar)
	Bar.construct(self, name, color, fraction)
	return self
end

function Bar.reset(self: Bar, value: number)
	self.value, self.lastValue, self.blinkField = value, value, value
end

function Bar.set(self: Bar, name: () -> string, fraction: () -> number, color: any)
	self.fraction = fraction
	self.lastValue = f32(fraction())
	self.blinkColor:set(color)
	self:setColor(color)
	self:update(function()
		self.nameText = name()
	end)
end

function Bar.snap(self: Bar)
	self.value = f32(self.fraction())
	self.lastValue = self.value
end

function Bar.outline(self: Bar, color: any, stroke: number): Bar
	self.outlineColor:set(color)
	self.outlineRadius = Scl.scl(stroke)
	return self
end

function Bar.flash(self: Bar)
	self.blinkField = 1
end

function Bar.blink(self: Bar, color: any): Bar
	self.blinkColor:set(color)
	return self
end

-- 0 for no number, and 1 for one that is infinite, either way.
local function finite(x: number): number
	return if x ~= x then 0 elseif x == INFINITY or x == -INFINITY then 1 else x
end

function Bar.draw(self: Bar)
	if self.fraction == nil then
		return
	end

	local computed = Mathf.clamp(f32(self.fraction()))

	if self.lastValue > computed then
		self.blinkField = 1
		self.lastValue = computed
	end

	self.lastValue = finite(self.lastValue)
	self.value = finite(self.value)
	computed = finite(computed)

	self.blinkField = Mathf.lerpDelta(self.blinkField, 0, f32(0.2))
	self.value = Mathf.lerpDelta(self.value, computed, f32(0.15))

	local x, y, width, height = self.x, self.y, self.width, self.height
	local bar = Tex.bar

	local outlineRadius = self.outlineRadius
	if outlineRadius > 0 then
		Draw.color(self.outlineColor)
		bar:draw(x - outlineRadius, y - outlineRadius, width + outlineRadius * 2, height + outlineRadius * 2)
	end

	Draw.colorl(f32(0.1))
	Draw.alpha(self.parentAlpha)
	bar:draw(x, y, width, height)
	Draw.color(self.color, self.blinkColor, self.blinkField)
	Draw.alpha(self.parentAlpha)

	local top = Tex.barTop
	local topWidth = f32(width * self.value)
	local least = (Core.atlas :: any):find("bar-top").width

	if topWidth > least then
		top:draw(x, y, topWidth, height)
	elseif ScissorStack.push(scissor:set(x, y, topWidth, height)) then
		top:draw(x, y, least, height)
		ScissorStack.pop()
	end

	Draw.color()

	local name = self.nameText
	local font = Fonts.outline
	local lay = Pools.obtain(GlyphLayout, GlyphLayout.new)
	lay:setText(font, name)

	font:setColor(1, 1, 1, 1)
	font:getCache():clear()
	font:getCache():addText(
		name,
		f32(f32(x + f32(width / 2)) - f32(lay.width / 2)),
		f32(f32(f32(y + f32(height / 2)) + f32(lay.height / 2)) + 1)
	)
	font:getCache():draw(self.parentAlpha)

	Pools.free(lay)
end

Class.define(Bar, {
	name = "mindustry.ui.Bar",
	kind = "class",
	super = "arc.scene.Element",
	make = "0",
	opaque = true,
})

return table.freeze(Bar) :: any
