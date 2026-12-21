--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/LiquidTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and setStats; no building.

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
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LiquidTurretBuild, upstream's inner class, comes with the buildings,
--     and with it the fire hunting.
--   - The loop and shoot sounds are nil, as every block's are.
local ConsumeLiquidFilter = require("../../../consumers/ConsumeLiquidFilter")
local Fx = require("../../../../content/Fx")
local Num = require("../../../../java/Num")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")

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
	self.loopSound = nil -- Sounds.loopSpray (sounds aren't ported)
	self.shootSound = nil -- Sounds.none (sounds aren't ported)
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
