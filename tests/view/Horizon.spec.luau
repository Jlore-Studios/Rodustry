--!strict
-- Rodustry: original file (GPL-3.0).
-- Which buildings of a client are live (src/view/Horizon), and that nothing in the view can tell: belts that leave it or come into it, what
-- reaches into it, one that comes near after a long time, and a view that flies by.
local Api = require("../../src/api")
local ByteArrayOutputStream: any = require("../../src/core/java/ByteArrayOutputStream")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local DataInputStream: any = require("../../src/core/java/DataInputStream")
local DataOutputStream: any = require("../../src/core/java/DataOutputStream")
local Groups: any = require("../../src/core/gen/Groups")
local Horizon = require("../../src/view/Horizon")
local Idle: any = require("../../src/core/entities/Idle")
local IdleSync = require("../../src/core/entities/IdleSync")
local LogicBlock: any = require("../../src/core/world/blocks/logic/LogicBlock")
local Rand: any = require("../../src/core/arc/math/Rand")
local Reads: any = require("../../src/core/arc/util/io/Reads")
local ReusableByteInStream: any = require("../../src/core/arc/util/io/ReusableByteInStream")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local Writes: any = require("../../src/core/arc/util/io/Writes")
local Zones: any = require("../../src/core/entities/Zones")
local assert = require("../assert")
local keep = require("../keep")

type Block = { any }
type At = (x: number, y: number) -> any
type Counts = { [any]: number }
type Play = {
	blocks: { Block },
	frames: number,
	-- Where the view is, in tiles, and how large: 20 by 20.
	x: number?,
	y: number?,
	width: number?,
	-- A client in a server's game, without it.
	own: boolean?,
	all: boolean?,
	prepare: ((at: At) -> ())?,
	each: ((frame: number, at: At, updates: Counts) -> ())?,
}

-- A world of 220 by 60 tiles with a core at 200, 50. Returns how many updates each building had.
local function play(game: Play): Counts
	local updates: Counts = {}
	keep({ Core, Vars, Idle, Horizon }, {
		play = function()
			local placed: { any } = { { block = "core-shard", x = 200, y = 50, team = "sharded" } }
			for _, one in game.blocks do
				table.insert(placed, { block = one[1], x = one[2], y = one[3], team = "sharded", rotation = one[4] })
			end
			local world = Api.createWorld({
				map = { width = 220, height = 60, blocks = placed } :: any,
				mode = "survival",
				seed = 3,
			})
			local net = Vars.net
			local clientOf, was, internal = rawget(net, "client"), Time.delta, Time.getInternalTime()
			local function at(x: number, y: number): any
				return assert.truthy(Vars.world:build(x, y), `nothing stands at {x}, {y}`) or Vars.world:build(x, y)
			end
			local ok, why = pcall(function()
				if game.prepare ~= nil then
					game.prepare(at)
				end
				for _, build in Groups.build do
					local update = build.update
					updates[build] = 0
					build.update = function(self: any)
						updates[self] += 1
						update(self)
					end
				end
				if not game.own then
					function net.client(): boolean
						return true
					end
				end
				Horizon.on = not game.all
				Core.camera = Camera.new()
				Core.camera:resize((game.width or 20) * 8, 160)
				Core.camera.position:set((game.x or 80) * 8, (game.y or 20) * 8)
				Time.delta = 1
				for frame = 1, game.frames do
					if game.each ~= nil then
						game.each(frame, at, updates)
					end
					Time.update()
					Vars.state.updateId += 1
					Groups.powerGraph:update()
					Turrets.update(frame % 2 == 0)
				end
			end)
			net.client, Time.delta = clientOf, was
			Time.setInternalTime(internal)
			world:close()
			if not ok then
				error(why, 0)
			end
		end,
	}).play()
	return updates
end

local function named(updates: Counts, name: string): { number }
	local out = {}
	for build, count in updates do
		if build.block.name == name then
			table.insert(out, count)
		end
	end
	table.sort(out)
	return out
end

local function same(actual: { number }, expected: { number }, label: string?)
	assert.equal(table.concat(actual, ", "), table.concat(expected, ", "), label)
end

-- A belt from a source at 5, 20 to a void at 160, 20, which the view sees 70 to 90 of: conveyors, a bridge, a junction and a router outside of it on
-- both sides. And one beside it that leads nowhere near.
local function belt(): { Block }
	local blocks: { Block } = { { "item-source", 5, 20 }, { "item-void", 160, 20 } }
	local others: { [number]: string } = {
		[20] = "junction",
		[30] = "bridge-conveyor",
		[33] = "bridge-conveyor",
		[40] = "sorter",
		[120] = "junction",
		[130] = "bridge-conveyor",
		[133] = "bridge-conveyor",
		[140] = "router",
	}
	for x = 6, 159 do
		if others[x] ~= nil then
			table.insert(blocks, { others[x], x, 20 })
		elseif not (x > 30 and x < 33) and not (x > 130 and x < 133) then
			table.insert(blocks, { "titanium-conveyor", x, 20, 0 })
		end
	end
	for x = 20, 40 do
		table.insert(blocks, { "conveyor", x, 22, 0 })
	end
	return blocks
end

local function open(at: At)
	at(5, 20):configured(nil, Vars.content:item("copper"))
	at(40, 20):configured(nil, Vars.content:item("copper"))
	at(30, 20):configured(nil, at(33, 20):pos())
	at(130, 20):configured(nil, at(133, 20):pos())
	at(160, 20).acceptItem = function(): boolean
		return true
	end
end

