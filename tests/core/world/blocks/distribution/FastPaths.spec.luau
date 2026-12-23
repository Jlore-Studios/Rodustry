--!strict
-- Rodustry: original file (GPL-3.0).
-- What the faster updateTiles of a conveyor and an unloader leave out or write in place, and the worlds held to Java
-- don't reach: an unloader's choice of its next item against upstream's own loop, whatever its neighbours hold and take,
-- and a belt with items on it, which never falls asleep.
local Conveyor = require("../../../../../src/core/world/blocks/distribution/Conveyor")
local Item = require("../../../../../src/core/type/Item")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Time = require("../../../../../src/core/arc/util/Time")
local Unloader = require("../../../../../src/core/world/blocks/storage/Unloader")
local assert = require("../../../../assert")
local keep = require("../../../../keep")

local ITEMS = 6

-- Upstream's loop over every item, with its isPossibleItem: the id it chooses, or nil, and each neighbour's canLoad and
-- canUnload after it.
local function upstreams(neighbours: { any }, rotations: number): (number?, { { boolean } })
	local stats: { { boolean } } = {}
	for i = 0, ITEMS - 1 do
		local id = (rotations + i + 1) % ITEMS
		local hasProvider, hasReceiver, isDistinct = false, false, false
		for j, one in neighbours do
			local canLoad = one.notStorage and one.takes[id + 1]
			local canUnload = one.unloads and one.counts ~= nil and one.counts[id + 1] > 0
			stats[j] = { canLoad, canUnload }
			isDistinct = isDistinct or (hasProvider and canLoad) or (hasReceiver and canUnload)
			hasProvider = hasProvider or canUnload
			hasReceiver = hasReceiver or canLoad
		end
		if isDistinct then
			return id, stats
		end
	end
	return nil, stats
end

return keep({ Time, Unloader }, {
	["an unloader chooses the item that upstream's loop does"] = function()
		local allItems: { any } = {}
		for id = 0, ITEMS - 1 do
			allItems[id + 1] = setmetatable({ id = id }, Item)
		end
		Unloader.allItems = allItems
		Time.delta = 1

		local rand = Rand.new(9)
		local chosen, none = 0, 0
		for case = 1, 2000 do
			local neighbours: { any } = {}
			local possibleBlocks = Seq.new()
			for j = 1, rand:randomInt(2, 4) do
				local takes: { boolean }, counts: { number } = {}, {}
				for slot = 1, ITEMS do
					takes[slot] = rand:chance(0.3)
					counts[slot] = if rand:chance(0.3) then rand:randomInt(1, 3) else 0
				end
				local one = {
					takes = takes,
					counts = if rand:chance(0.1) then nil else counts,
					notStorage = rand:chance(0.8),
					unloads = rand:chance(0.8),
				}
				neighbours[j] = one
				local building = {
					items = if one.counts == nil then nil else { items = one.counts },
					acceptItem = function(_self: any, _source: any, item: any): boolean
						return takes[item.id + 1]
					end,
					canUnload = function(_self: any): boolean
						return one.unloads
					end,
					getMaximumAccepted = function(_self: any, _item: any): number
						return 0
					end,
				}
				local stat = Unloader.ContainerStat.new()
				stat.building = building
				stat.notStorage = one.notStorage
				stat.neighbour = j
				possibleBlocks:add(stat)
			end

			local rotations = rand:randomInt(0, ITEMS - 1)
			local unloaded: any = nil
			local build: any = setmetatable({
				block = { speed = 1 },
				unloadTimer = 0,
				timeScale = 1,
				rotations = rotations,
				possibleBlocks = possibleBlocks,
				unloadAccumulate = function(_self: any, item: any)
					unloaded = item
				end,
			}, Unloader.UnloaderBuild)
			build:updateTile()

			local id, stats = upstreams(neighbours, rotations)
			assert.equal(if unloaded == nil then nil else unloaded.id, id, `case {case}`)
			assert.equal(build.rotations, if id == nil then rotations else id, `case {case}: rotations`)
			for i = 0, possibleBlocks.size - 1 do
				local stat = possibleBlocks:get(i)
				assert.equal({ stat.canLoad, stat.canUnload }, stats[stat.neighbour], `case {case}: neighbour {i}`)
			end
			if id == nil then
				none += 1
			else
				chosen += 1
			end
		end
		assert.truthy(chosen > 200 and none > 200, `{chosen} chosen, {none} not`)
	end,

	["a belt with items on it doesn't fall asleep, and one that sleeps wakes"] = function()
		Time.delta = 1
		local woken = 0
		local build: any = setmetatable({
			block = { speed = 0.03 },
			len = 1,
			ids = { {} },
			xs = { 0 },
			ys = { 0 },
			aligned = false,
			efficiency = 1,
			timeScale = 1,
			blendbits = 0,
			clogHeat = 0,
			sleepTime = 59,
			sleeping = false,
			noSleep = function(_self: any)
				woken += 1
			end,
		}, Conveyor.ConveyorBuild)
		build:updateTile()
		assert.equal(build.sleepTime, 0)
		assert.equal(woken, 0)
		build.sleeping = true
		build:updateTile()
		assert.equal(woken, 1)
	end,
})
