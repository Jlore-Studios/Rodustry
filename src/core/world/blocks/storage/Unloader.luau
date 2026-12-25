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
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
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
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local f32 = Num.f32

local takesItem = BuildingComp.takesItem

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
		-- Not in upstream: what getMaximumAccepted answers for any item, or false if it has to be asked (tradesOf).
		room = false,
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
	if x.notStorage ~= y.notStorage then --priority to core and core containers always
		return if y.notStorage then 1 else -1
	end
	local xGives, xTakes, yGives, yTakes = x.canUnload, x.canLoad, y.canUnload, y.canLoad
	if xGives ~= yGives or xTakes ~= yTakes then
		local unloadPriority = compareBool(xGives and not xTakes, yGives and not yTakes) --priority to receive if it cannot give
		if unloadPriority ~= 0 then
			return unloadPriority
		end
		local loadPriority = compareBool(xGives or not xTakes, yGives or not yTakes) --priority to give if it cannot receive
		if loadPriority ~= 0 then
			return loadPriority
		end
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

-- What it keeps of possibleBlocks, as BuildingComp does of a building's neighbors (keepNear), so that most items are ruled out
-- without a question: how many can ever give something, and the slots of the items that anybody can ever take, in order. Then for each
-- that can give its ContainerStat, the building and whether canUnload has to be asked, and after them for each that can ever take
-- something its ContainerStat, the building and what itemsWanted says of it. Each ContainerStat gets its `room`.
-- onProximityUpdate forgets it as well, since it makes possibleBlocks anew.
local GIVER, RECEIVER = 3, 4

