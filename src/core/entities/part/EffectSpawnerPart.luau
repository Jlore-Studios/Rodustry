--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/EffectSpawnerPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- Spawns effects in a rectangle centered on x and y, by chance or on an interval.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawPart = require("./DrawPart")
local Fx = require("../../content/Fx")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress
local v1, v2 = Tmp.v1, Tmp.v2

local EffectSpawnerPart = setmetatable({}, DrawPart)
EffectSpawnerPart.__index = EffectSpawnerPart

export type EffectSpawnerPart = any

function EffectSpawnerPart.construct(self: EffectSpawnerPart)
	DrawPart.construct(self)
	self.x = 0
	self.y = 0
	self.width = 0
	self.height = 0
	self.rotation = 0
	self.mirror = false
	self.effectRot = 0
	self.effectRandRot = 0
	-- If > 0, the interval, in ticks, between effect spawns.
	self.effectInterval = 0
	-- If > 0, this is the interval at 0 progress. useProgress is ignored.
	self.effectIntervalFrom = 0
	self.effectChance = f32(0.1)
	self.effect = Fx.sparkShoot
	self.effectColor = Color.white
	-- If true, effectChance will be scaled by progress.
	self.useProgress = true
	self.progress = PartProgress.warmup
	-- Shows the due rectangles in red.
	self.debugDraw = false
	self.effectIntervalState = 0
end

function EffectSpawnerPart.new(): EffectSpawnerPart
	local self = setmetatable({}, EffectSpawnerPart)
	EffectSpawnerPart.construct(self)
	return self
end

function EffectSpawnerPart.draw(self: EffectSpawnerPart, params: any)
	if self.debugDraw then
		for i = 0, (if self.mirror then 2 else 1) - 1 do
			local sign = if i == 0 then 1 else -1
			local rot = f32(params.rotation + self.rotation * sign)
			v1:set(self.x * sign, self.y):rotate(f32(params.rotation - 90)):add(params.x, params.y)
			local z = Draw.z()
			Draw.z(Layer.buildBeam)
			Draw.color(Color.red)
			Draw.rect("error", v1.x, v1.y, self.width, self.height, rot - 90)
			Draw.color()
			Draw.z(z)
		end
	end
	if Vars.state:isPaused() then
		return
	end
	local realInterval = if self.effectIntervalFrom > 0
		then Mathf.lerp(self.effectIntervalFrom, self.effectInterval, PartProgress.getClamp(self.progress, params))
		else self.effectInterval
	for i = 0, (if self.mirror then 2 else 1) - 1 do
		local due
		if realInterval > 0 then
			self.effectIntervalState = f32(self.effectIntervalState + Time.delta)
			due = self.effectIntervalState >= realInterval
		else
			due = Mathf.chanceDelta(
				f32(self.effectChance * (if self.useProgress then PartProgress.getClamp(self.progress, params) else 1))
			)
		end
		if due then
			local sign = if i == 0 then 1 else -1
			local rot = f32(params.rotation + self.rotation * sign)
			v1:set(self.x * sign, self.y):rotate(f32(params.rotation - 90)):add(params.x, params.y)
			v1:add(
				v2:set(
					Mathf.random(-self.height * 0.5, self.height * 0.5),
					Mathf.random(-self.width * 0.5, self.width * 0.5)
				):rotate(rot)
			)
			self.effect:at(
				v1.x,
				v1.y,
				f32(f32(rot + self.effectRot * sign) + Mathf.random(-self.effectRandRot, self.effectRandRot)),
				self.effectColor
			)
			if realInterval > 0 then
				self.effectIntervalState = math.fmod(self.effectIntervalState, realInterval)
			end
		end
	end
end

-- Whether x is an EffectSpawnerPart: its class, or a superclass of its class, is EffectSpawnerPart.
function EffectSpawnerPart.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == EffectSpawnerPart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return EffectSpawnerPart
