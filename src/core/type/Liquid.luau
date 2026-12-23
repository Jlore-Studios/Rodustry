--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Liquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: barColor() renamed.

-- A better name for this class would be "fluid", but it's too late for that.
--
-- The method barColor() shares its name with the field barColor, which a Luau table can't: the field keeps its name,
-- which the content dump uses, and the method is getBarColor.
local Attribute = require("../world/meta/Attribute")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf = require("../graphics/Drawf")
local Fill = require("../arc/graphics/g2d/Fill")
local Fx = require("../content/Fx")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectSet = require("../arc/struct/ObjectSet")
local LAccess = require("../logic/LAccess")
local Rand = require("../arc/math/Rand")
local Senseable = require("../logic/Senseable")
local Stat = require("../world/meta/Stat")
local StatusEffects = require("../content/StatusEffects")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local UnlockableContent = require("../ctype/UnlockableContent")

local f32 = Num.f32

local Liquid = setmetatable({}, UnlockableContent)
Liquid.__index = Liquid

export type Liquid = any

-- must be static and global so conduits don't conflict - DO NOT INTERACT WITH THESE IN MODS OR I WILL PERSONALLY YELL AT
-- YOU
Liquid.animationFrames = 50
Liquid.animationScaleGas = 190
Liquid.animationScaleLiquid = 230

-- Shared with CellLiquid's drawing.
local rand = Rand.new()
Liquid.rand = rand

-- Puddles.maxLiquid, which needs the content to load.
local MAX_LIQUID = 70
local LOW_FLAMMABILITY = f32(0.1)
local ROOM_TEMPERATURE = 0.5

-- Liquid(name, color), and Liquid(name), "for modding only", whose color is black. The color is copied.
function Liquid.construct(self: Liquid, name: string, color: any?)
	UnlockableContent.construct(self, name)
	-- If true, this fluid is treated as a gas (and does not create puddles)
	self.gas = false
	-- Color of this liquid in gas form.
	self.gasColor = Color.lightGray:cpy()
	-- Color used in bars.
	self.barColor = nil
	-- Color used to draw lights. Note that the alpha channel is used to dictate brightness.
	self.lightColor = Color.clear:cpy()
	-- 0-1, 0 is completely not flammable, anything above that may catch fire when exposed to heat, 0.5+ is very
	-- flammable.
	self.flammability = 0
	-- temperature: 0.5 is 'room' temperature, 0 is very cold, 1 is molten hot
	self.temperature = 0.5
	-- how much heat this liquid can store. 0.4=water (decent), anything lower is probably less dense and bad at
	-- cooling.
	self.heatCapacity = 0.5
	-- how thick this liquid is. 0.5=water (relatively viscous), 1 would be something like tar (very slow).
	self.viscosity = 0.5
	-- how prone to exploding this liquid is, when heated. 0 = nothing, 1 = nuke
	self.explosiveness = 0
	-- whether this fluid reacts in blocks at all (e.g. slag with water)
	self.blockReactive = true
	-- if false, this liquid cannot be a coolant
	self.coolant = true
	-- if true, this liquid can move through blocks as a puddle.
	self.moveThroughBlocks = false
	-- if true, this liquid can be incinerated in the incinerator block.
	self.incinerable = true
	-- The associated status effect.
	self.effect = StatusEffects.none
	-- Effect shown in puddles.
	self.particleEffect = Fx.none
	-- Particle effect rate spacing in ticks.
	self.particleSpacing = 60
	-- Temperature at which this liquid vaporizes. This isn't just boiling.
	self.boilPoint = 2
	-- If true, puddle size is capped.
	self.capPuddles = true
	-- Effect when this liquid vaporizes.
	self.vaporEffect = Fx.vapor
	-- If true, this liquid is hidden in most UI.
	self.hidden = false
	-- Liquids this puddle can stay on, e.g. oil on water.
	self.canStayOn = ObjectSet.new()

	-- The constructor's body. Color used in pipes and on the ground.
	self.color = Color.new(if color ~= nil then color else Color.black)
end

function Liquid.new(name: string, color: any?): Liquid
	local self = setmetatable({}, Liquid)
	Liquid.construct(self, name, color)
	return self