local function tradesOf(self: any): { any }
	local near = self.near
	if near and near.trades then
		return near.trades
	end
	local trades: { any } = { 0, {} }
	local pbi, size = self.possibleBlocks.items, self.possibleBlocks.size
	for i = 1, size do
		local pb = pbi[i]
		local other = pb.building
		-- Building's own goes by the block alone
		local asks = other.canUnload ~= Building.canUnload
		if other.items ~= nil and (asks or other:canUnload()) then
			trades[1] += 1
			table.move({ pb, other, asks }, 1, GIVER, #trades + 1, trades)
		end
	end
	for i = 1, size do
		local pb = pbi[i]
		local filter, most = BuildingComp.itemsWanted(pb.building)
		if pb.notStorage and filter ~= nil then
			table.move({ pb, pb.building, filter, most }, 1, RECEIVER, #trades + 1, trades)
		end
		pb.room = if pb.building.getMaximumAccepted == BuildingComp.getMaximumAccepted
			then pb.building.block.itemCapacity
			else false
	end
	for slot = 1, #Unloader.allItems do
		for at = trades[1] * GIVER + 3, #trades, RECEIVER do
			local filter = trades[at + 2]
			if not filter or filter[slot] then
				table.insert(trades[2], slot)
				break
			end
		end
	end
	return BuildingComp.keepNear(self, "trades", trades)
end

function UnloaderBuild.isPossibleItem(self: any, item: any): boolean
	local providers, receivers = 0, 0
	local provider: any, receiver: any = nil, nil

	--set the stats of buildings in possibleBlocks while we are at it
	local pbi = self.possibleBlocks.items
	for i = 1, self.possibleBlocks.size do
		pbi[i].canLoad, pbi[i].canUnload = false, false
	end
	local slot = item.id + 1
	local trades = tradesOf(self)
	local first = trades[1] * GIVER + 3
	for at = 3, first - 1, GIVER do
		local other = trades[at + 1]
		if other.items.items[slot] > 0 and (not trades[at + 2] or other:canUnload()) then
			provider = trades[at]
			provider.canUnload = true
			providers += 1
		end
	end
	for at = first, #trades, RECEIVER do
		local filter = trades[at + 2]
		if (not filter or filter[slot]) and takesItem(self, trades[at + 1], filter, trades[at + 3], item, slot) then
			receiver = trades[at]
			receiver.canLoad = true
			receivers += 1
		end
	end

	--thats also handling framerate issues and slow conveyor belts, to avoid skipping items if nulloader
	return providers > 0 and receivers > 0 and (providers > 1 or receivers > 1 or provider ~= receiver)
end

-- While nextItem looks: for each that can give something now, how much it holds by slot, and where in the trades its ContainerStat is.
-- Nothing of a building may stay in them: it would hold its whole world once that is gone. So givers are numbers, and stocks are let go of.
local stocks: { { number } | false }, givers: { number } = {}, {}

-- What isPossibleItem leaves of an item for which `found` is the first in the trades that takes it, but for `passed`, which wasn't asked.
local function noteStats(
	self: any,
	trades: { any },
	giving: number,
	found: number,
	passed: any,
	item: any,
	slot: number
)
	local pbi = self.possibleBlocks.items
	for i = 1, self.possibleBlocks.size do
		pbi[i].canLoad, pbi[i].canUnload = false, false
	end
	for giver = 1, giving do
		if (stocks[giver] :: { number })[slot] > 0 then
			trades[givers[giver]].canUnload = true
		end
	end
	trades[found].canLoad = true
	for taker = trades[1] * GIVER + 3, #trades, RECEIVER do
		if taker > found or (taker < found and trades[taker] == passed) then
			local filter = trades[taker + 2]
			trades[taker].canLoad = (not filter or filter[slot])
				and takesItem(self, trades[taker + 1], filter, trades[taker + 3], item, slot)
		end
	end
end

-- The item to move next, or nil, and the last that upstream's search asks isPossibleItem of. Goes by what isPossibleItem would say, with no more questions
-- than that takes. With `note` the stats of an item that it finds are what isPossibleItem leaves, without asking anybody again.
local function nextItem(self: any, note: boolean?): (any, any)
	local trades, sortItem = tradesOf(self), self.sortItem
	local first, last = trades[1] * GIVER + 3, #trades
	--selects the next item for nulloaders
	--inspired of nextIndex() but for all "proximity" (possibleBlocks) at once, and also way more powerful
	local allItems = Unloader.allItems
	local l, rotations = #allItems, self.rotations
	local giving = 0
	local found: any = nil
	-- whether anybody takes
	if last >= first then
		for at = 3, first - 1, GIVER do
			local other = trades[at + 1]
			if not trades[at + 2] or other:canUnload() then
				giving += 1
				stocks[giving], givers[giving] = other.items.items, at
			end
		end
	end
	if giving > 0 then
		-- those that somebody can take, from the item after the last one on, all the way round
		local slots: { number } = trades[2]
		local count, at = #slots, 1
		if sortItem ~= nil then
			count = 1
		else
			local from = (rotations + 1) % l + 1
			while at <= count and slots[at] < from do
				at += 1
			end
		end
		for _ = 1, count do
			local slot
			if sortItem ~= nil then
				slot = sortItem.id + 1
			else
				if at > count then
					at = 1
				end
				slot = slots[at]
				at += 1
			end
			local provider: any, more = nil, false
			for giver = 1, giving do
				if (stocks[giver] :: { number })[slot] > 0 then
					if provider ~= nil then
						more = true
						break
					end
					provider = trades[givers[giver]]
				end
			end
			if provider == nil then
				continue
			end
			local item = if sortItem ~= nil then sortItem else allItems[slot]
			for taker = first, last, RECEIVER do
				local filter = trades[taker + 2]
				if
					(not filter or filter[slot])
					and (more or trades[taker] ~= provider)
					and takesItem(self, trades[taker + 1], filter, trades[taker + 3], item, slot)
				then
					found = item
					if note then
						noteStats(self, trades, giving, taker, if more then nil else provider, item, slot)
					end
					break
				end
			end
			if found ~= nil then
				break
			end
		end
		for giver = 1, giving do
			stocks[giver] = false
		end
		if found ~= nil then
			return found, found
		end
	end
	return nil, if sortItem ~= nil then sortItem else allItems[rotations % l + 1]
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
	self:proximityChanged()
end

-- How full a building is of an item, of what it takes at most.
local function loadFactor(other: any, item: any): number
	local maxAccepted = other:getMaximumAccepted(item)
	return if maxAccepted == 0 or other.items == nil then 0 else f32(other.items:get(item) / f32(maxAccepted))
end

function UnloaderBuild.updateTile(self: any)
	local speed, possibleBlocks = self.block.speed, self.possibleBlocks
	self.unloadTimer = f32(self.unloadTimer + f32(Time.delta * self.timeScale))
	self.foundNone = false
	if self.unloadTimer < speed or possibleBlocks.size < 2 then
		return
	end
	local item, asked = nextItem(self, true)

	if item ~= nil then
		self.rotations = item.id --next rotation for nulloaders --TODO maybe if(sortItem == null)
		local pbi = possibleBlocks.items

		for i = 1, possibleBlocks.size do
			local pb = pbi[i]
			local room, other = pb.room, pb.building
			pb.loadFactor = if room
					and room ~= 0
					and other.items ~= nil
				then f32(other.items.items[item.id + 1] / f32(room))
				else loadFactor(other, item)
			pb.lastUsed = (pb.lastUsed + 1) % Integer.MAX_VALUE --increment the priority if not used
		end

		-- possibleBlocks.sort(comparator): the few there are, each put in its place among those before it
		for i = 2, possibleBlocks.size do
			local pb, at = pbi[i], i
			while at > 1 and comparator(pbi[at - 1], pb) > 0 do
				pbi[at] = pbi[at - 1]
				at -= 1
			end
			pbi[at] = pb
		end
		self:unloadAccumulate(item)
	else
		-- canLoad and canUnload are what upstream's last question leaves
		self:isPossibleItem(asked)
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

-- It rests while there is nothing for it to move. The timer is at its most then. It is sure of that at once: what its update looked at is as it was,
-- since it moved nothing, and it goes by no efficiency.
function UnloaderBuild.idleFor(self: any, updated: boolean?): (number, number?, boolean?)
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
		if not looked and (nextItem(self)) ~= nil then
			return 0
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
	return Idle.steady(self), nil, true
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
	-- Until something is moved, all is as it was when the stats were made (updateTile): nobody is asked again.
	local fresh = true

	while self.unloadTimer >= speed do
		self.dumpingTo = nil
		self.dumpingFrom = nil

		--choose the building to accept the item
		for i = 1, pbs do
			local pb = pbi[i]
			if pb.canLoad and (fresh or pb.building:acceptItem(self, item)) then
				self.dumpingTo = pb
				break
			end
		end

		--choose the building to take the item from
		for i = pbs, 1, -1 do
			local pb = pbi[i]
			if
				pb.canUnload
				and (fresh or (pb.building:canUnload() and pb.building.items ~= nil and pb.building.items:has(item)))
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

		if not fresh then
			dumpingFrom.loadFactor = loadFactor(from, item)
			dumpingTo.loadFactor = loadFactor(to, item)
		end
		fresh = false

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
