--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's buildings that are far outside its view (src/view/FarBuildings): they have fewer updates and miss no time, and
-- what they make and pass on is what it was. In view, in a world of one's own and on a server nothing changes.
local Api = require("../../src/api")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local FarBuildings = require("../../src/view/FarBuildings")
local Groups: any = require("../../src/core/gen/Groups")
local Horizon = require("../../src/view/Horizon")
local Idle: any = require("../../src/core/entities/Idle")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

type Seen = { updates: number, ticks: number, longest: number, build: any }
type Game = {
	seen: { [string]: Seen },
	-- Items of each kind that came into the core.
	core: { [string]: number },
	mended: number,
	power: number,
	-- What the tanks of the pump and of the extractor got between the ticks 300 and 1200.
	water: number,
	drawn: number,
	-- What came out of the unloader and of the phase conveyor in that time.
	voided: { number },
}

local FAR, NEAR = -4000, 160

-- A base over so many ticks, in frames of so many, seen from a place. before is called before each frame.
local function play(
	ticks: number,
	delta: number,
	x: number,
	client: boolean,
	before: ((tick: number, seen: any) -> ())?
): Game
	local blocks: { any } = { { block = "core-shard", x = 20, y = 20, team = "sharded" } }
	local function place(block: string, x_: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x_, y = y, team = "sharded", rotation = rotation })
	end
	-- titanium conveyors as full as they get, through a router, into the core
	place("item-source", 5, 20)
	for i = 6, 11 do
		place("titanium-conveyor", i, 20, 0)
	end
	place("router", 12, 20)
	for i = 13, 18 do
		place("titanium-conveyor", i, 20, 0)
	end
	-- a drill and a crafter at the core, a generator, a mender, and water that flows
	place("mechanical-drill", 22, 20)
	place("silicon-smelter", 20, 22)
	place("item-source", 22, 23)
	place("item-source", 19, 23)
	place("power-source", 20, 26)
	place("combustion-generator", 26, 27)
	place("mender", 14, 17)
	place("power-source", 14, 14)
	place("rotary-pump", 30, 30)
	place("power-source", 30, 34)
	place("liquid-router", 32, 30)
	place("bridge-conduit", 33, 30)
	place("bridge-conduit", 36, 30)
	place("liquid-tank", 38, 30)
	-- an unloader that empties a container, and a phase conveyor that is as full as it gets
	place("container", 40, 10)
	place("unloader", 42, 10)
	place("item-void", 43, 10)
	place("item-source", 28, 10)
	place("phase-conveyor", 29, 10)
	place("phase-conveyor", 34, 10)
	place("item-void", 35, 10)
	place("power-source", 31, 13)
	place("bridge-conveyor", 5, 40)
	-- and out of the ground
	place("water-extractor", 38, 40)
	place("liquid-tank", 41, 40)
	place("power-source", 38, 43)
	local world = Api.createWorld({
		map = {
			width = 50,
			height = 50,
			blocks = blocks,
			ground = {
				{ x = 22, y = 20, x2 = 23, y2 = 21, floor = "stone", overlay = "ore-lead" },
				{ x = 30, y = 30, x2 = 31, y2 = 31, floor = "deep-water" },
			},
		} :: any,
		mode = "survival",
		seed = 3,
	})
	local net = Vars.net
	local clientOf, camera, was, internal = rawget(net, "client"), Core.camera, Time.delta, Time.getInternalTime()
	local out: Game = { seen = {}, core = {}, mended = 0, power = 0, water = 0, drawn = 0, voided = { 0, 0 } }
	local ok, why = pcall(function()
		local function at(a: number, b: number): any
			local build = Vars.world:build(a, b)
			assert.truthy(build, `nothing stands at {a}, {b}`)
			return build
		end
		local content = Vars.content
		local now = 0
		at(5, 20):configured(nil, content:item("copper"))
		at(22, 23):configured(nil, content:item("coal"))
		at(19, 23):configured(nil, content:item("sand"))
		at(30, 34):configured(nil, at(30, 30):pos())
		at(31, 13):configured(nil, at(29, 10):pos())
		at(31, 13):configured(nil, at(34, 10):pos())
		at(28, 10):configured(nil, content:item("copper"))
		at(29, 10):configured(nil, at(34, 10):pos())
		at(40, 10).items:add(content:item("copper"), 100000)
		for i, x_ in { 43, 35 } do
			local void = at(x_, 10)
			function void.acceptItem(): boolean
				return true
			end
			function void.handleItem()
				if now > 300 and now <= 1200 then
					out.voided[i] += 1
				end
			end
		end
		at(38, 43):configured(nil, at(38, 40):pos())
		at(33, 30):configured(nil, at(36, 30):pos())
		at(20, 26):configured(nil, at(20, 22):pos())
		at(14, 14):configured(nil, at(14, 17):pos())
		at(26, 27).items:add(content:item("coal"), 1)
		local core = at(20, 20)
		core.items:clear()
		-- The core takes all that comes and holds none of it, so it is never full.
		function core.acceptItem(): boolean
			return true
		end
		function core.handleItem(_self: any, _source: any, item: any)
			out.core[item.name] = (out.core[item.name] or 0) + 1
		end
		local hurt = at(13, 20)
		local heal = hurt.heal
		function hurt.heal(self: any, amount: number?)
			out.mended += 1
			heal(self, amount)
		end
		for _, build in Groups.build do
			local name = build.block.name
			if out.seen[name] == nil then
				local seen = { updates = 0, ticks = 0, longest = 0, build = build }
				out.seen[name] = seen
				local update = build.update
				build.update = function(self: any)
					seen.updates += 1
					seen.ticks += Time.delta
					seen.longest = math.max(seen.longest, Time.delta)
					update(self)
				end
			end
		end
		if client then
			function net.client(): boolean
				return true
			end
		end
		Core.camera = Camera.new()
		Core.camera:resize(200, 200)
		Core.camera.position:set(x, 160)
		Time.delta = delta
		for tick = delta, ticks, delta do
			now = tick
			if before ~= nil then
				before(tick, out.seen)
			end
			-- damaged all the time, so that each mending counts
			hurt.health = hurt.maxHealth / 2
			hurt:damage(1)
			Time.update()
			Vars.state.updateId += 1
			Groups.powerGraph:update()
			Turrets.update(false)
			assert.equal(Time.delta, delta)
			if tick == 300 or tick == 1200 then
				local sign = if tick == 300 then -1 else 1
				out.water += sign * at(38, 30).liquids:currentAmount()
				out.drawn += sign * at(41, 40).liquids:currentAmount()
			end
		end
		out.power = at(20, 22).power.status
		for _, build in Groups.build do
			Idle.settled(build)
		end
	end)
	net.client, Time.delta, Core.camera = clientOf, was, camera
	Time.setInternalTime(internal)
	world:close()
	if not ok then
		error(why, 0)
	end
	return out
end

-- With `turns` all are live, those far away too, as one is that is in one piece with the view: then it is this module that says when each
-- has its update. Without it most of what is far stands still (Horizon.spec).
local turns = false
local function played(resting: boolean, ...: any): Game
	local arguments, out = table.pack(...), nil :: any
	keep({ Core, Vars, Idle, Horizon }, {
		play = function()
			Idle.on, Horizon.on = resting, not turns
			out = (play :: any)(table.unpack(arguments, 1, arguments.n))
		end,
	}).play()
	return out
end

local function inTurns(test: () -> ()): () -> ()
	return function()
		turns = true
		local ok, why = pcall(test)
		turns = false
		if not ok then
			error(why, 0)
		end
	end
end

-- The span that each kind has.
local SPANS = {
	["titanium-conveyor"] = 1,
	router = 1,
	["liquid-router"] = FarBuildings.HANDS,
	["bridge-conduit"] = FarBuildings.HANDS,
	["rotary-pump"] = FarBuildings.HANDS,
	["water-extractor"] = FarBuildings.WORK,
	unloader = FarBuildings.HANDS,
	["phase-conveyor"] = FarBuildings.HANDS,
	["mechanical-drill"] = FarBuildings.WORK,
	["silicon-smelter"] = FarBuildings.WORK,
	["combustion-generator"] = FarBuildings.WORK,
	mender = FarBuildings.WORK,
	["bridge-conveyor"] = 1,
	["core-shard"] = 1,
}

-- Those that pass liquids on, and wait longer while next to nothing flows.
local PASSING = { ["liquid-router"] = true, ["bridge-conduit"] = true, ["rotary-pump"] = true }

return keep({ Core, Vars, Time }, {
	["far ones take turns and miss no time"] = inTurns(function()
		for _, delta in { 1, 3, 4 } do
			local far = played(false, 1200, delta, FAR, true)
			for name, span in SPANS do
				local seen = far.seen[name]
				local longest = if PASSING[name] then FarBuildings.QUIET else span
				assert.truthy(
					seen.ticks > 1200 - longest and seen.ticks <= 1200,
					`{name}: {seen.ticks} ticks at {delta}`
				)
				assert.truthy(seen.longest < longest + delta, `{name}: one of {seen.longest} ticks at {delta}`)
				local want = 1200 / math.max(span, delta)
				assert.truthy(seen.updates - want <= 1, `{name}: {seen.updates} for {want} at {delta}`)
				local least = 1200 / math.max(longest, delta)
				assert.truthy(seen.updates - least >= -1, `{name}: {seen.updates}, at least {least} at {delta}`)
			end
		end
	end),

	["they make and pass on what they did"] = inTurns(function()
		for _, resting in { false, true } do
			local near, far = played(resting, 2400, 2, NEAR, true), played(resting, 2400, 2, FAR, true)
			assert.truthy(near.core.copper > 300, `{near.core.copper} copper`)
			assert.truthy(near.core.lead > 3, `{near.core.lead} lead`)
			assert.truthy(near.core.silicon > 40, `{near.core.silicon} silicon`)
			for item, amount in near.core do
				local got = far.core[item] or 0
				assert.truthy(math.abs(got - amount) <= math.max(2, amount * 0.03), `{item}: {got} for {amount}`)
			end
			assert.truthy(near.mended >= 8, `{near.mended}`)
			assert.truthy(math.abs(near.mended - far.mended) <= 1, `mended {far.mended} for {near.mended}`)
			assert.near(far.power, near.power, 1e-6)
			assert.truthy(
				near.water > 800 and near.drawn > 80,
				`{near.water} of the pump, {near.drawn} of the extractor`
			)
			assert.near(far.water / near.water, 1, 0.02, "what the pump gives")
			assert.near(far.drawn / near.drawn, 1, 0.02, "what the extractor gives")
			assert.truthy(near.voided[1] > 150 and near.voided[2] > 60, `{near.voided[1]} and {near.voided[2]}`)
			for i, amount in near.voided do
				assert.near(far.voided[i] / amount, 1, 0.02, `items by way {i}`)
			end
		end
	end),

	["in a late client's long frames they make and pass on what they do in short ones"] = function()
		for _, resting in { false, true } do
			local short = played(resting, 2400, 4, NEAR, true)
			for _, delta in { 8, 12, 16 } do
				local long = played(resting, 2400, delta, NEAR, true)
				for item, amount in short.core do
					local got = long.core[item] or 0
					assert.truthy(
						math.abs(got - amount) <= math.max(2, amount * 0.03),
						`{item}: {got} for {amount} at {delta}`
					)
				end
				for name, seen in long.seen do
					if name ~= "titanium-conveyor" and SPANS[name] then
						assert.truthy(seen.ticks <= 2400 + 1e-6, `{name}: {seen.ticks} ticks at {delta}`)
					end
					if not resting and SPANS[name] then
						assert.near(seen.ticks, 2400, 1e-3, `{name} at {delta}`)
					end
				end
				if not resting then
					local carries = if FarBuildings.passesOne(long.seen.router.build) then 600 else 0
					assert.equal(long.seen.router.updates, carries)
				end
			end
		end
	end,

	["one that comes into view has its update at once, with all it was owed"] = inTurns(function()
		local checked = 0
		local game = played(false, 101, 1, FAR, true, function(tick: number, seen: { [string]: Seen })
			if tick == 101 then
				Core.camera.position:set(NEAR, 160)
			elseif tick == 100 then
				for name in SPANS do
					checked += if seen[name].ticks < 99 then 1 else 0
				end
			end
		end)
		assert.truthy(checked > 2, "some were owed something")
		for name in SPANS do
			assert.equal(game.seen[name].ticks, 101, name)
		end
	end),

	["one that waits isn't asked again before its turn, and none in view ever waits"] = function()
		for _, step in { 0, 9, 33, 60 } do
			local turn, asked, had, late = FarBuildings.turn, 0, 0, 0
			function FarBuildings.turn(build: any, roused: boolean?, owed: number?): (boolean, number?, any)
				asked += 1
				local has, pause, after = turn(build, roused, owed)
				had += if has then 1 else 0
				return has, pause, after
			end
			local counts: { [string]: number } = {}
			-- Whether each rested as the last frame ended.
			local rested: { [string]: boolean } = {}
			local shown = 0
			-- The view comes by from the left, so many units in each frame of 2 ticks.
			local ok, why = pcall(played, true, 400, 2, -1000, true, function(tick: number, seen: { [string]: Seen })
				local camera = Core.camera
				for name, one in seen do
					local build = one.build
					local inside = math.abs(build.x - camera.position.x) <= 100
						and math.abs(build.y - camera.position.y) <= 100
					if tick > 2 and inside and not Idle.rests(build) then
						shown += 1
						-- One that rested as the frame began may have been woken after its place in it, and has its
						-- update in the next: by then it is one that didn't rest.
						late += if one.updates == counts[name] and not rested[name] then 1 else 0
					end
					counts[name] = one.updates
					rested[name] = Idle.rests(build)
				end
				camera.position.x += step
			end)
			FarBuildings.turn = turn
			assert.truthy(ok, tostring(why))
			assert.equal(late, 0, `in view and not updated, with {step} a frame`)
			assert.truthy(step == 0 or shown > 25, `{shown} in view`)
			-- all but those that have a new place after one before them left
			assert.truthy(step > 9 or asked < had * 1.35, `asked {asked} times for {had} updates, with {step} a frame`)
		end
	end,

	["one that takes the place of one that waited doesn't wait for it"] = function()
		local checked = false
		played(true, 60, 1, NEAR, true, function(tick: number)
			if tick == 50 then
				local builds = Groups.build
				local place = Vars.world:build(5, 40).index__build + 1
				local last = builds.array.size
				assert.truthy(place < last)
				builds.idle.holds[place], builds.idle.holds[last] = 1e9, 0
				Vars.world:build(5, 40).tile:remove()
				assert.truthy(builds.idle.holds[place] <= builds.idle.clock)
				assert.equal(builds.idle.holds[last], nil)
				checked = true
			end
		end)
		assert.truthy(checked)
	end,

	["one whose rest is over by its own clock has its turn at once, and what carries an item an update never waits"] = function()
		local waited, never = 0, 0
		local function look(tick: number, seen: { [string]: Seen })
			if tick > 90 then
				local drill, bridge = seen["mechanical-drill"].build, seen["bridge-conveyor"].build
				FarBuildings.begin(0.5)
				if not FarBuildings.turn(drill) then
					waited += 1
					assert.truthy(FarBuildings.turn(drill, true), "roused")
				end
				assert.truthy(FarBuildings.turn(bridge), "a bridge conveyor")
				never += 1
				Time.delta = 1
			end
		end
		played(false, 100, 1, FAR, true, look)
		assert.truthy(waited > 5 and never == 10, `{waited} of {never}`)
	end,

	["in view each has every update, and so has each in a world of one's own"] = function()
		for _, game in { played(false, 300, 1, NEAR, true), played(false, 300, 1, FAR, false) } do
			for name in SPANS do
				assert.equal(game.seen[name].updates, 300, name)
				assert.equal(game.seen[name].ticks, 300, name)
			end
		end
	end,
})
