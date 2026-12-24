--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/LiquidTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: all of it.

-- A turret fed liquids, each accepted liquid firing its own bullet type, one unit of
-- liquid per ammo multiplier spent a shot. With an extinguishing liquid aboard it puts
-- out nearby fires instead of hunting units. init adds the liquid filter consumer that
-- takes the liquids: upstream's anonymous ConsumeLiquidFilter subclass, here one instance
-- carrying its overrides (an empty updateBuilding, since the building spends liquid as it
-- fires, and an empty display).
--
-- The translation: ammo takes its liquid, bullet pairs as one Luau array, as a Java
-- varargs parameter does (CLAUDE.md rule 3), and init first puts a dumped ammoTypes back
-- in its ObjectMap (adoptAmmoTypes, port-only, as ItemTurret's does).
local ConsumeLiquidFilter = require("../../../consumers/ConsumeLiquidFilter")
local Fx = require("../../../../content/Fx")
local Idle = require("../../../../entities/Idle")
local LAccess = require("../../../../logic/LAccess")
local Num = require("../../../../java/Num")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local Sounds = require("../../../../gen/Sounds")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")
local Vars = require("../../../../Vars")
local World = require("../../../../core/World")
local Zones = require("../../../../entities/Zones")

local f32 = Num.f32

-- The bullets lane's, required on first use.
local function fires(): any
	return (require :: any)("../../../../entities/Fires")
end

local LiquidTurret = setmetatable({}, Turret)
LiquidTurret.__index = LiquidTurret

export type LiquidTurret = any

-- A dumped ammoTypes (a plain table of pairs) back in its ObjectMap.
local function adoptAmmoTypes(self: LiquidTurret)
	local value = self.ammoTypes
	if type(value) == "table" and getmetatable(value) == nil and value["$map"] ~= nil then
		local map = ObjectMap.new()
		for _, pair in value["$map"] do
			map:put(pair[1], pair[2])
		end
		self.ammoTypes = map
	end
end

function LiquidTurret.construct(self: LiquidTurret, name: string)
	Turret.construct(self, name)
	self.ammoTypes = ObjectMap.new()
	self.extinguish = true
	self.hasLiquids = true
	self.loopSound = Sounds.loopSpray
	self.shootSound = Sounds.none
	self.smokeEffect = Fx.none
	self.shootEffect = Fx.none
end

function LiquidTurret.new(name: string): LiquidTurret
	local self = setmetatable({}, LiquidTurret)
	LiquidTurret.construct(self, name)
	return self
end

-- Sets the accepted ammo, as liquid, bullet, liquid, bullet.
function LiquidTurret.ammo(self: LiquidTurret, objects: { any })
	self.ammoTypes = ObjectMap.of(table.unpack(objects))
end

function LiquidTurret.setStats(self: LiquidTurret)
	Turret.setStats(self)

	self.stats:add(Stat.ammo, StatValues.ammo(self.ammoTypes, self.name))
end

function LiquidTurret.init(self: LiquidTurret)
	adoptAmmoTypes(self)

	local consumer = ConsumeLiquidFilter.new(function(i: any): boolean
		return self.ammoTypes:containsKey(i)
	end, 1)
	consumer.updateBuilding = function(_consumer: any, _build: any) end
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

-- Upstream's inner class LiquidTurretBuild.
local TurretBuild: any = Turret.TurretBuild
local LiquidTurretBuild: any = setmetatable({}, TurretBuild)
LiquidTurretBuild.__index = LiquidTurretBuild
LiquidTurret.LiquidTurretBuild = LiquidTurretBuild
LiquidTurret.buildClass = LiquidTurretBuild

function LiquidTurretBuild.shouldActiveSound(self: any): boolean
	return self.wasShooting and self.enabled
end

function LiquidTurretBuild.getAmmoContent(self: any): any
	return if self.liquids ~= nil and self.liquids:currentAmount() > 0 then self.liquids:current() else nil
end

function LiquidTurretBuild.getAmmoFraction(self: any): number
	return f32(self.liquids:currentAmount() / self.block.liquidCapacity)
end

function LiquidTurretBuild.senseObject(self: any, sensor: any): any
	if sensor == LAccess.currentAmmoType then
		return self.liquids:current()
	end
	return TurretBuild.senseObject(self, sensor)
end

function LiquidTurretBuild.findTarget(self: any)
	local block = self.block
	local tiles = Vars.world.tiles
	if
		block.extinguish
		and self.liquids:current():canExtinguish()
		and tiles.burning ~= 0
		and Zones.burning(self, tiles.burns, block.range)
	then
		local Fires = fires()
		local tx, ty = World.toTile(self.x), World.toTile(self.y)
		local result: any = nil
		local mindst, atX, atY = 0, 0, 0
		local tr = Num.toInt(f32(block.range / Vars.tilesize))
		--only the tiles with a fire, in any order: Java looks at each tile, column by column, and keeps the first of those as near as each other
		local width = tiles.width
		for index, fire in tiles.fires do
			local x, y = (index - 1) % width, (index - 1) // width
			if math.abs(x - tx) > tr or math.abs(y - ty) > tr then
				continue
			end
			local other = Vars.world:tile(x, y)
			local dst = self:dst2(fire)
			--do not extinguish fires on other team blocks
			if
				other ~= nil
				and other.build ~= self
				and Fires.has(other.x, other.y)
				and dst <= f32(block.range * block.range)
				and (result == nil or dst < mindst or (dst == mindst and (x < atX or (x == atX and y < atY))))
				and (other.build == nil or other:team() == self.team)
			then
				result = fire
				mindst, atX, atY = dst, x, y
			end
		end

		if result ~= nil then
			self.target = result
			--don't run standard targeting
			return
		end
	end

	TurretBuild.findTarget(self)
end

-- It shoots with it.
function LiquidTurretBuild.coolOnly(_self: any): boolean
	return false
end

function LiquidTurretBuild.idleFor(self: any): number
	local block, most = self.block, math.huge
	if
		block.extinguish
		and self:hasAmmo()
		and self.liquids:current():canExtinguish()
		and not Zones.unlit(self, Vars.world.tiles.burns, block.range)
	then
		-- It looks at the fire when its timer comes round, as at somebody near.
		most = Idle.left(self, block.timerTarget, block.targetInterval)
		if most <= 0 then
			return 0
		end
	end
	return math.min(most, TurretBuild.idleFor(self))
end

function LiquidTurretBuild.useAmmo(self: any): any
	local ammoTypes, liquids = self.block.ammoTypes, self.liquids
	if self:cheating() then
		return ammoTypes:get(liquids:current())
	end
	local bulletType = ammoTypes:get(liquids:current())
	liquids:remove(liquids:current(), f32(1 / bulletType.ammoMultiplier))
	return bulletType
end

function LiquidTurretBuild.peekAmmo(self: any): any
	return self.block.ammoTypes:get(self.liquids:current())
end

function LiquidTurretBuild.hasAmmo(self: any): boolean
	local bulletType = self.block.ammoTypes:get(self.liquids:current())
	return bulletType ~= nil and self.liquids:currentAmount() >= f32(1 / bulletType.ammoMultiplier)
end

function LiquidTurretBuild.acceptItem(_self: any, _source: any, _item: any): boolean
	return false
end
Idle.accepting(LiquidTurretBuild, Idle.never)

function LiquidTurretBuild.acceptLiquid(self: any, _source: any, liquid: any): boolean
	local ammoTypes, liquids = self.block.ammoTypes, self.liquids
	local current = liquids:current()
	return ammoTypes:get(liquid) ~= nil
		and (
			current == liquid
			or not ammoTypes:containsKey(current)
			or liquids:get(current) <= f32(f32(1 / ammoTypes:get(current).ammoMultiplier) + f32(0.001))
		)
end
Idle.acceptingLiquid(LiquidTurretBuild.acceptLiquid)

-- Whether x is a LiquidTurret: its class, or a superclass of its class, is LiquidTurret.
function LiquidTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidTurret
