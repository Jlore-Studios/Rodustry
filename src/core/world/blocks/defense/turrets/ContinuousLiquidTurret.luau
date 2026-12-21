--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ContinuousLiquidTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and setStats; no building.

-- A continuous turret fed liquids, each accepted liquid firing its own beam, the held
-- liquid draining steadily while it fires. init adds the liquid filter consumer that
-- takes them: upstream's anonymous ConsumeLiquidFilter subclass, here one instance
-- carrying its overrides (a multiplier that spends one unit per the current bullet's
-- ammo multiplier, and an empty display).
--
-- The translation: ammo takes its liquid, bullet pairs as one Luau array, as a Java
-- varargs parameter does (CLAUDE.md rule 3), and init first puts a dumped ammoTypes back
-- in its ObjectMap (adoptAmmoTypes, port-only, as ItemTurret's does).
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ContinuousLiquidTurretBuild, upstream's inner class, comes with the
--     buildings.
--   - The loop and shoot sounds are nil, as every block's are.
local ConsumeLiquidFilter = require("../../../consumers/ConsumeLiquidFilter")
local ContinuousTurret = require("./ContinuousTurret")
local Fx = require("../../../../content/Fx")
local Num = require("../../../../java/Num")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")

local f32 = Num.f32

local ContinuousLiquidTurret = setmetatable({}, ContinuousTurret)
ContinuousLiquidTurret.__index = ContinuousLiquidTurret

export type ContinuousLiquidTurret = any

-- A dumped ammoTypes (a plain table of pairs) back in its ObjectMap.
local function adoptAmmoTypes(self: ContinuousLiquidTurret)
	local value = self.ammoTypes
	if type(value) == "table" and getmetatable(value) == nil and value["$map"] ~= nil then
		local map = ObjectMap.new()
		for _, pair in value["$map"] do
			map:put(pair[1], pair[2])
		end
		self.ammoTypes = map
	end
end

function ContinuousLiquidTurret.construct(self: ContinuousLiquidTurret, name: string)
	ContinuousTurret.construct(self, name)
	self.ammoTypes = ObjectMap.new()
	self.liquidConsumed = f32(1 / 60)
	self.hasLiquids = true
	self.loopSound = nil -- Sounds.loopMineBeam (sounds aren't ported)
	self.shootSound = nil -- Sounds.none (sounds aren't ported)
	self.smokeEffect = Fx.none
	self.shootEffect = Fx.none
end

function ContinuousLiquidTurret.new(name: string): ContinuousLiquidTurret
	local self = setmetatable({}, ContinuousLiquidTurret)
	ContinuousLiquidTurret.construct(self, name)
	return self
end

-- Sets the accepted ammo, as liquid, bullet, liquid, bullet.
function ContinuousLiquidTurret.ammo(self: ContinuousLiquidTurret, objects: { any })
	self.ammoTypes = ObjectMap.of(table.unpack(objects))
end

function ContinuousLiquidTurret.setStats(self: ContinuousLiquidTurret)
	ContinuousTurret.setStats(self)
	--mirror stats onto each bullet (purely visual)
	self.ammoTypes:each(function(_liquid: any, bullet: any)
		bullet.statLiquidConsumed = self.liquidConsumed
	end)

	self.stats:replace(Stat.ammo, StatValues.ammo(self.ammoTypes))
end

function ContinuousLiquidTurret.init(self: ContinuousLiquidTurret)
	adoptAmmoTypes(self)

	local consumer = ConsumeLiquidFilter.new(function(i: any): boolean
		return self.ammoTypes:containsKey(i)
	end, self.liquidConsumed)
	consumer.multiplier = function(b: any): number
		local ammo = self.ammoTypes:get(b.liquids:current())
		return if ammo == nil then 1 else f32(1 / ammo.ammoMultiplier)
	end
	consumer.display = function(_consumer: any, _stats: any) end
	self:consume(consumer)

	if self.targetGround then
		self.ammoTypes:each(function(_item: any, ammoType: any)
			self.placeOverlapRange = Num.max(
				self.placeOverlapRange,
				Num.f32(Num.f32(self.range + ammoType.rangeChange) + self.placeOverlapMargin)
			)
		end)
	end

	Turret.init(self)
end

-- Whether x is a ContinuousLiquidTurret: its class, or a superclass of its class, is
-- ContinuousLiquidTurret.
function ContinuousLiquidTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousLiquidTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousLiquidTurret
