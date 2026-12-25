--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ItemTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A turret fed items, each accepted item firing its own bullet type. init adds the item
-- filter consumer that takes them: upstream's anonymous ConsumeItemFilter subclass, here
-- one instance carrying its overrides (an efficiency that reads the building's held ammo,
-- an empty display, and a build that marks the ammo it fires next).
--
-- The translation:
--   - ammo takes its item, bullet pairs as one Luau array, as a Java varargs parameter
--     does (CLAUDE.md rule 3), and hands them to OrderedMap.of.
--   - limitRange() and limitRange(margin) are one method, the margin optional at
--     upstream's 9; Turret's limitRange(bullet, margin) is called as Turret's.
--   - init first puts a dumped ammoTypes back in its OrderedMap (adoptAmmoTypes,
--     port-only, as Block.init does its maps), since the overlap walk and the filter read
--     it as a map; upstream's is born one.
local Bar = require("../../../../ui/Bar")
local Neighbors = require("../../../../entities/Neighbors")
local Pal = require("../../../../graphics/Pal")
local Building: any = require("../../../../entities/Building")
local ConsumeItemFilter = require("../../../consumers/ConsumeItemFilter")
local EventType = require("../../../../game/EventType")
local Events = require("../../../../arc/Events")
local Image = require("../../../../arc/scene/ui/Image") :: any
local Items: any = require("../../../../content/Items")
local Idle = require("../../../../entities/Idle")
local LAccess = require("../../../../logic/LAccess")
local MultiReqImage = require("../../../../ui/MultiReqImage") :: any
local Num = require("../../../../java/Num")
local OrderedMap = require("../../../../arc/struct/OrderedMap")
local ReqImage = require("../../../../ui/ReqImage") :: any
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")
local Vars = require("../../../../Vars")

local f32 = Num.f32
local Trigger = EventType.Trigger

local ItemTurret = setmetatable({}, Turret)
ItemTurret.__index = ItemTurret

export type ItemTurret = any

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

	self:addBar("ammo", function(entity: any): any
		return Bar.new("stat.ammo", Pal.ammo, function(): number
			return f32(entity.totalAmmo / self.maxAmmo)
		end)
	end)
end

function ItemTurret.init(self: ItemTurret)
	adoptAmmoTypes(self)

	local consumer = ConsumeItemFilter.new(function(i: any): boolean
		return self.ammoTypes:containsKey(i)
	end)
	-- Upstream's anonymous subclass.
	consumer.build = function(_consumer: any, build: any, table_: any)
		local image = MultiReqImage.new()
		Vars.content:items():each(function(i: any): boolean
			return consumer.filter(i) and i:unlockedNow()
		end, function(item: any)
			image:add(ReqImage.new(Image.new(item.uiIcon), function(): boolean
				return Building.instanceOf(build, ItemTurret.ItemTurretBuild)
					and not build.ammo:isEmpty()
					and build.ammo:peek().item == item
			end))
		end)

		table_:add(image):size(8 * 4)
	end
	--valid when it can shoot
	consumer.efficiency = function(_consumer: any, build: any): number
		return if Building.instanceOf(build, ItemTurret.ItemTurretBuild)
				and build.ammo.size > 0
				and (build.ammo:peek().amount >= self.ammoPerShot or build:cheating())
			then 1
			else 0
	end
	--don't display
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

-- Upstream's inner class ItemEntry. Its turret, Java's outer instance, is the first argument of new.
local AmmoEntry: any = Turret.AmmoEntry
local ItemEntry: any = setmetatable({}, AmmoEntry)
ItemEntry.__index = ItemEntry
ItemTurret.ItemEntry = ItemEntry

function ItemEntry.new(turret: any, item: any, amount: number): any
	local self: any = setmetatable({}, ItemEntry)
	AmmoEntry.construct(self)
	self.turret = turret
	self.item = item
	self.amount = amount
	return self
end

function ItemEntry.type(self: any): any
	return self.turret.ammoTypes:get(self.item)
end

function ItemEntry.toString(self: any): string
	return `ItemEntry\{item={self.item:toString()}, amount={self.amount}\}`
end

-- Upstream's inner class ItemTurretBuild.
local TurretBuild: any = Turret.TurretBuild
local ItemTurretBuild: any = setmetatable({}, TurretBuild)
ItemTurretBuild.__index = ItemTurretBuild
ItemTurret.ItemTurretBuild = ItemTurretBuild
ItemTurret.buildClass = ItemTurretBuild

function ItemTurretBuild.onProximityAdded(self: any)
	TurretBuild.onProximityAdded(self)

	--add first ammo item to cheaty blocks so they can shoot properly
	local ammoTypes = self.block.ammoTypes
	if not self:hasAmmo() and self:cheating() and ammoTypes.size > 0 then
		self:handleItem(self, ammoTypes:keys():next())
	end
