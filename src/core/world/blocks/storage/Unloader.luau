--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/storage/Unloader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: none but the language; a nulloader passes over items that nobody beside it has, for speed.

-- Balances one item (the configured one, or each in turn) between the blocks around
-- it, cores and core-linked storage included unless allowCoreUnload is off, one item
-- every speed ticks.
--
-- The translation: Item.class, the config key, is the Item module (Block's header),
-- and the handlers are upstream's assignments to the building's sortItem, live on
-- anything holding that field, as Sorter's are. allItems, upstream's static cache of
-- content.items(), is a module field, (re)filled by init; nil until then, as Java's
-- null is.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local CoreBlock = require("./CoreBlock")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local Item = require("../../../type/Item")
local ItemSelection = require("../ItemSelection")
local Num = require("../../../java/Num")
local Pool = require("../../../arc/util/pooling/Pool")
local Pools = require("../../../arc/util/pooling/Pools")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StorageBlock = require("./StorageBlock")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Unloader = setmetatable({}, Block)
Unloader.__index = Unloader

export type Unloader = any

-- Cached result of content.items()
Unloader.allItems = nil :: any

function Unloader.construct(self: Unloader, name: string)
	Block.construct(self, name)
	self.centerRegion = nil

	self.speed = f32(1)
	self.allowCoreUnload = true

	self.update = true
	self.solid = true
	self.health = 70
	self.hasItems = true
	self.configurable = true
	self.saveConfig = true
	self.itemCapacity = 0
	self.noUpdateDisabled = true
	self.clearOnDoubleTap = true
	self.unloadable = false
	self.drawCached = true
	self.drawDynamic = false

	self:config(Item, function(tile: any, item: any)
		tile.sortItem = item
	end)
	self:configClear(function(tile: any)
		tile.sortItem = nil
	end)
end

function Unloader.new(name: string): Unloader
	local self = setmetatable({}, Unloader)
	Unloader.construct(self, name)
	return self
end

function Unloader.init(self: Unloader)
	Block.init(self)

	Unloader.allItems = Vars.content:items():toArray()
end

function Unloader.setStats(self: Unloader)
	Block.setStats(self)
	self.stats:add(Stat.speed, f32(60 / self.speed), StatUnit.itemsSecond)
end

function Unloader.drawPlanConfig(self: Unloader, plan: any, _list: any)
	self:drawPlanConfigCenter(plan, plan.config, "unloader-center")
end

function Unloader.setBars(self: Unloader)
	Block.setBars(self)
	self:removeBar("items")
end

-- Java's Unloader.ContainerStat: what the unloader knows of one block beside it. reset() clears only the building, as
-- Java's does, so a stat taken from the pool again keeps its last use.
local ContainerStat = {}
ContainerStat.__index = ContainerStat
ContainerStat[Pool.Poolable] = true
Unloader.ContainerStat = ContainerStat

function ContainerStat.new(): any
	return setmetatable({
		building = nil,
		loadFactor = 0,
		canLoad = false,
		canUnload = false,
		-- Cached !(building instanceof StorageBuild)
		notStorage = false,
		lastUsed = 0,
	}, ContainerStat)
end

function ContainerStat.reset(self: any)
	self.building = nil
end

-- Java's Boolean.compare.
local function compareBool(x: boolean, y: boolean): number
	return if x == y then 0 elseif x then 1 else -1
end

-- Java's UnloaderBuild.comparator, which reads nothing of its building.
local function comparator(x: any, y: any): number
	--sort so it gives priority for blocks that can only either receive or give (not both), and then by load, and then by last use
	--highest = unload from, lowest = unload to
	local unloadCore = compareBool(not x.notStorage, not y.notStorage) --priority to core and core containers always
	if unloadCore ~= 0 then
		return unloadCore
	end
	local unloadPriority = compareBool(x.canUnload and not x.canLoad, y.canUnload and not y.canLoad) --priority to receive if it cannot give
	if unloadPriority ~= 0 then
		return unloadPriority
	end
	local loadPriority = compareBool(x.canUnload or not x.canLoad, y.canUnload or not y.canLoad) --priority to give if it cannot receive
	if loadPriority ~= 0 then
		return loadPriority
	end
	-- Float.compare: a load factor is never NaN or -0.
	if x.loadFactor ~= y.loadFactor then
		return if x.loadFactor < y.loadFactor then -1 else 1
	end
	return Integer.compare(y.lastUsed, x.lastUsed) --inverted
end

-- Java's Unloader.UnloaderBuild.
local UnloaderBuild = setmetatable({}, Building)
UnloaderBuild.__index = UnloaderBuild
Unloader.UnloaderBuild = UnloaderBuild
Unloader.buildClass = UnloaderBuild

function UnloaderBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.unloadTimer = 0
	self.rotations = 0
	self.sortItem = nil
	-- Whether its last update looked at every item and found none to move.
	self.foundNone = false
	self.dumpingFrom = nil
	self.dumpingTo = nil
	self.possibleBlocks = Seq.new()
end

function UnloaderBuild.isPossibleItem(self: any, item: any): boolean
	local hasProvider = false
	local hasReceiver = false
	local isDistinct = false

	local slot = item.id + 1
	local pbi = self.possibleBlocks.items
	for i = 1, self.possibleBlocks.size do
		local pb = pbi[i]
		local other = pb.building
		local items = other.items

		--set the stats of buildings in possibleBlocks while we are at it
		pb.canLoad = pb.notStorage and other:acceptItem(self, item)
		pb.canUnload = items ~= nil and items.items[slot] > 0 and other:canUnload()

		--thats also handling framerate issues and slow conveyor belts, to avoid skipping items if nulloader
		isDistinct = isDistinct or (hasProvider and pb.canLoad) or (hasReceiver and pb.canUnload)
		hasProvider = hasProvider or pb.canUnload
		hasReceiver = hasReceiver or pb.canLoad
	end
	return isDistinct
end

-- The first i from `first` on whose item, (rotations + i + 1) % l, a block beside this one holds, or l - 1. For an item
-- that none holds, isPossibleItem is false.
local function nextHeld(pbi: { any }, size: number, rotations: number, first: number, l: number): number
	local best = l - 1
	for j = 1, size do
		local items = pbi[j].building.items
		if items ~= nil then
			local counts = items.items
			for i = first, best - 1 do
				if counts[(rotations + i + 1) % l + 1] > 0 then
					best = i
					break
				end
			end
		end
	end
	return best
end

function UnloaderBuild.onProximityUpdate(self: any)
	--filter all blocks in the proximity that will never be able to trade items

	Building.onProximityUpdate(self)
	local possibleBlocks, proximity = self.possibleBlocks, self.proximity
	Pools.freeAll(possibleBlocks, true)
	possibleBlocks:clear()

	--check item length for data patches - this method is called upon world load; keep it out of the update loop
	if #Unloader.allItems ~= Vars.content:items().size then
		Unloader.allItems = Vars.content:items():toArray()
	end

	for i = 0, proximity.size - 1 do
		local other = proximity:get(i)
		if not other:interactable(self.team) then
			continue --avoid blocks of the wrong team
		end

		--partial check
		local isStorage = Building.instanceOf(other, StorageBlock.StorageBuild)
		local canLoad = not (Building.instanceOf(other, CoreBlock.CoreBuild) or isStorage)
		local canUnload = other:canUnload()
			and (self.block.allowCoreUnload or canLoad or (isStorage and other.linkedCore == nil))
			and other.items ~= nil

		if canLoad or canUnload then --avoid blocks that can neither give nor receive items
			local pb = Pools.obtain(ContainerStat, ContainerStat.new)
			pb.building = other
			pb.notStorage = canLoad
			--TODO store the partial canLoad/canUnload?
			possibleBlocks:add(pb)
		end
	end
end

-- How full a building is of an item, of what it takes at most.
local function loadFactor(other: any, item: any): number
	local maxAccepted = other:getMaximumAccepted(item)
	return if maxAccepted == 0 or other.items == nil then 0 else f32(other.items:get(item) / f32(maxAccepted))
end

function UnloaderBuild.updateTile(self: any)
	local speed, possibleBlocks = self.block.speed, self.possibleBlocks
	self.unloadTimer = f32(self.unloadTimer + self:delta())
	self.foundNone = false
	if self.unloadTimer < speed or possibleBlocks.size < 2 then
		return
	end
	local item: any = nil

	if self.sortItem ~= nil then
		if self:isPossibleItem(self.sortItem) then
			item = self.sortItem
		end
	else
		--selects the next item for nulloaders
		--inspired of nextIndex() but for all "proximity" (possibleBlocks) at once, and also way more powerful
		local allItems = Unloader.allItems
		local l = #allItems
		local rotations, pbi, size = self.rotations, possibleBlocks.items, possibleBlocks.size
		local i = 0
		while i < l do
			-- Items that nobody has are passed over, but not the last: canLoad and canUnload stay what upstream's last
			-- isPossibleItem leaves.
			i = nextHeld(pbi, size, rotations, i, l)
			local possibleItem = allItems[(rotations + i + 1) % l + 1]

			if self:isPossibleItem(possibleItem) then
				item = possibleItem
				break
			end
			i += 1
		end
	end

	if item ~= nil then
		self.rotations = item.id --next rotation for nulloaders --TODO maybe if(sortItem == null)
		local pbi = possibleBlocks.items

		for i = 1, possibleBlocks.size do
			local pb = pbi[i]
			pb.loadFactor = loadFactor(pb.building, item)
			pb.lastUsed = (pb.lastUsed + 1) % Integer.MAX_VALUE --increment the priority if not used
		end

		possibleBlocks:sort(comparator)
		self:unloadAccumulate(item)
	else
		self.unloadTimer = Num.min(self.unloadTimer, speed)
		self.foundNone = true
	end
end

-- Whether what canUnload says of a building changes only when the building does.
local function saysWhen(other: any): boolean
	local canUnload = getmetatable(other).canUnload
	return canUnload == Building.canUnload
		or canUnload == StorageBlock.StorageBuild.canUnload
		or canUnload == CoreBlock.CoreBuild.canUnload
end

-- It rests while there is nothing for it to move. The timer is at its most then.
function UnloaderBuild.idleFor(self: any, updated: boolean?): number
	-- its update has just looked at every item
	local looked = updated and self.foundNone
	local possibleBlocks = self.possibleBlocks
	local pbi, size = possibleBlocks.items, possibleBlocks.size
	if not self.enabled then
		return 0
	elseif size >= 2 then
		if self.unloadTimer ~= self.block.speed then
			return 0
		end
		if not looked and self.sortItem ~= nil then
			if self:isPossibleItem(self.sortItem) then
				return 0
			end
		elseif not looked then
			local allItems = Unloader.allItems
			local l, i = #allItems, 0
			while i < l do
				i = nextHeld(pbi, size, self.rotations, i, l)
				if self:isPossibleItem(allItems[(self.rotations + i + 1) % l + 1]) then
					return 0
				end
				i += 1
			end
		end
		for i = 1, size do
			local pb = pbi[i]
			local other = pb.building
			if not saysWhen(other) or (pb.notStorage and not Idle.watchAccept(other, self, self)) then
				return 0
			end
			if other.items ~= nil then
				Idle.watchKinds(other.items, self)
			end
			-- its core, for one
			Idle.follow(other, self)
		end
	end
	return Idle.steady(self)
end

function UnloaderBuild.catchUp(self: any, idle: any, from: number, to: number)
	if self.possibleBlocks.size < 2 then
		self.unloadTimer = Idle.counter(idle, self.unloadTimer, math.huge, self.timeScale, 1, from, to)
	end
end

--allow dumping regardless of framerate. The expensive checks such as isPossibleItem() are still dependant on update()
function UnloaderBuild.unloadAccumulate(self: any, item: any)
	if item == nil then
		return
	end

	local speed = self.block.speed
	local any = false
	local pbi = self.possibleBlocks.items
	local pbs = self.possibleBlocks.size

	while self.unloadTimer >= speed do
		self.dumpingTo = nil
		self.dumpingFrom = nil

		--choose the building to accept the item
		for i = 1, pbs do
			local pb = pbi[i]
			if pb.canLoad and pb.building:acceptItem(self, item) then
				self.dumpingTo = pb
				break
			end
		end

		--choose the building to take the item from
		for i = pbs, 1, -1 do
			local pb = pbi[i]
			if
				pb.canUnload
				and pb.building:canUnload()
				and pb.building.items ~= nil
				and pb.building.items:has(item)
			then
				self.dumpingFrom = pb
				break
			end
		end

		local dumpingFrom, dumpingTo = self.dumpingFrom, self.dumpingTo
		if dumpingFrom == nil or dumpingTo == nil then
			break
		end

		local from = dumpingFrom.building
		local to = dumpingTo.building

		dumpingFrom.loadFactor = loadFactor(from, item)
		dumpingTo.loadFactor = loadFactor(to, item)

		--trade the items
		if dumpingFrom.loadFactor ~= dumpingTo.loadFactor or not dumpingFrom.canLoad then
			to:handleItem(self, item)
			from:removeStack(item, 1)
			dumpingFrom.lastUsed = 0
			dumpingTo.lastUsed = 0
			self.unloadTimer = f32(self.unloadTimer - speed)
			any = true
		else
			break
		end
	end

	if not any then
		self.unloadTimer = Num.min(self.unloadTimer, speed)
	end
end

function UnloaderBuild.draw(self: any)
	Building.draw(self)

	Draw.color(if self.sortItem == nil then Color.clear else self.sortItem.color)
	Draw.rect(self.block.centerRegion, self.x, self.y)
	Draw.color()
end

function UnloaderBuild.drawSelect(self: any)
	Building.drawSelect(self)
	self:drawItemSelection(self.sortItem)
end

function UnloaderBuild.configured(self: any, builder: any, value: any)
	Building.configured(self, builder, value)

	if not Vars.headless then
		self:recache()
	end
end

function UnloaderBuild.buildConfiguration(self: any, table: any)
	local block = self.block
	ItemSelection.buildTable(block, table, Vars.content:items(), function(): any
		return self.sortItem
	end, function(value: any)
		self:configure(value)
	end, block.selectionRows, block.selectionColumns)
end

function UnloaderBuild.config(self: any): any
	return self.sortItem
end

function UnloaderBuild.version(_self: any): number
	return 1
end

function UnloaderBuild.write(self: any, write: any)
	Building.write(self, write)
	write:s(if self.sortItem == nil then -1 else self.sortItem.id)
end

function UnloaderBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	local id = if revision == 1 then read:s() else read:b()
	self.sortItem = if id == -1 then nil else Vars.content:item(id)
end

-- Whether x is an Unloader: its class, or a superclass of its class, is Unloader.
function Unloader.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Unloader then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Unloader
