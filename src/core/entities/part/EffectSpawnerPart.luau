--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/EffectSpawnerPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw stops at its debug rect and at Effect, past the paused check.

-- Spawns effects in a rectangle centered on x and y, by chance or on an interval. Partial: draw's
-- debug rectangles error on rendering, and past upstream's paused check (which is live) the spawning
-- errors on Effect, whose `at` comes with the entities (M9). It has no load upstream beyond DrawPart's.
local Color = require("../../arc/graphics/Color")
local DrawPart = require("./DrawPart")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress

local EffectSpawnerPart = setmetatable({}, DrawPart)
EffectSpawnerPart.__index = EffectSpawnerPart

export type EffectSpawnerPart = any

local function notPorted(what: string): never
	error(`EffectSpawnerPart: not yet ported ({what})`, 3)
end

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
	-- Shows the spawn rectangles in red.
	self.debugDraw = false
	self.effectIntervalState = 0
end

function EffectSpawnerPart.new(): EffectSpawnerPart
	local self = setmetatable({}, EffectSpawnerPart)
	EffectSpawnerPart.construct(self)
	return self
end

function EffectSpawnerPart.draw(self: EffectSpawnerPart, _params: any)
	if self.debugDraw then
		return notPorted("rendering")
	end
	local Vars = (require :: any)("../../Vars")
	if Vars.state:isPaused() then
		return
	end
	return notPorted("Effect")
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
