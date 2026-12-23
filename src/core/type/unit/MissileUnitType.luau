--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/unit/MissileUnitType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data; the AI controller and loop sound wait for AI and sounds.

-- Field template for unit types. No new functionality.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": controller, which makes the MissileAI
-- (AI); the missile trail loop sound (sounds).
local Env = require("../../world/meta/Env")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Sounds = require("../../gen/Sounds")

local f32 = Num.f32
local UnitType = require("../UnitType")

local MissileUnitType = setmetatable({}, UnitType)
MissileUnitType.__index = MissileUnitType

export type MissileUnitType = any

local function notPorted(what: string): never
	error(`MissileUnitType: not yet ported ({what})`, 3)
end

function MissileUnitType.construct(self: MissileUnitType, name: string)
	UnitType.construct(self, name)

	self.playerControllable = false
	self.createWreck = false
	self.createScorch = false
	self.logicControllable = false
	self.isEnemy = false
	self.useUnitCap = false
	self.drawCell = false
	self.allowedInPayloads = false
	self.controller = function(_u: any): any
		return notPorted("AI")
	end
	self.flying = true
	self.constructor = function(): any
		return notPorted("units (M9)")
	end
	self.envEnabled = Env.any
	self.envDisabled = Env.none
	self.physics = false
	self.bounded = false
	self.trailLength = 7
	self.hidden = true
	self.hoverable = false
	self.speed = 4
	self.lifetime = f32(60 * f32(1.7))
	self.rotateSpeed = 2.5
	self.range = 6
	self.targetPriority = -1
	self.outlineColor = Pal.darkOutline
	self.fogRadius = 2
	self.loopSound = Sounds.loopMissileTrail
	self.loopSoundVolume = f32(0.05)
	self.drawMinimap = false
	--TODO weapon configs, etc?
end

function MissileUnitType.new(name: string): MissileUnitType
	local self = setmetatable({}, MissileUnitType)
	MissileUnitType.construct(self, name)
	return self
end

function MissileUnitType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MissileUnitType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MissileUnitType
