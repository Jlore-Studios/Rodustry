--!strict
-- Rodustry: original file (GPL-3.0).
-- The conveyors whose items are in lists of their own (BeltFlow.luau): whoever looks at one, saves it or changes it finds what it would be if it had
-- every update, to the bit, and nothing that is kept of one outlives what it was kept for. BeltRest.spec plays random worlds of them.
local assert = require("../../../../assert")
local heap = require("../../../../../tools/memory/heap")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local BeltFlow: any = require("../../../../../src/core/world/blocks/distribution/BeltFlow")
local ByteArrayOutputStream = require("../../../../../src/core/java/ByteArrayOutputStream")
local Conveyor: any = require("../../../../../src/core/world/blocks/distribution/Conveyor")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Num = require("../../../../../src/core/java/Num")
local Rand: any = require("../../../../../src/core/arc/math/Rand")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")
local Writes = require("../../../../../src/core/arc/util/io/Writes")

local WIDTH, HEIGHT = 40, 20

-- Lines from left to right, one above the other: a plain one, one of two speeds that turns, one beside unloaders, and one through a sorter and
-- a gate, which others join from the side. Each has its source at x 2 and its end at x 34.
local function lines(): { any }
	local blocks: { any } = { { block = "core-shard", x = 37, y = 17, team = "sharded" } }
	local function put(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, rotation = rotation or 0, team = "sharded" })
	end
	for _, y in { 2, 5, 9, 13 } do
		put("item-source", 2, y)
		put(if y == 13 then "router" else "item-void", 34, y)
	end
	for x = 3, 33 do
		put("titanium-conveyor", x, 2)
		put(if x < 18 then "conveyor" else "titanium-conveyor", x, 5)
		put(if x % 3 == 0 then "armored-conveyor" else "conveyor", x, 9)
		put(if x == 12 then "sorter" elseif x == 20 then "overflow-gate" else "conveyor", x, 13)
	end
	put("container", 10, 7)
	put("unloader", 12, 8)
	put("unloader", 9, 10)
	for _, x in { 7, 15, 27 } do
		put("item-source", x, 16)
		put("conveyor", x, 15, 3)
		put("titanium-conveyor", x, 14, 3)
	end
	return blocks
end

-- After so many ticks they have items to the end.
local WARM = 700

local ITEMS = { "copper", "lead", "sand", "coal" }

local opened: any = nil
local function open(blocks: { any }?): any
	opened = Api.createWorld({
		map = { width = WIDTH, height = HEIGHT, blocks = blocks or lines() } :: any,
		mode = "sandbox",
		seed = 5,
	})
	local at = 0
	for _, build in Groups.build do
		if build.block.name == "item-source" then
			at += 1
			build:configured(nil, Vars.content:item(ITEMS[at % #ITEMS + 1]))
		end
	end
	return opened
end

-- Many that rest, so that Idle's tidy, which looks after a few in each tick, doesn't come to a belt for a while.
local function crowd(blocks: { any })
	for x = 0, 35 do
		for y = 12, 14 do
			table.insert(blocks, { block = "mender", x = x, y = y, team = "sharded" })
		end
	end
end

local function belts(): { any }
	local found = {}
	for x = 0, WIDTH - 1 do
		for y = 0, HEIGHT - 1 do
			local build = Vars.world:build(x, y)
			if build ~= nil and Conveyor.instanceOf(build.block) then
				table.insert(found, build)
			end
		end
	end
	return found
end

local function within(): number
	local count = 0
	for _, build in belts() do
		count += if BeltFlow.within(build) then 1 else 0
	end
	return count
end

local function bits(value: any): string
	return if type(value) == "number" then tostring(Num.floatToIntBits(value)) else tostring(value)
end

-- What somebody does to one belt, and what that answers. Each looks at another part of it.
local DEEDS: { (build: any, rand: any) -> string } = {
	function(build)
		return `len {build.len}`
	end,
	function(build)
		local out = { `ys {build.len}` }
		for i = 1, build.len do
			table.insert(out, bits(build.ys[i]) .. bits(build.xs[i]) .. build.ids[i].name)
		end
		return table.concat(out, " ")
	end,
	function(build)
		return `mid {build.mid} minitem {bits(build.minitem)} heat {bits(build.clogHeat)} sleeps {bits(build.sleepTime)}`
	end,
	function(build)
		return `holds {build.items:total()} {build.items:get(Vars.content:item("sand"))} {build.items:first()}`
	end,
	function(build)
		return `senses {build:sense(LAccess.totalItems)} {bits(build:sense(LAccess.progress))}`
	end,
	function(build)
		local item = Vars.content:item("lead")
		return `accepts {build:acceptItem(Vars.world:build(build.tile.x - 1, build.tile.y) or build, item)} {build:acceptStack(
			item,
			3,
			nil
		)}`
	end,
	function(build, rand)
		return `loses {build:removeStack(Vars.content:item(ITEMS[rand:randomInt(3) + 1]), 1 + rand:randomInt(2))}`
	end,
	function(build)
		build:handleStack(Vars.content:item("coal"), build:acceptStack(Vars.content:item("coal"), 2, nil), nil)
		return "given"
	end,
	function(build)
		build:applyBoost(1.5, 25)
		return "faster"
	end,
	function(build)
		build:applySlowdown(0.5, 20)
		return "slower"
	end,
	function(build)
		-- one of another team takes nothing of this one, which knows it as its next all the same
		build:changeTeam(if build.team == Team.crux then Team.sharded else Team.crux)
		return "another team"
	end,
	function(build)
		build:control(LAccess.enabled, if build.enabled then 0 else 1)
		return "switched"
	end,
	function(build)
		-- as a unit's or a mod's code may, that goes by the fields
		Idle.wake(build)
		build.ys[1], build.xs[1] = 0.25, 0.5
		return "written to"
	end,
	function(build)
		local tile, block, rotation = build.tile, build.block, build.rotation
		tile:remove()
		tile:setBlock(block, Team.sharded, rotation)
		return "built anew"
	end,
	function(build)
		build.rotation = (build.rotation + 2) % 4
		build:updateProximity()
		return "turned"
	end,
}

-- Plays the lines, with one deed in so many ticks, and tells what those answered and what world was left.
local function play(rests: boolean, seed: number, ticks: number, every: number, saves: boolean): ({ string }, number)
	local rand, told, most = Rand.new(seed), {}, 0
	Idle.on = rests
	local world = open()
	world:step(WARM)
	for tick = 1, ticks do
		if tick % every == 0 then
			local all = belts()
			local build = all[rand:randomInt(#all - 1) + 1]
			local deed = rand:randomInt(#DEEDS - 1) + 1
			Idle.settled(build)
			table.insert(told, `tick {tick}, {build.tile.x},{build.tile.y}: {DEEDS[deed](build, rand)}`)
		end
		world:step()
		if tick % 40 == 0 then
			most = math.max(most, within())
			table.insert(told, `tick {tick}: {world:hash()}`)
			if saves then
				for _, build in belts() do
					local stream = ByteArrayOutputStream.new()
					build:writeAll(Writes.new(DataOutputStream.new(stream)))
					local hex = string.gsub(buffer.tostring(stream:toByteArray()), ".", function(byte: string): string
						return string.format("%02x", string.byte(byte))
					end)
					table.insert(told, `tick {tick}: {build.tile.x},{build.tile.y} is {hex}`)
				end
			end
		end
	end
	world:close()
	Idle.on = true
	return told, most
end

local function same(seed: number, ticks: number, every: number, saves: boolean)
	local all, none = play(false, seed, ticks, every, saves)
	local some, most = play(true, seed, ticks, every, saves)
	assert.equal(none, 0, "without rests they all are as upstream")
	assert.truthy(most > 40, `{most} are there at most`)
	for i, was in all do
		assert.equal(some[i], was, `seed {seed}`)
	end
end

local tests: { [string]: () -> () } = {
	["belts that work are there, and hardly ever have an update of their own"] = function()
		local world = open()
		world:step(WARM)
		local all = #belts()
		assert.truthy(within() > all * 0.9, `{within()} of {all}`)
		local updates, update = 0, Conveyor.ConveyorBuild.updateTile
		Conveyor.ConveyorBuild.updateTile = function(self: any)
			updates += 1
			update(self)
		end
		world:step(100)
		assert.truthy(updates < all * 100 * 0.05, `{updates} in 100 ticks of {all}`)
		world:close()
	end,

	["whoever looks at one or changes it finds it as with every update"] = function()
		for seed = 1, 4 do
			same(seed, 300, 3, false)
		end
	end,

	["and when a lot is done to them at once"] = function()
		for seed = 5, 6 do
			same(seed, 240, 1, false)
		end
	end,

	["a save has the same bytes"] = function()
		same(7, 200, 9, true)
	end,

	["a save leaves them where they are"] = function()
		local world = open()
		world:step(WARM)
		local before = within()
		world:save()
		assert.equal(within(), before)
		world:hash()
		world:close()
	end,

	["one that is only read rests on"] = function()
		local blocks: { any } = { { block = "core-shard", x = 37, y = 17, team = "sharded" } }
		table.insert(blocks, { block = "item-source", x = 2, y = 2, team = "sharded" })
		for x = 3, 12 do
			table.insert(blocks, { block = "conveyor", x = x, y = 2, rotation = 0, team = "sharded" })
		end
		local world = open(blocks)
		world:step(400)
		local build = Vars.world:build(8, 2)
		assert.truthy(BeltFlow.within(build) and Idle.rests(build), "the line is full")
		assert.truthy(build.len > 1)
		assert.truthy(not BeltFlow.within(build))
		assert.truthy(Idle.rests(build), "it rests as an ordinary conveyor")
		world:close()
	end,

	["a client draws and hears them where they are, as with every update"] = function()
		local told: { [boolean]: { string } } = { [false] = {}, [true] = {} }
		local ConveyorBuild = Conveyor.ConveyorBuild
		local drawHeld = ConveyorBuild.drawHeld
		local there = 0
		local ok, err = pcall(function()
			for rests, seen in told do
				ConveyorBuild.drawHeld = function(
					self: any,
					heat: number,
					len: number,
					xs: vector,
					ys: vector,
					...: any
				)
					local items: { any }, x, y = { ... }, { xs.x, xs.y, xs.z }, { ys.x, ys.y, ys.z }
					local out = { `{self.tile.x},{self.tile.y} heat {bits(heat)} scale {self.timeScale}` }
					for i = 1, len do
						table.insert(out, `{items[i].name} {bits(y[i])} {bits(x[i])}`)
					end
					table.insert(seen, table.concat(out, " "))
				end
				Idle.on = rests
				local rand = Rand.new(3)
				local world = open()
				for tick = 1, 260 do
					-- frames of any length, as a client's
					Time.setDeltaProvider(function(): number
						return if tick % 9 == 0 then 1.7 else 1
					end)
					world:step(if tick < 200 then 3 else 1)
					if tick % 11 == 0 then
						-- It is full to the end, and then goes on.
						Vars.world:build(34, 5).enabled = tick % 22 == 0
						belts()[rand:randomInt(40) + 1]:applyBoost(1.5, 13)
					end
					local before = within()
					for _, build in belts() do
						build:draw()
						table.insert(seen, `heard {build:shouldAmbientSound()}`)
					end
					assert.equal(within(), before, "none leaves for it")
					there += before
				end
				world:close()
			end
		end)
		ConveyorBuild.drawHeld, Idle.on = drawHeld, true
		assert.truthy(ok, err)
		assert.truthy(there > 5000, `{there} drawn while they were there`)
		for i, was in told[false] do
			assert.equal(told[true][i], was)
		end
	end,

	["what is asked of each in every frame a client's have themselves while they are there, and not after"] = function()
		local world = open()
		world:step(WARM - 100)
		local headless, asked = Vars.headless, 0
		local ok, err = pcall(function()
			-- each comes there anew within this time
			Vars.headless, BeltFlow.CLIENTS = false, true
			for _, build in belts() do
				local _ = build.len
			end
			world:step(100)
			Vars.headless = headless
			local here: any = nil
			for _, build in belts() do
				here = if BeltFlow.within(build) then build else here
			end
			assert.truthy(here, "one is there")
			local meta = getmetatable(here)
			local index = meta.__index
			meta.__index = function(self: any, key: any): any
				asked += 1
				return index(self, key)
			end
			local flags, hurt, fog = here.visibleFlagsHi, here:damaged(), here:inFogTo(here.team)
			local draw = here.draw
			meta.__index = index
			assert.truthy(flags == 0 and not hurt and not fog and draw ~= nil, "what they answer")
			assert.equal(asked, 0, "questions that its class was asked")
			-- it leaves
			local _ = here.len
			assert.truthy(not BeltFlow.within(here), "it left")
			for _, key in { "draw", "inFogTo", "damaged", "visibleFlagsHi" } do
				assert.equal(rawget(here, key), nil, key)
			end
		end)
		Vars.headless = headless
		world:close()
		assert.truthy(ok, err)
	end,

	["those that a client lets stand hold what they held, however long, and go on after that"] = function()
		local world = open()
		world:step(WARM)
		local idle = Groups.build.idle
		Idle.limit(idle, true)
		local all, out = belts(), {}
		for _, build in Groups.build do
			Idle.raise(idle, build)
		end
		world:step(60)
		assert.truthy(within() > #all * 0.5, `{within()} of {#all}`)
		local function holds(build: any): string
			local held = {}
			local drawHeld = Conveyor.ConveyorBuild.drawHeld
			Conveyor.ConveyorBuild.drawHeld = function(_: any, heat: number, len: number, _xs: vector, ys: vector)
				held = { bits(heat), len, table.unpack({ ys.x, ys.y, ys.z }, 1, len) }
			end
			build:draw()
			Conveyor.ConveyorBuild.drawHeld = drawHeld
			return table.concat(held :: any, " ")
		end
		local stood = 0
		for _, build in all do
			if build.tile.x > 15 then
				stood += if BeltFlow.within(build) then 1 else 0
				Idle.lower(idle, build)
				out[build] = holds(build)
			end
		end
		assert.truthy(stood > 30, `{stood} of those that stand are there`)
		-- longer than Idle remembers what a tick was
		world:step(Idle.KEPT + 100)
		for build, held in out do
			if build.tile.x > 17 then
				-- the first two may have been given something
				assert.equal(holds(build), held, `{build.tile.x},{build.tile.y}`)
			end
		end
		for build in out do
			Idle.raise(idle, build)
		end
		world:step(5)
		local moved, more = 0, 0
		for build, held in out do
			moved += if holds(build) ~= held then 1 else 0
			more += build.len
		end
		assert.truthy(moved > 30 and more > 60, `{moved} go on, with {more} items`)
		world:close()
	end,

	["one who plays in a server's game has them there too, if clients are to"] = function()
		local world = open()
		local client = Vars.net.client
		Vars.net.client = function(): boolean
			return true
		end
		local ok, err = pcall(function()
			for _, build in belts() do
				build:handleStack(Vars.content:item("sand"), 2, nil)
			end
			world:step(3)
			assert.equal(within(), 0, "a client's stay out of them")
			BeltFlow.CLIENTS = true
			for _, build in belts() do
				build:handleStack(Vars.content:item("sand"), 1, nil)
			end
			world:step(3)
			assert.truthy(within() > 20, `{within()}`)
		end)
		Vars.net.client = client
		world:close()
		assert.truthy(ok, err)
	end,

	["one that somebody changed without a word is put right in time"] = function()
		local world = open()
		world:step(WARM)
		local build = Vars.world:build(20, 2)
		assert.truthy(BeltFlow.within(build))
		-- nobody is told, so it goes on, but not for ever
		build.enabled, build.efficiency = false, 0
		world:step(Idle.NET + 1)
		assert.truthy(not BeltFlow.within(build))
		world:close()
	end,

	["whoever is offered its item sees it as it is before its heat changes"] = function()
		local told: { [boolean]: { string } } = {}
		local asked = 0
		for _, rests in { false, true } do
			local seen = {}
			told[rests] = seen
			Idle.on = rests
			local world = open()
			world:step(WARM)
			local void, tick = Vars.world:build(34, 5), 0
			-- It opens now and then, so that the last conveyor is clogged and gets free again.
			void.acceptItem = function(_: any, source: any): boolean
				if tick % 23 == 0 and (not rests or BeltFlow.within(source)) then
					asked += if rests then 1 else 0
					seen[tick] = bits(source.clogHeat)
				end
				return tick % 90 < 30
			end
			Idle.changed(void)
			for at = 1, 900 do
				tick = at
				Idle.changed(void)
				world:step()
			end
			world:close()
		end
		assert.truthy(asked > 10, `asked {asked} of those there`)
		for tick, heat in told[true] do
			assert.equal(heat, told[false][tick], `tick {tick}`)
		end
	end,

	["one that is given an item from behind and one from the side in the same tick has them out of order for a while"] = function()
		-- Two lines onto a slower belt, whose pace the first item has. So the last one catches up with the one before it late.
		local blocks: { any } = { { block = "core-shard", x = 37, y = 17, team = "sharded" } }
		for _, y in { 5, 10 } do
			for x = 3, 33 do
				local block = if x < 10 then "titanium-conveyor" else "conveyor"
				table.insert(blocks, { block = block, x = x, y = y, rotation = 0, team = "sharded" })
			end
			table.insert(blocks, { block = "conveyor", x = 9, y = y + 1, rotation = 3, team = "sharded" })
			table.insert(blocks, { block = "item-void", x = 34, y = y, team = "sharded" })
		end
		local told: { [boolean]: { string } } = {}
		local count = 0
		for _, rests in { false, true } do
			Idle.on = rests
			local world = open(blocks)
			local item, seen = Vars.content:item("lead"), {}
			for tick = 1, 600 do
				for i, y in { 5, 10 } do
					local belt, next = Vars.world:build(9, y), Vars.world:build(10, y)
					local behind, side = Vars.world:build(8, y), Vars.world:build(9, y + 1)
					local at = tick % (30 + i)
					if at == 0 and belt:acceptItem(behind, item) then
						belt:handleItem(behind, item)
					elseif at == 11 and next:acceptItem(belt, item) and belt:acceptItem(side, item) then
						next:handleItem(belt, item)
						belt:handleItem(behind, item)
						belt:handleItem(side, item)
						count += if rests then 1 else 0
					end
					-- without having it leave
					table.insert(seen, bits(if BeltFlow.within(belt) then BeltFlow.last(belt) else belt.minitem))
				end
				world:step()
				table.insert(seen, world:hash())
			end
			told[rests] = seen
			world:close()
		end
		assert.truthy(count > 10, `{count} times`)
		for i, line in told[false] do
			assert.equal(told[true][i], line, `after {i // 3} ticks`)
		end
	end,

	["the places of those that are gone are used again"] = function()
		local world = open()
		world:step(WARM)
		local flow = Groups.build.idle.flow
		local slots = #flow.states
		for round = 1, 12 do
			for x = 6, 30 do
				local tile = Vars.world:tile(x, 2)
				tile:remove()
				tile:setBlock(Vars.content:block("titanium-conveyor"), Team.sharded, 0)
			end
			world:step(40 + round)
		end
		assert.truthy(#flow.states <= slots + 25, `{slots} slots became {#flow.states}`)
		for slot, build in flow.builds do
			assert.truthy(not build or (build.flow == flow and build.flowSlot == slot))
		end
		world:close()
	end,

	-- One that falls asleep leaves the group, and its place among the lists is another's, while the one behind it still has an item for it.
	["one behind a conveyor that fell asleep gives to that, and not to who has its place now"] = function()
		local function feed(rests: boolean): { string }
			local blocks: { any } = { { block = "core-shard", x = 37, y = 17, team = "sharded" } }
			for x = 3, 12 do
				table.insert(blocks, { block = "conveyor", x = x, y = 2, rotation = 0, team = "sharded" })
			end
			table.insert(blocks, { block = "item-void", x = 13, y = 2, team = "sharded" })
			for x = 3, 30 do
				for y = 5, 13, 2 do
					table.insert(blocks, { block = "conveyor", x = x, y = y, rotation = 1, team = "sharded" })
				end
			end
			local rand, told = Rand.new(3), {}
			Idle.on = rests
			local world = open(blocks)
			local due, slept = 1, 0
			for tick = 1, 1500 do
				if tick == due then
					due += 95 + rand:randomInt(28)
					Vars.world:build(3, 2):handleStack(Vars.content:item("sand"), 1, nil)
				end
				-- these take whatever place is free, and leave it again
				local build = Vars.world:build(3 + rand:randomInt(27), 5 + 2 * rand:randomInt(4))
				if build.sleeping then
					build:handleStack(Vars.content:item("lead"), 1, nil)
				elseif rand:randomInt(3) == 0 then
					build:removeStack(Vars.content:item("lead"), 3)
				end
				slept += if Vars.world:build(6, 2).sleeping then 1 else 0
				world:step()
				if tick % 20 == 0 then
					table.insert(told, `tick {tick}: {world:hash()}`)
				end
			end
			assert.truthy(slept > 100, "it never slept")
			world:close()
			Idle.on = true
			return told
		end
		local all, some = feed(false), feed(true)
		for i, was in all do
			assert.equal(some[i], was)
		end
	end,

	-- The same with one that is derelict and empty. It doesn't count the one behind it to those beside it any more.
	["one behind a conveyor that is derelict now keeps its items, and gives none to who has its place now"] = function()
		local function feed(rests: boolean): string
			local blocks: { any } = {
				{ block = "core-shard", x = 37, y = 17, team = "sharded" },
				{ block = "item-source", x = 2, y = 2, team = "sharded" },
				{ block = "item-void", x = 13, y = 2, team = "sharded" },
			}
			for x = 3, 12 do
				table.insert(blocks, { block = "conveyor", x = x, y = 2, rotation = 0, team = "sharded" })
				table.insert(blocks, { block = "conveyor", x = x, y = 9, rotation = 0, team = "sharded" })
			end
			crowd(blocks)
			Idle.on = rests
			local world = open(blocks)
			world:step(200)
			local ahead = Vars.world:build(8, 2)
			assert.equal(BeltFlow.within(ahead), rests)
			ahead:changeTeam(Team.derelict)
			ahead:removeStack(ahead.items:first(), 3)
			local given = false
			for _ = 1, 150 do
				if ahead.sleeping and not given then
					-- far from there, and it takes the place that is free now
					given = true
					Vars.world:build(3, 9):handleStack(Vars.content:item("sand"), 1, nil)
				end
				world:step()
			end
			assert.truthy(given, "it never slept")
			local held = {}
			for x = 3, 12 do
				table.insert(held, `{Vars.world:build(x, 2).items:total()} {Vars.world:build(x, 9).items:total()}`)
			end
			world:close()
			Idle.on = true
			return table.concat(held, ", ")
		end
		local all = feed(false)
		assert.equal(feed(true), all)
	end,

	-- An overdriven one doesn't count the ticks until it sleeps, and begins again after that.
	["one that is empty and is overdriven for a moment falls asleep as late as with every update"] = function()
		local function feed(rests: boolean): { string }
			Idle.on = rests
			local blocks: { any } = {
				{ block = "core-shard", x = 37, y = 17, team = "sharded" },
				{ block = "conveyor", x = 5, y = 5, rotation = 0, team = "sharded" },
				{ block = "conveyor", x = 6, y = 5, rotation = 0, team = "sharded" },
				{ block = "item-void", x = 7, y = 5, team = "sharded" },
			}
			crowd(blocks)
			local world, told = open(blocks), {}
			local build = Vars.world:build(5, 5)
			build:handleStack(Vars.content:item("sand"), 1, nil)
			local left: number? = nil
			for tick = 1, 300 do
				world:step()
				if left == nil and Vars.world:build(6, 5).items:total() > 0 then
					left = tick
				end
				if left ~= nil and tick == left + 20 then
					build:applyBoost(2, 8)
				end
				if build.sleeping then
					table.insert(told, `asleep after {tick} ticks`)
					break
				end
			end
			world:close()
			Idle.on = true
			return told
		end
		local all, some = feed(false), feed(true)
		assert.equal(#all, 1)
		assert.equal(some[1], all[1])
	end,

	["a world that is closed holds none"] = function()
		local probe: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		local world = open()
		world:step(WARM)
		for _, build in belts() do
			probe[build] = true
		end
		assert.truthy(next(probe) ~= nil)
		world:close()
		local other = open({ { block = "core-shard", x = 37, y = 17, team = "sharded" } })
		other:step(200)
		heap.collect()
		local count = 0
		for _ in probe do
			count += 1
		end
		assert.equal(count, 0)
		other:close()
	end,
}
for name, test in table.clone(tests) do
	tests[name] = function()
		local ok, err = pcall(test)
		if opened ~= nil and not opened:isClosed() then
			opened:close()
		end
		opened = nil
		assert.truthy(ok, err)
	end
end
return keep({ BeltFlow, Idle, Vars, Conveyor.ConveyorBuild, Time }, tests)
