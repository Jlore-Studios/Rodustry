--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ArmorPlateAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and update's warmup; no drawing or stats.

-- Draws an armor plate over the unit while it shoots, and raises its health multiplier as the plate warms up.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": draw (the atlas, the armor shader)
-- and addStats (Ability's, which errors the same way). plateRegion and shineRegion stay nil for the renderer.
local Ability = require("./Ability")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local ArmorPlateAbility = setmetatable({}, Ability)
ArmorPlateAbility.__index = ArmorPlateAbility

export type ArmorPlateAbility = any

local function notPorted(what: string): never
	error(`ArmorPlateAbility: not yet ported ({what})`, 3)
end

function ArmorPlateAbility.construct(self: ArmorPlateAbility)
	Ability.construct(self)
	self.plateRegion = nil
	self.shineRegion = nil
	self.plateSuffix = "-armor"
	self.shineSuffix = "-shine"
	-- Color of the shine. If nil, uses team color.
	self.color = nil
	self.shineSpeed = 1
	self.z = -1

	-- Whether to draw the plate region.
	self.drawPlate = true
	-- Whether to draw the shine over the plate region.
	self.drawShine = true

	self.healthMultiplier = f32(0.2)

	self.warmup = 0
end

function ArmorPlateAbility.new(): ArmorPlateAbility
	local self = setmetatable({}, ArmorPlateAbility)
	ArmorPlateAbility.construct(self)
	return self
end

function ArmorPlateAbility.update(self: ArmorPlateAbility, unit: any)
	Ability.update(self, unit)

	self.warmup = Mathf.lerpDelta(self.warmup, if unit:isShooting() then 1 else 0, f32(0.1))
	unit.healthMultiplier = f32(unit.healthMultiplier + f32(self.warmup * self.healthMultiplier))
end

function ArmorPlateAbility.draw(_self: ArmorPlateAbility, _unit: any)
	notPorted("rendering")
end

function ArmorPlateAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ArmorPlateAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ArmorPlateAbility
