--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ContinuousLiquidTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A continuous turret fed liquids, each accepted liquid firing its own beam, the held
-- liquid draining steadily while it fires. init adds the liquid filter consumer that
-- takes them: upstream's anonymous ConsumeLiquidFilter subclass, here one instance
-- carrying its overrides (a multiplier that spends one unit per the current bullet's
-- ammo multiplier, and an empty display).
--
-- The translation: ammo takes its liquid, bullet pairs as one Luau array, as a Java
-- varargs parameter does (CLAUDE.md rule 3), and init first puts a dumped ammoTypes back
-- in its ObjectMap (adoptAmmoTypes, port-only, as ItemTurret's does).
local ConsumeLiquidFilter = require("../../../consumers/ConsumeLiquidFilter")
local ContinuousTurret = require("./ContinuousTurret")
local Fx = require("../../../../content/Fx")
local Idle = require("../../../../entities/Idle")
local LAccess = require("../../../../logic/LAccess")
local Num = require("../../../../java/Num")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local Sounds = require("../../../../gen/Sounds")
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
	self.loopSound = Sounds.loopMineBeam
	self.shootSound = Sounds.none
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

-- Upstream's inner class ContinuousLiquidTurretBuild.
local ContinuousTurretBuild: any = ContinuousTurret.ContinuousTurretBuild
local ContinuousLiquidTurretBuild: any = setmetatable({}, ContinuousTurretBuild)
ContinuousLiquidTurretBuild.__index = ContinuousLiquidTurretBuild
ContinuousLiquidTurret.ContinuousLiquidTurretBuild = ContinuousLiquidTurretBuild
ContinuousLiquidTurret.buildClass = ContinuousLiquidTurretBuild

function ContinuousLiquidTurretBuild.construct(self: any, block: any)
	ContinuousTurretBuild.construct(self, block)
	self.activated = false
end

function ContinuousLiquidTurretBuild.shouldActiveSound(self: any): boolean
	return self.wasShooting and self.enabled
end

function ContinuousLiquidTurretBuild.getAmmoContent(self: any): any
	return if self.liquids ~= nil and self.liquids:currentAmount() > 0 then self.liquids:current() else nil
end

function ContinuousLiquidTurretBuild.getAmmoFraction(self: any): number
	return f32(self.liquids:currentAmount() / self.block.liquidCapacity)
end

function ContinuousLiquidTurretBuild.updateTile(self: any)
	ContinuousTurretBuild.updateTile(self)

	--only allow the turret to begin firing when it can fire for 4 continuous updates
	local consumed = self.block.liquidConsumed
	if self.liquids:currentAmount() >= f32(consumed * 4) then
		self.activated = true
	elseif self.liquids:currentAmount() < consumed then
		self.activated = false
	end
end

function ContinuousLiquidTurretBuild.senseObject(self: any, sensor: any): any
	if sensor == LAccess.currentAmmoType then
		return self.liquids:current()
	end
	return ContinuousTurretBuild.senseObject(self, sensor)
end

function ContinuousLiquidTurretBuild.canConsume(self: any): boolean
	return self:hasCorrectAmmo() and ContinuousTurretBuild.canConsume(self)
end

function ContinuousLiquidTurretBuild.shouldConsume(self: any): boolean
	return ContinuousTurretBuild.shouldConsume(self) and self.activated
end

function ContinuousLiquidTurretBuild.useAmmo(self: any): any
	--does not consume ammo upon firing
	return self:peekAmmo()
end

function ContinuousLiquidTurretBuild.peekAmmo(self: any): any
	return self.block.ammoTypes:get(self.liquids:current())
end

function ContinuousLiquidTurretBuild.hasAmmo(self: any): boolean
	return self:hasCorrectAmmo()
		and self.block.ammoTypes:get(self.liquids:current()) ~= nil
		and self.liquids:currentAmount() > 0
		and self.activated
end

function ContinuousLiquidTurretBuild.hasCorrectAmmo(self: any): boolean
	return not self.bullets:any() or self.bullets:first().bullet.type == self:peekAmmo()
end

function ContinuousLiquidTurretBuild.acceptItem(_self: any, _source: any, _item: any): boolean
	return false
end
Idle.accepting(ContinuousLiquidTurretBuild, Idle.never)

function ContinuousLiquidTurretBuild.acceptLiquid(self: any, _source: any, liquid: any): boolean
	local ammoTypes = self.block.ammoTypes
	if ammoTypes:get(liquid) == nil then
		return false
	end
	local current = self.liquids:current()
	if current == liquid or not ammoTypes:containsKey(current) then
		return true
	end
	return self.liquids:get(current) <= f32(f32(1 / ammoTypes:get(current).ammoMultiplier) + f32(0.001))
end
Idle.acceptingLiquid(ContinuousLiquidTurretBuild.acceptLiquid)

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
