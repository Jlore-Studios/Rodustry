--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ItemTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats and limitRange; no building.

-- A turret fed items, each accepted item firing its own bullet type. init adds the item
-- filter consumer that takes them: upstream's anonymous ConsumeItemFilter subclass, here
-- one instance carrying its overrides (an efficiency that reads the building's held ammo,
-- an empty display, and a build that waits for the UI tables like the base class's).
--
-- The translation:
--   - ammo takes its item, bullet pairs as one Luau array, as a Java varargs parameter
--     does (CLAUDE.md rule 3), and hands them to OrderedMap.of.
--   - limitRange() and limitRange(margin) are one method, the margin optional at
--     upstream's 9; Turret's limitRange(bullet, margin) is called as Turret's.
--   - init first puts a dumped ammoTypes back in its OrderedMap (adoptAmmoTypes,
--     port-only, as Block.init does its maps), since the overlap walk and the filter read
--     it as a map; upstream's is born one.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ItemTurretBuild and its ItemEntry, upstream's inner classes, come with
--     the buildings. The consumer's efficiency reads a building's ammo and cheating()
--     as upstream's reads an ItemTurretBuild's.
--   - UI: setBars' ammo bar is stored under its name, its contents
--     error, as every bar's do.
local ConsumeItemFilter = require("../../../consumers/ConsumeItemFilter")
local Num = require("../../../../java/Num")
local OrderedMap = require("../../../../arc/struct/OrderedMap")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")

local ItemTurret = setmetatable({}, Turret)
ItemTurret.__index = ItemTurret

export type ItemTurret = any

local function notPorted(what: string): never
	error(`ItemTurret: not yet ported ({what})`, 3)
end

-- A dumped ammoTypes (a plain table of pairs) back in its OrderedMap.
local function adoptAmmoTypes(self: ItemTurret)
	local value = self.ammoTypes
	if type(value) == "table" and getmetatable(value) == nil and value["$map"] ~= nil then
		local map = OrderedMap.new()
		for _, pair in value["$map"] do
			map:put(pair[1], pair[2])
		end
		self.ammoTypes = map
	end
end

function ItemTurret.construct(self: ItemTurret, name: string)
	Turret.construct(self, name)
	self.ammoTypes = OrderedMap.new()
	self.hasItems = true
end

function ItemTurret.new(name: string): ItemTurret
	local self = setmetatable({}, ItemTurret)
	ItemTurret.construct(self, name)
	return self
end

-- Sets the accepted ammo, as item, bullet, item, bullet.
function ItemTurret.ammo(self: ItemTurret, objects: { any })
	self.ammoTypes = OrderedMap.of(table.unpack(objects))
end

-- Trims every ammo bullet's life to this turret's range.
function ItemTurret.limitRange(self: ItemTurret, margin: number?)
	local m = if margin ~= nil then margin else 9
	for _, entry in self.ammoTypes:entries() do
		Turret.limitRange(self, entry.value, m)
	end
end

function ItemTurret.setStats(self: ItemTurret)
	Turret.setStats(self)

	self.stats:remove(Stat.itemCapacity)
	self.stats:add(Stat.ammo, StatValues.ammo(self.ammoTypes, self.name))
	self.stats:add(Stat.ammoCapacity, Num.idiv(self.maxAmmo, math.max(self.ammoPerShot, 1)), StatUnit.shots)
end

function ItemTurret.setBars(self: ItemTurret)
	Turret.setBars(self)

	self:addBar("ammo", function(_entity: any): any
		return notPorted("UI")
	end)
end

function ItemTurret.init(self: ItemTurret)
	adoptAmmoTypes(self)

	local consumer = ConsumeItemFilter.new(function(i: any): boolean
		return self.ammoTypes:containsKey(i)
	end)
	-- Upstream's anonymous subclass: valid while the turret can shoot, and nothing shown
	-- in the stats. Its build waits for the UI tables, as the base class's does.
	consumer.efficiency = function(_consumer: any, build: any): number
		local ammo = build.ammo
		return if ammo ~= nil
				and ammo.size > 0
				and (ammo:peek().amount >= self.ammoPerShot or build:cheating())
			then 1
			else 0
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

-- Whether x is an ItemTurret: its class, or a superclass of its class, is ItemTurret.
function ItemTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ItemTurret
