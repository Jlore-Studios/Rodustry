--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Liquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: the data, setStats and logic's senses; no drawing; barColor() renamed.

-- A better name for this class would be "fluid", but it's too late for that.
--
-- The method barColor() shares its name with the field barColor, which a Luau table can't: the field keeps its name,
-- which the content dump uses, and the method is getBarColor.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": drawPuddle and its random generator
-- (rendering).
local Attribute = require("../world/meta/Attribute")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Fx = require("../content/Fx")
local Num = require("../java/Num")
local ObjectSet = require("../arc/struct/ObjectSet")
local LAccess = require("../logic/LAccess")
local Senseable = require("../logic/Senseable")
local Stat = require("../world/meta/Stat")
local StatusEffects = require("../content/StatusEffects")
local Time = require("../arc/util/Time")
local UnlockableContent = require("../ctype/UnlockableContent")

local f32 = Num.f32

local Liquid = setmetatable({}, UnlockableContent)
Liquid.__index = Liquid

export type Liquid = any

local function notPorted(what: string): never
	error(`Liquid: not yet ported ({what})`, 3)
end

-- must be static and global so conduits don't conflict - DO NOT INTERACT WITH THESE IN MODS OR I WILL PERSONALLY YELL AT
-- YOU
Liquid.animationFrames = 50
Liquid.animationScaleGas = 190
Liquid.animationScaleLiquid = 230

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
function Liquid.drawPuddle(_self: Liquid, _puddle: any)
	notPorted("rendering")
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