return keep({ Core, Vars, Time }, {
	["what is far stands still, and what is near has every update"] = function()
		local blocks: { Block } = {
			{ "mender", 80, 20 },
			{ "conveyor", 82, 20, 0 },
			{ "mender", 150, 20 },
			{ "conveyor", 152, 20, 0 },
			{ "liquid-router", 155, 20 },
		}
		Idle.on = false
		for _, own in { false, true } do
			local updates = {}
			keep({ Idle }, {
				play = function()
					Idle.on = false
					updates = play({ blocks = blocks, frames = 100, own = own })
				end,
			}).play()
			local far = if own then 100 else 0
			same(named(updates, "mender"), { far, 100 })
			same(named(updates, "conveyor"), { far // 100 * 60, 60 }, "an empty one sleeps after a second")
			same(named(updates, "liquid-router"), { far })
			same(named(updates, "core-shard"), { 100 }, "a core is live wherever it stands")
		end
		Idle.on = true
	end,

	["a belt through the view carries what it does with all live, and one that leads elsewhere stands still"] = function()
		local came: { [boolean]: { number } } = {}
		for _, all in { false, true } do
			local got, middle, held = 0, 0, 0
			local updates = play({
				blocks = belt(),
				frames = 2400,
				all = all,
				prepare = function(at)
					open(at)
					at(160, 20).handleItem = function()
						got += 1
					end
					local half = at(80, 20)
					local handle = half.handleItem
					function half.handleItem(self: any, source: any, item: any)
						middle += 1
						handle(self, source, item)
					end
				end,
				each = function(frame, at)
					if frame == 2400 then
						for x = 70, 90 do
							Idle.settled(at(x, 20))
							held += at(x, 20).items.totalField
						end
					end
				end,
			})
			came[all] = { got, middle, held }
			local side = 0
			for _, count in named(updates, "conveyor") do
				side += count
			end
			assert.truthy(all or side == 0, `{side} updates of the belt beside it`)
		end
		assert.truthy(came[true][1] > 60, `{came[true][1]} came with all live`)
		same(came[false], came[true], "in the void, by the middle, and on what is in view")
	end,

	["what comes over a belt that slept comes into the view"] = function()
		local came = 0
		play({
			blocks = belt(),
			frames = 1500,
			prepare = function(at)
				open(at)
				at(5, 20):configured(nil, nil)
				local half = at(80, 20)
				local handle = half.handleItem
				function half.handleItem(self: any, source: any, item: any)
					came += 1
					handle(self, source, item)
				end
			end,
			each = function(frame, at)
				if frame == 400 then
					assert.truthy(at(10, 20).sleeping and at(80, 20).sleeping, "all of it sleeps")
					at(5, 20):configured(nil, Vars.content:item("copper"))
				end
			end,
		})
		assert.truthy(came > 20, `{came} came`)
	end,

	["a belt that is woken in the frame in which the view comes back to it is asked for"] = function()
		local places: { [number]: number } = {}
		local ask = Horizon.ask
		local frame = 0
		Horizon.ask = function(asked: { number })
			for _, place in asked do
				places[place] = frame
			end
		end
		local ok, why = pcall(play, {
			blocks = { { "conveyor", 20, 20 }, { "conveyor", 21, 20 } },
			frames = 420,
			x = 20,
			each = function(now: number, at: At)
				frame = now
				local slept = at(20, 20)
				if now == 200 then
					Core.camera.position:set(120 * 8, 20 * 8)
				elseif now == 300 then
					assert.truthy(slept.sleeping, "it doesn't sleep")
					-- As after a pause, in which both came.
					slept:handleItem(slept, Vars.content:item("copper"))
					Core.camera.position:set(20 * 8, 20 * 8)
				end
			end,
		})
		Horizon.ask = ask
		if not ok then
			error(why, 0)
		end
		assert.truthy((places[20 * 32768 + 20] or 0) >= 300, "it isn't asked for")
	end,

	["what reaches into the view is live, and what doesn't isn't"] = function()
		-- the view's right edge is at tile 90
		local boosted = 0
		local updates = play({
			blocks = {
				{ "conveyor", 88, 20, 0 },
				{ "overdrive-dome", 110, 20 },
				{ "power-source", 110, 24 },
				{ "overdrive-dome", 160, 20 },
				{ "duo", 120, 20 },
				{ "duo", 190, 20 },
				{ "mass-driver", 125, 10 },
				{ "mass-driver", 190, 10 },
			},
			frames = 400,
			prepare = function(at)
				at(110, 24):configured(nil, at(110, 20):pos())
				for _, name in { "phase-fabric", "silicon" } do
					at(110, 20).items:add(Vars.content:item(name), 10)
				end
			end,
			each = function(frame, at)
				if frame > 200 and at(88, 20).timeScale > 1 then
					boosted += 1
				end
			end,
		})
		assert.equal(boosted, 200, "the boost never ends")
		for _, name in { "overdrive-dome", "duo", "mass-driver" } do
			local two = named(updates, name)
			assert.truthy(two[1] == 0 and two[2] > 0, `{name}: {two[1]} and {two[2]}`)
		end
	end,

	["beam nodes out of view join as they do with all live, so that what is in view has its power"] = function()
		-- A full battery at 20, 20, and nodes from there to 79, 20: the view begins at 70.
		local blocks: { Block } = { { "battery", 20, 20 } }
		for x = 25, 79, 9 do
			table.insert(blocks, { "beam-node", x, 20 })
		end
		local function heard(all: boolean): { string }
			local out: { string } = {}
			play({
				blocks = blocks,
				frames = 400,
				all = all,
				prepare = function(at)
					at(20, 20).power.status = 1
				end,
				each = function(frame, at)
					local world = Vars.world
					if frame == 100 then
						world:tile(43, 20):setBlock(Vars.content:block("air"))
					elseif frame == 200 then
						world:tile(43, 20):setBlock(Vars.content:block("beam-node"), at(20, 20).team, 0)
					elseif frame == 300 then
						-- A wall that no beam goes through.
						world:tile(38, 20):setBlock(Vars.content:block("plastanium-wall"), at(20, 20).team, 0)
					end
					if frame % 100 == 99 then
						local graph = at(79, 20).power.graph
						table.insert(out, `{frame}: {graph.all.size} on it, {graph:getBatteryStored()} stored`)
					end
				end,
			})
			return out
		end
		local all = heard(true)
		assert.equal(all[1], "99: 8 on it, 4000 stored")
		assert.equal(all[2], "199: 4 on it, 0 stored")
		assert.equal(all[3], all[1]:gsub("99", "299", 1))
		assert.equal(all[4], "399: 5 on it, 0 stored")
		assert.equal(heard(false), all)
	end,

	["a diode out of view goes on filling the network before it"] = function()
		local function stored(all: boolean): number
			local out = 0
			play({
				-- From the battery behind it to the one before it, whose network may well go on to the view.
				blocks = { { "battery", 20, 20 }, { "diode", 21, 20, 0 }, { "battery", 22, 20 } },
				frames = 200,
				all = all,
				prepare = function(at)
					at(20, 20).power.status = 1
				end,
				each = function(_, at)
					out = at(22, 20).power.graph:getBatteryStored()
				end,
			})
			return out
		end
		local all = stored(true)
		assert.truthy(all > 100, `{all} with all live`)
		assert.near(stored(false), all, 1)
	end,

	["a processor is live with what it is linked to, over a memory cell too"] = function()
		local updates = play({
			blocks = {
				{ "logic-display", 102, 20 },
				{ "micro-processor", 108, 20 },
				{ "memory-cell", 113, 20 },
				{ "micro-processor", 118, 20 },
				{ "micro-processor", 150, 20 },
				{ "memory-cell", 152, 20 },
			},
			frames = 100,
			prepare = function(at)
				for _, one in
					{
						{ at(108, 20), at(102, 20), at(113, 20) },
						{ at(118, 20), at(113, 20) },
						{ at(150, 20), at(152, 20) },
					}
				do
					for i = 2, #one do
						one[1].links:add(LogicBlock.LogicLink.new(one[i]:tileX(), one[i]:tileY(), `one{i}`, true))
					end
					one[1]:storeLinks()
				end
			end,
		})
		local three = named(updates, "micro-processor")
		assert.truthy(three[1] == 0 and three[2] > 50 and three[3] > 50, table.concat(three, ", "))
	end,

	["one that comes near is live in that frame, goes on from where it stood, and is owed nothing"] = function()
		local charge, progress, most, first = 0, 0, 0, 0
		play({
			blocks = { { "mender", 150, 20 }, { "silicon-smelter", 154, 20 }, { "conveyor", 157, 20, 0 } },
			frames = 1300,
			prepare = function(at)
				local mender = at(150, 20)
				mender.charge = 17
				at(154, 20).progress = 0.25
				local update = mender.updateTile
				function mender.updateTile(self: any)
					first = if first == 0 then self.charge else first
					most = math.max(most, Time.delta)
					update(self)
				end
			end,
			each = function(frame, at, updates)
				local mender, smelter = at(150, 20), at(154, 20)
				if frame == 1200 then
					Idle.settled(mender)
					charge, progress = mender.charge, smelter.progress
					assert.equal(updates[mender], 0)
					Core.camera.position:set(150 * 8, 160)
				elseif frame == 1201 then
					assert.equal(updates[mender], 1)
					assert.equal(updates[at(157, 20)], 1)
				end
			end,
		})
		assert.equal(charge, 17)
		assert.equal(progress, 0.25)
		assert.equal(first, 17)
		assert.equal(most, 1, "no longer tick than the others have")
	end,

	["a mender or an overdrive projector that comes near glows at once as it is supplied, and rests"] = function()
		local seen: { [string]: { any } } = {}
		local rested, hurt = {}, 0
		play({
			-- the first two have power, the others none
			blocks = {
				{ "mend-projector", 150, 20 },
				{ "overdrive-projector", 154, 20 },
				{ "power-source", 152, 23 },
				{ "power-node", 152, 25 },
				{ "mend-projector", 150, 12 },
				{ "overdrive-projector", 154, 12 },
				{ "mend-projector", 146, 20 },
				{ "copper-wall", 150, 17 },
			},
			frames = 1400,
			prepare = function(at)
				local node = at(152, 25)
				for _, x in { 146, 150, 154 } do
					node:configureAny(at(x, 20).tile:pos())
				end
				node:configureAny(at(152, 23).tile:pos())
			end,
			each = function(frame, at, updates)
				local all = { at(150, 20), at(154, 20), at(150, 12), at(154, 12) }
				if frame == 1200 then
					for i, build in all do
						assert.equal(updates[build], 0)
						-- as they were when they were last seen
						local was = if i <= 2 then 0 else 1
						build.heat, build.smoothEfficiency, build.phaseHeat, build.efficiency = was, was, 1 - was, was
						build.charge = 7
					end
					at(146, 20):applyHealSuppression(600)
					hurt = 10
					at(150, 17).health = hurt
					Vars.indexer:notifyHealthChanged(at(150, 17))
					Core.camera.position:set(150 * 8, 160)
				elseif frame == 1201 then
					local held = at(146, 20)
					assert.equal({ held.heat, held.smoothEfficiency }, { 0, 1 }, "one that can't mend is dark")
					assert.equal(at(150, 17).health, hurt, "none mends before its time")
					-- by a tick, of 1.5 for the mender that the projector beside it boosts
					for i, build in all do
						Idle.settled(build)
						seen[tostring(i)] = { build.heat, build.smoothEfficiency, build.phaseHeat }
						assert.truthy(
							build.charge >= 7 and build.charge <= 8.5,
							`{i}: the charge goes on from where it stood, {build.charge}`
						)
					end
				elseif frame == 1400 then
					for i, build in all do
						rested[i] = updates[build]
					end
				end
			end,
		})
		assert.equal(seen, { ["1"] = { 1, 1, 0 }, ["2"] = { 1, 1, 0 }, ["3"] = { 0, 0, 0 }, ["4"] = { 0, 0, 0 } })
		for i, count in rested do
			-- easing takes some 85
			assert.truthy(count < 40, `{i}: {count} updates in 200 frames`)
		end
	end,

	["what comes near is boosted in that frame, if the projector that reaches it is supplied"] = function()
		local scales, later = {}, {}
		play({
			blocks = {
				{ "overdrive-projector", 154, 20 },
				{ "power-source", 152, 23 },
				{ "conveyor", 150, 20, 0 },
				-- without power
				{ "overdrive-projector", 154, 5 },
				{ "conveyor", 150, 5, 0 },
			},
			frames = 1290,
			prepare = function(at)
				at(152, 23):configureAny(nil)
				at(154, 20).power.graph:addGraph(at(152, 23).power.graph)
			end,
			each = function(frame, at)
				if frame == 1200 then
					at(154, 20).charge = 3
					at(150, 20).timeScale, at(150, 20).timeScaleDuration = 1, 0
					Core.camera.position:set(150 * 8, 100)
				elseif frame == 1201 then
					scales = { at(150, 20).timeScale, at(150, 5).timeScale }
					Idle.settled(at(154, 20))
					assert.truthy(at(154, 20).charge < 6, "its next boost comes when it would have")
				elseif frame > 1201 then
					table.insert(later, at(150, 20).timeScale)
				end
			end,
		})
		assert.equal(scales, { 1.5, 1 })
		for frame, scale in later do
			assert.equal(scale, 1.5, `{frame} frames on`)
		end
	end,

	["one that stands still hums on as it did, and what is set from afar holds once it is near"] = function()
		local lead: any, volume, hummed, still = nil, 0, false, 0
		play({
			blocks = {
				{ "container", 150, 20 },
				{ "unloader", 152, 20 },
				{ "conveyor", 153, 20, 0 },
				{ "item-void", 154, 20 },
				{ "silicon-smelter", 158, 20 },
			},
			frames = 1260,
			prepare = function(at)
				local from = at(150, 20)
				lead = Vars.content:item("lead")
				from.items:add(Vars.content:item("copper"), 100)
				from.items:add(lead, 100)
				at(152, 20):configured(nil, Vars.content:item("copper"))
			end,
			each = function(frame, at, updates)
				local from, unloader, smelter = at(150, 20), at(152, 20), at(158, 20)
				if frame == 600 then
					still = from.items:get(lead)
					unloader:configured(nil, lead)
					-- as the world's data had it
					smelter.efficiency = 0.5
					volume, hummed = smelter:getAmbientVolume(), smelter:shouldAmbientSound()
				elseif frame == 1200 then
					assert.equal(updates[unloader], 0)
					assert.equal(from.items:get(lead), still)
					assert.equal({ smelter:getAmbientVolume(), smelter:shouldAmbientSound() }, { volume, hummed })
					Core.camera.position:set(150 * 8, 160)
				elseif frame == 1260 then
					assert.truthy(from.items:get(lead) < still - 3, "it hands on what it was set to")
				end
			end,
		})
		assert.truthy(volume > 0 and hummed)
	end,

	["one that reached into the view already goes on easing as it comes near"] = function()
		local was, heat = 0, 0
		play({
			-- beyond what is near, and without power
			blocks = { { "mend-projector", 105, 20 } },
			frames = 131,
			each = function(frame, at)
				local mender = at(105, 20)
				if frame == 120 then
					assert.equal(Idle.stands(mender), false)
				elseif frame == 130 then
					mender.heat, was = 0.8, 0.8
					Idle.wake(mender)
					Core.camera.position:set(100 * 8, 160)
				elseif frame == 131 then
					heat = mender.heat
				end
			end,
		})
		assert.truthy(heat < was and heat > 0.6, `{heat}`)
	end,

	["one that rested when it was left behind rests on as it was, and wakes when the view is back"] = function()
		play({
			blocks = { { "mender", 80, 20 }, { "power-source", 80, 23 } },
			frames = 5100,
			prepare = function(at)
				at(80, 23):configured(nil, at(80, 20):pos())
			end,
			each = function(frame, at, updates)
				local mender = at(80, 20)
				if frame == 100 then
					assert.truthy(Idle.rests(mender) and mender.charge > 20, "it charges as it rests")
					Core.camera.position:set(180 * 8, 160)
				elseif frame == 103 then
					Idle.settled(mender);
					(updates :: any).charge = mender.charge
				elseif frame == 5000 then
					-- longer than the deltas are kept
					Idle.settled(mender)
					assert.equal(mender.charge, (updates :: any).charge);
					(updates :: any).before = updates[mender]
					Core.camera.position:set(80 * 8, 160)
				elseif frame == 5001 then
					assert.equal(updates[mender], (updates :: any).before + 1)
				end
			end,
		})
	end,

	["one that took turns when it was left behind isn't owed the time since"] = function()
		local most, updated = 0, 0
		play({
			-- in the last square that is near, and just outside of what has every update
			blocks = { { "silicon-smelter", 103, 20 } },
			frames = 900,
			prepare = function(at)
				local smelter = at(103, 20)
				function smelter.idleFor(): number
					return 0
				end
				local update = smelter.update
				function smelter.update(self: any)
					most, updated = math.max(most, Time.delta), updated + 1
					update(self)
				end
			end,
			each = function(frame)
				if frame == 47 then
					assert.truthy(updated > 0 and updated < 20, `it takes turns: {updated}`)
					Core.camera.position:set(180 * 8, 160)
				elseif frame == 800 then
					Core.camera.position:set(80 * 8, 160)
				end
			end,
		})
		assert.truthy(updated > 3 and most > 10 and most <= 31, `{updated} updates, one of {most} ticks`)
	end,

	["a belt that is joined to one in view is live soon after"] = function()
		local blocks: { Block } = {}
		for x = 85, 140 do
			if x ~= 110 then
				table.insert(blocks, { "conveyor", x, 20, 0 })
			end
		end
		play({
			blocks = blocks,
			frames = 112,
			each = function(frame, at, updates)
				local far = at(135, 20)
				if frame == 100 then
					assert.equal(updates[far], 0)
					Vars.world:tile(110, 20):setBlock(Vars.content:block("conveyor"), Vars.state.rules.defaultTeam, 0)
					updates[at(110, 20)] = 0
				elseif frame == 112 then
					assert.truthy(updates[far] > 0, "the belt behind it goes on")
				end
			end,
		})
	end,

	["what a server sends of one that stands still is written, and wakes who waits for it"] = function()
		local done = false
		play({
			blocks = { { "silicon-smelter", 150, 20 }, { "mender", 80, 20 }, { "power-source", 80, 23 } },
			frames = 110,
			prepare = function(at)
				at(80, 23):configured(nil, at(80, 20):pos())
			end,
			each = function(frame, at)
				if frame == 100 then
					local smelter, mender, coal = at(150, 20), at(80, 20), Vars.content:item("coal")
					assert.truthy(Idle.stands(smelter), "it stands still")
					smelter.items:add(coal, 7)
					local stream = ByteArrayOutputStream.new()
					smelter:writeSync(Writes.new(DataOutputStream.new(stream)))
					smelter.items:clear()
					Idle.watch(smelter.items, mender)
					assert.truthy(Idle.rests(mender), "the mender rests")
					local bytes, input = stream:toByteArray(), ReusableByteInStream.new()
					input:setBytes(bytes)
					IdleSync.read(smelter, Reads.new(DataInputStream.new(input)), smelter:version(), input, bytes)
					assert.equal(smelter.items:get(coal), 7)
					assert.equal(input:position(), buffer.len(bytes))
					assert.truthy(not Idle.rests(mender), "it is awake")
					done = true
				end
			end,
		})
		assert.truthy(done)
	end,

	["as the view flies by, each that is in it has its update in that frame"] = function()
		local shown = 0
		for _, step in { 7, 30, 61 } do
			local blocks: { Block } = {}
			for x = 40, 180, 4 do
				table.insert(blocks, { "conveyor", x, 20, 0 })
				table.insert(blocks, { "liquid-router", x, 24 })
			end
			keep({ Idle }, {
				play = function()
					Idle.on = false
					local before: Counts = {}
					play({
						blocks = blocks,
						frames = 1600 // step,
						x = 0,
						each = function(_, _, updates)
							local x = Core.camera.position.x
							for build, count in updates do
								-- since the last frame, when the view was where it is still
								if math.abs(build.x - x) <= 80 and build.block.size == 1 then
									shown += 1
									assert.equal(count, (before[build] or 0) + 1, `{build.block.name}, {step} a frame`)
								end
							end
							Core.camera.position.x += step
							for build, count in updates do
								before[build] = count
							end
						end,
					})
				end,
			}).play()
		end
		assert.truthy(shown > 500, `{shown} seen`)
	end,

	["who is live stays right as buildings come and go"] = function()
		local rand = Rand.new(5)
		local checked, came = 0, 0
		local blocks: { Block } = {}
		for x = 60, 140 do
			table.insert(blocks, { "conveyor", x, 20, 0 })
			table.insert(blocks, { "mender", x, 24 })
		end
		play({
			blocks = blocks,
			frames = 700,
			each = function(frame, _, updates)
				local idle = Groups.build.idle
				if idle.live == nil then
					return
				end
				-- the list says what the marks do, in order
				local count = 0
				for _ in idle.live do
					count += 1
				end
				assert.equal(#idle.only, count)
				for i, place in idle.only do
					assert.truthy(idle.live[place], `place {place}`)
					assert.truthy(i == 1 or idle.only[i - 1] < place, "in order")
					assert.truthy(place <= Groups.build:size())
				end
				checked += 1
				if frame > 600 then
					-- a while after the last: near ones all, and no mender that is far
					if frame == 700 then
						local filed, last = 0, 0
						for _, square in idle.known.squares do
							for _, build in square.builds do
								filed += 1
								last += if build.tile.build == build then 1 else 0
							end
						end
						assert.equal(filed, last, "none is kept that has left")
						assert.truthy(filed >= Groups.build:size(), `{filed} of {Groups.build:size()}`)
						for _, build in Groups.build do
							local live, x = not Idle.stands(build), build.x / 8
							if x >= 70 and x <= 90 then
								assert.truthy(live, `{build.block.name} at {x}`)
							elseif build.block.name == "mender" and x > 125 then
								assert.truthy(not live, `mender at {x}`)
							end
						end
					end
					return
				end
				local x, y = 60 + rand:randomInt(80), if rand:chance(0.5) then 20 else 24
				local tile = Vars.world:tile(x, y)
				if tile.build ~= nil then
					tile:remove()
				else
					local block = Vars.content:block(if y == 20 then "conveyor" else "mender")
					tile:setBlock(block, Vars.state.rules.defaultTeam, 0)
					came += 1
					updates[tile.build] = 0
				end
			end,
		})
		assert.truthy(checked > 600 and came > 100, `{checked} frames, {came} came`)
	end,

	["who is about is looked up every few ticks on a client, in every tick while somebody waits for bullets, and in a world of one's own"] = function()
		-- How many of the last 32 of 40 ticks did.
		local function looked(own: boolean, bullets: boolean, every: number?): number
			local look, wants, count = Zones.look, Zones.wantsBullets, 0
			keep({ Zones, Idle }, {
				run = function()
					Idle.LOOK = every or Idle.LOOK
					function Zones.look(groups: any)
						count += 1
						look(groups)
					end
					function Zones.wantsBullets(): boolean
						return bullets or wants()
					end
					play({
						blocks = { { "duo", 80, 20 } },
						own = own,
						frames = 40,
						each = function(frame)
							count = if frame == 9 then 0 else count
						end,
					})
				end,
			}).run()
			return count
		end
		assert.equal(looked(false, false), 32 / Idle.LOOK)
		assert.equal(looked(false, false, 0), 32, "without it")
		assert.equal(looked(false, true), 32, "for bullets")
		assert.equal(looked(true, false), 32, "a world of one's own")
	end,

	["back in a world of one's own all are live again, and awake"] = function()
		local none = 0
		play({
			blocks = { { "mender", 150, 20 } },
			frames = 60,
			each = function(frame, at, updates)
				if frame == 30 then
					assert.equal(updates[at(150, 20)], 0)
					assert.truthy(Idle.stands(at(150, 20)))
					Vars.net.client = function(): boolean
						return false
					end
				elseif frame == 31 then
					assert.equal(updates[at(150, 20)], 1)
					assert.equal(Groups.build.idle.live, nil)
					none += 1
				end
			end,
		})
		assert.equal(none, 1)
	end,

	["what stands where the host will look next is live as well, and the server is asked for its belts"] = function()
		local asked: { [number]: boolean } = {}
		local ask = Horizon.ask
		Horizon.ask = function(places: { number })
			for _, place in places do
				asked[place] = true
			end
		end
		local during, after = 0, 0
		local ok, why = pcall(play, {
			blocks = { { "conveyor", 20, 20 }, { "mender", 24, 20 }, { "mender", 150, 20 } },
			frames = 400,
			each = function(frame: number, at: At, updates: Counts)
				if frame == 100 then
					assert.equal(updates[at(24, 20)], 0)
					Horizon.beside = { 10 * 8, 30 * 8, 10 * 8, 30 * 8 }
				elseif frame == 200 then
					during = updates[at(24, 20)]
					Horizon.beside = nil
				elseif frame == 300 then
					after = updates[at(24, 20)]
				elseif frame == 400 then
					assert.equal(updates[at(24, 20)], after, "it stands still again")
					assert.equal(updates[at(150, 20)], 0)
				end
			end,
		})
		Horizon.ask, Horizon.beside = ask, nil
		if not ok then
			error(why, 0)
		end
		assert.truthy(during > 0, `{during} updates`)
		assert.equal(asked[20 * 32768 + 20], true)
	end,
})
