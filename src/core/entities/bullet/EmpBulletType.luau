--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/EmpBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data; no entities.

-- An EMP bullet: boosts allies, slows the enemy's power.
--
-- Partial (port/status.json): hit, which walks the enemy over the indexer's buildings and nearby units, errors "not
-- yet ported (entities (M9))".
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local BasicBulletType = require("./BasicBulletType")

local f32 = Num.f32

local EmpBulletType = setmetatable({}, BasicBulletType)
EmpBulletType.__index = EmpBulletType

export type EmpBulletType = any

local function notPorted(what: string): never
	error(`EmpBulletType: not yet ported ({what})`, 3)
end

function EmpBulletType.construct(self: EmpBulletType)
	BasicBulletType.construct(self, nil, nil, nil)
	self.radius = 100
	self.timeIncrease = f32(2.5)
	self.timeDuration = 600
	self.powerDamageScl = f32(0.2)
	self.powerSclDecrease = f32(0.2)
	self.hitPowerEffect = Fx.hitEmpSpark
	self.chainEffect = Fx.chainEmp
	self.applyEffect = Fx.heal
	self.hitUnits = true
	self.unitDamageScl = f32(0.7)
end

function EmpBulletType.new(): EmpBulletType
	local self = setmetatable({}, EmpBulletType)
	EmpBulletType.construct(self)
	return self
end

function EmpBulletType.hit(_self: EmpBulletType, _b: any, _x: number, _y: number, _createFrags: boolean?)
	notPorted("entities (M9)")
end

function EmpBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == EmpBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return EmpBulletType