end
Neighbors.again(ItemTurretBuild.onProximityAdded, function(self: any): boolean
	return self:hasAmmo() or not self:cheating()
end)

function ItemTurretBuild.senseObject(self: any, sensor: any): any
	if sensor == LAccess.currentAmmoType then
		return if self.ammo.size > 0 then self.ammo:peek().item else nil
	end
	return TurretBuild.senseObject(self, sensor)
end

function ItemTurretBuild.getAmmoContent(self: any): any
	return if self.ammo.size > 0 then self.ammo:peek().item else nil
end

function ItemTurretBuild.getAmmoFraction(self: any): number
	return f32(self.totalAmmo / self.block.maxAmmo)
end

function ItemTurretBuild.acceptStack(self: any, item: any, amount: number, _source: any): number
	local block = self.block
	local bulletType = block.ammoTypes:get(item)

	if bulletType == nil then
		return 0
	end

	return math.min(Num.toInt(f32((block.maxAmmo - self.totalAmmo) / bulletType.ammoMultiplier)), amount)
end

function ItemTurretBuild.handleStack(self: any, item: any, amount: number, _source: any)
	for _ = 1, amount do
		self:handleItem(nil, item)
	end
end

--currently can't remove items from turrets.
function ItemTurretBuild.removeStack(_self: any, _item: any, _amount: number): number
	return 0
end

function ItemTurretBuild.handleItem(self: any, _source: any, item: any)
	--TODO instead of all this "entry" crap, turrets could just accept only one type of ammo at a time - simpler for both users and the code

	if item == Items.pyratite then
		Events.fire(Trigger.flameAmmo)
	end

	if self.totalAmmo == 0 then
		Events.fire(Trigger.resupplyTurret)
	end

	local bulletType = self.block.ammoTypes:get(item)
	if bulletType == nil then
		return
	end
	Idle.wake(self)
	-- Java's += of a float to an int casts the sum.
	self.totalAmmo = Num.toInt(f32(self.totalAmmo + bulletType.ammoMultiplier))

	--find ammo entry by type
	local ammo = self.ammo
	for i = 0, ammo.size - 1 do
		local entry = ammo:get(i)

		--if found, put it to the right
		if entry.item == item then
			entry.amount = Num.toInt(f32(entry.amount + bulletType.ammoMultiplier))
			ammo:swap(i, ammo.size - 1)
			return
		end
	end

	--must not be found
	ammo:add(ItemEntry.new(self.block, item, Num.toInt(bulletType.ammoMultiplier)))
end

function ItemTurretBuild.acceptItem(self: any, _source: any, item: any): boolean
	local bulletType = self.block.ammoTypes:get(item)
	return bulletType ~= nil and f32(self.totalAmmo + bulletType.ammoMultiplier) <= self.block.maxAmmo
end
-- acceptItem's ammoTypes, by the item's slot: the block's itemFilter if that says the same, as it does unless a patch took the ammo
-- out of what it consumes.
function ItemTurretBuild.itemsTaken(self: any): { boolean }
	local block = self.block
	local filter = block.itemFilter
	local taken, same = {}, true
	for _, item in Vars.content:items() do
		local slot = item.id + 1
		taken[slot] = block.ammoTypes:containsKey(item)
		same = same and taken[slot] == filter[slot]
	end
	return if same then filter else taken
end
-- useAmmo tells of it.
Idle.accepting(ItemTurretBuild, function(self: any, _source: any, who: any): boolean
	Idle.follow(self, who)
	return true
end)

function ItemTurretBuild.version(_self: any): number
	return 2
end

function ItemTurretBuild.write(self: any, write: any)
	TurretBuild.write(self, write)
	write:b(self.ammo.size)
	for i = 0, self.ammo.size - 1 do
		local entry = self.ammo:get(i)
		write:s(entry.item.id)
		write:s(entry.amount)
	end
end

function ItemTurretBuild.read(self: any, read: any, revision: number)
	TurretBuild.read(self, read, revision)
	self.ammo:clear()
	self.totalAmmo = 0
	local amount = read:ub()
	for _ = 1, amount do
		local item = (Vars :: any).content:item(if revision < 2 then read:ub() else read:s())
		local itemAmount = math.min(read:s(), self.block.maxAmmo)

		--only add ammo if this is a valid ammo type
		if item ~= nil and self.block.ammoTypes:containsKey(item) then
			self.totalAmmo += itemAmount
			self.ammo:add(ItemEntry.new(self.block, item, itemAmount))
		end
	end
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