end

function Liquid.init(self: Liquid)
	UnlockableContent.init(self)

	if self.gas then
		-- always "boils", it's a gas
		self.boilPoint = -1
		-- ensure no accidental global mutation
		self.color = self.color:cpy()
		-- all gases are transparent
		self.color.a = f32(0.6)
		-- for gases, gas color is implicitly their color
		self.gasColor = self.color
		if self.barColor == nil then
			self.barColor = self.color:cpy():aFloat(1)
		end
	end
end

function Liquid.isHidden(self: Liquid): boolean
	return self.hidden
end

function Liquid.getAnimationFrame(self: Liquid): number
	local scale = if self.gas then Liquid.animationScaleGas else Liquid.animationScaleLiquid
	local frame = f32(f32(f32(Time.time / scale) * Liquid.animationFrames) + self.id * 5)
	return Num.imod(Num.toInt(frame), Liquid.animationFrames)
end

-- true if this liquid will boil in this global environment.
function Liquid.willBoil(self: Liquid): boolean
	return Attribute.heat:env() >= self.boilPoint
end

function Liquid.canExtinguish(self: Liquid): boolean
	return self.flammability < LOW_FLAMMABILITY and self.temperature <= ROOM_TEMPERATURE
end

-- Java's barColor(): the bar's color, or the liquid's when it has none.
function Liquid.getBarColor(self: Liquid): any
	return if self.barColor == nil then self.color else self.barColor
end

-- Draws a puddle of this liquid on the floor.
function Liquid.drawPuddle(self: Liquid, puddle: any)
	local x, y = puddle.x, puddle.y
	local f = Mathf.clamp(puddle.amount / (MAX_LIQUID / 1.5))
	local smag = if puddle.tile:floor().isLiquid then f32(0.8) else 0
	local sscl = 25

	Draw.color(Tmp.c1:set(self.color):shiftValue(f32(-0.05)))
	Fill.circle(
		x + Mathf.sin(f32(Time.time + self.id * 532), sscl, smag),
		y + Mathf.sin(f32(Time.time + self.id * 53), sscl, smag),
		f * 8
	)

	local length = f32(f * 6)
	rand:setSeed(self.id)
	for i = 0, 2 do
		local angle = rand:random(360)
		Tmp.v1:trns(angle, rand:random(length))
		local vx = x + Tmp.v1.x
		local vy = y + Tmp.v1.y

		Fill.circle(
			vx + Mathf.sin(f32(Time.time + i * 532), sscl, smag),
			vy + Mathf.sin(f32(Time.time + i * 53), sscl, smag),
			f * 5
		)
	end

	Draw.color()

	if self.lightColor.a > f32(0.001) and f > 0 then
		Drawf.light(x, y, 30 * f, self.lightColor, self.color.a * f * f32(0.8))
	end
end

-- Runs when puddles update.
function Liquid.update(_self: Liquid, _puddle: any) end

-- TODO proper API for this (do not use yet!)
function Liquid.react(_self: Liquid, _other: Liquid, _amount: number, _tile: any, _x: number, _y: number): number
	return 0
end

function Liquid.setStats(self: Liquid)
	self.stats:addPercent(Stat.explosiveness, self.explosiveness)
	self.stats:addPercent(Stat.flammability, self.flammability)
	self.stats:addPercent(Stat.temperature, self.temperature)
	self.stats:addPercent(Stat.heatCapacity, self.heatCapacity)
	self.stats:addPercent(Stat.viscosity, self.viscosity)
end

function Liquid.sense(self: Liquid, sensor: any): number
	if sensor == LAccess.color then
		return self.color:toDoubleBits()
	elseif sensor == LAccess.id then
		return self:getLogicId()
	end
	return 0 / 0
end

function Liquid.senseObject(self: Liquid, sensor: any): any
	if sensor == LAccess.name then
		return self.name
	end
	return Senseable.noSensed
end

Liquid.senseContent = Senseable.senseContent

function Liquid.toString(self: Liquid): string
	return self.localizedName
end

function Liquid.getContentType(_self: Liquid): any
	return ContentType.liquid
end

function Liquid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Liquid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Liquid
