--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's buildings that were left alone for a while, as the view comes to them: in the first frame that shows one it is what it is on a
-- client that updated it all along (src/view/FarBuildings, src/view/Turrets). And how many are updated and asked for in a frame.
local Api = require("../../src/api")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local Groups: any = require("../../src/core/gen/Groups")
local Horizon = require("../../src/view/Horizon")
local Idle: any = require("../../src/core/entities/Idle")
local Items: any = require("../../src/core/content/Items")
local Team: any = require("../../src/core/game/Team")
local Threads = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

-- What is drawn of a kind, and how far apart it may be: what grows by itself is worked out in one step in place of many. Not the charge of a
-- mender and an overdrive projector: it isn't drawn, and starts again at 0 whatever it was above its reload.
local SHOWN: { [string]: { [string]: number } } = {
	["silicon-smelter"] = { progress = 0.03, warmup = 0.02, totalProgress = 1.5 },
	["mechanical-drill"] = { warmup = 0.02, timeDrilled = 1.5 },
	["combustion-generator"] = { productionEfficiency = 0, totalTime = 1.5 },
	mender = { heat = 0.02, phaseHeat = 0.02 },
	["overdrive-projector"] = { heat = 0.02 },
	["force-projector"] = { radscl = 0.02, warmup = 0.02, buildup = 0.1 },
	["water-extractor"] = { warmup = 0.02, pumpTime = 1.5 },
	duo = { rotation = 0.5, reloadCounter = 1.5, shootWarmup = 0.02 },
	hail = { rotation = 0.5, reloadCounter = 1.5, shootWarmup = 0.02 },
}
-- And what comes round to its beginning again, at so much.
local ROUND: { [string]: { [string]: number } } = {
	["silicon-smelter"] = { progress = 1 },
	duo = { reloadCounter = 20 },
	hail = { reloadCounter = 100 },
}
local LIQUIDS = { ["liquid-router"] = true, ["liquid-tank"] = true, ["bridge-conduit"] = true, ["rotary-pump"] = true }

-- What waits for the frame that draws while it is in view, and what doesn't, besides LIQUIDS.
local WAITS = {
	["silicon-smelter"] = true,
	["mechanical-drill"] = true,
	["combustion-generator"] = true,
	mender = true,
	["water-extractor"] = true,
}
local STEADY = { ["titanium-conveyor"] = true, ["overdrive-projector"] = true, ["core-shard"] = true }

-- Plays on a client with a base around the tile 43, 25, and belts that run along y = 50.
local function based(play: (view: any) -> ())
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	place("silicon-smelter", 30, 20)
	place("power-source", 30, 23)
	place("mechanical-drill", 34, 20)
	place("combustion-generator", 37, 20)
	place("mender", 40, 20)
	-- it reaches none of the others
	place("overdrive-projector", 46, 37)
	place("power-source", 48, 37)
	place("force-projector", 47, 20)
	place("power-source", 44, 23)
	place("water-extractor", 52, 20)
	place("power-source", 52, 23)
	place("rotary-pump", 30, 30)
	place("power-source", 30, 33)
	place("liquid-router", 32, 30)
	place("bridge-conduit", 33, 30)
	place("bridge-conduit", 36, 30)
	place("liquid-tank", 38, 30)
	place("duo", 55, 30)
	place("hail", 57, 30)
	-- so that none of the three is ever full
	place("liquid-void", 54, 20)
	place("item-void", 29, 20)
	place("item-void", 34, 22)
	place("item-source", 20, 50)
	for x = 21, 60 do
		place("titanium-conveyor", x, 50)
	end
	place("item-void", 61, 50)
	local world = Api.createWorld({
		map = {
			width = 80,
			height = 60,
			blocks = blocks,
			ground = {
				{ x = 34, y = 20, x2 = 35, y2 = 21, floor = "stone", overlay = "ore-lead" },
				{ x = 30, y = 30, x2 = 31, y2 = 31, floor = "deep-water" },
			},
		} :: any,
		mode = "survival",
		seed = 3,
	})
	local net = Vars.net
	local clientOf, camera, was, internal = rawget(net, "client"), Core.camera, Time.delta, Time.getInternalTime()
	local ok, why = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local function link(x: number, y: number, ...: any)
			for _, other in { ... } do
				at(x, y):configured(nil, other:pos())
			end
		end
		link(30, 23, at(30, 20))
		link(44, 23, at(40, 20), at(47, 20))
		link(48, 37, at(46, 37))
		link(52, 23, at(52, 20))
		link(30, 33, at(30, 30))
		link(33, 30, at(36, 30))
		at(20, 50):configured(nil, Items.copper)
		at(30, 20).items:add(Items.coal, 2000)
		at(30, 20).items:add(Items.sand, 4000)
		at(37, 20).items:add(Items.coal, 1000)
		for _, turret in { at(55, 30), at(57, 30) } do
			for _ = 1, 10 do
				turret:handleItem(turret, Items.graphite)
			end
			-- It shoots nothing, so nothing changes what it aims at.
			function turret.shoot() end
		end
		-- both reach it
		Vars.content:unit("dagger"):spawn(Team.crux, 56 * 8, 40 * 8)
		Groups.unit:updatePhysics()
		Vars.state.teams:updateTeamStats()
		function net.client(): boolean
			return true
		end
		Core.camera = Camera.new()
		Core.camera:resize(200, 200)
		Time.delta = 1
		play(Core.camera.position)
	end)
	Threads.setSlice(nil)
	net.client, Time.delta, Core.camera = clientOf, was, camera
	Time.setInternalTime(internal)
	world:close()
	if not ok then
		error(why, 0)
	end
end

-- When the view leaves.
local AWAY = 200

-- A frame of a client, whose every other one draws the world, or one that updates all.
local function frame(tick: number, all: boolean?, spares: boolean?)
	Time.update()
	Vars.state.updateId += 1
	Groups.powerGraph:update()
	if all then
		Groups.build:update()
	else
		Turrets.update(tick % 2 == 0, spares)
	end
end

-- `waited`: for how many ticks it had no update as that frame began, and `behind` as it was drawn.
type Shown = { tick: number, waited: number, behind: number, fields: { [string]: number }, liquid: number? }

-- What one shows, and how far that is from what it shows elsewhere.
local function fieldsOf(build: any): { [string]: number }
	local fields = {}
	for field in SHOWN[build.block.name] or {} do
		-- one that shares its name with a method, or with the building's own
		fields[field] = build[field .. "Field"] or build[field]
	end
	return fields
end

local function same(name: string, got: { [string]: number }, want: { [string]: number }, which: string): number
	local compared = 0
	for field, value in want do
		compared += 1
		local far = math.abs(got[field] - value)
		local round = ROUND[name] and ROUND[name][field]
		if round then
			far = math.min(far, math.abs(round - far))
		end
		assert.truthy(far <= SHOWN[name][field], `{which}: {field} is {got[field]} for {value}`)
	end
	return compared
end

-- The view stands over the base until all runs, then far away, and then comes over it at `speed`, or is there at once if that is 0. `all`: every
-- one has every update. What each building shows in the first frame that has it in view.
local function comes(speed: number, all: boolean): { [string]: Shown }
	local out: { [string]: Shown } = {}
	based(function(view: any)
		local updated: { [any]: number } = {}
		local now = 0
		for _, build in Groups.build do
			if SHOWN[build.block.name] ~= nil or LIQUIDS[build.block.name] then
				updated[build] = 0
				local update = build.update
				build.update = function(self: any)
					updated[self] = now
					update(self)
				end
			end
		end
		view:set(400, 200)
		local waited: { [any]: number } = {}
		local smelter, drill, extractor
		for build in updated do
			local name = build.block.name
			smelter = if name == "silicon-smelter" then build else smelter
			drill = if name == "mechanical-drill" then build else drill
			extractor = if name == "water-extractor" then build else extractor
		end
		for tick = 1, 1200 do
			now = tick
			if tick == AWAY then
				view.x = if speed > 0 then -500 * speed else -4000
			elseif tick > AWAY and speed > 0 then
				view.x = math.min(view.x + speed, 400)
			elseif tick == AWAY + 501 then
				view.x = 300
			elseif tick == AWAY + 503 then
				view.x = 400
			end
			for build, last in updated do
				waited[build] = tick - 1 - last
			end
			-- warmed up in steps of one length
			frame(tick, all or tick < AWAY, true)
			for build in updated do
				local name, half = build.block.name, build.block.size * 4
				if
					tick < AWAY
					or out[name] ~= nil
					or math.abs(build.x - view.x) >= 100 + half
					or math.abs(build.y - view.y) >= 100 + half
				then
					continue
				end
				Idle.settled(build)
				local liquids = if LIQUIDS[name] then build.liquids else nil
				out[name] = {
					tick = tick,
					waited = waited[build],
					behind = tick - updated[build],
					fields = fieldsOf(build),
					liquid = if liquids ~= nil then liquids:currentAmount() / build.block.liquidCapacity else nil,
				}
			end
		end
		-- else two that stand still are compared
		assert.truthy(smelter:shouldConsume(), "the smelter is full")
		assert.truthy(drill:shouldConsume(), "the drill is full")
		assert.truthy(extractor:shouldConsume(), "the extractor is full")
	end)
	return out
end

return keep({ Core, Vars, Time, Idle, Horizon }, {
	["one that was left alone is right in the first frame that shows it"] = function()
		-- All are live, as those are that are in one piece with the view: what stands still is Horizon.spec's.
		Horizon.on = false
		for _, resting in { false, true } do
			Idle.on = resting
			for _, speed in { 0, 1, 3, 11 } do
				local want, got = comes(speed, true), comes(speed, false)
				local waited, compared = 0, 0
				for name, shown in want do
					local seen = got[name]
					local which = `{name} at {speed} a tick{if resting then ", resting" else ""}`
					assert.equal(seen.tick, shown.tick, which)
					waited = math.max(waited, seen.waited)
					-- each waits for the frame that draws
					assert.truthy(resting or seen.behind <= 1, `{which}: {seen.behind} ticks behind`)
					compared += same(name, seen.fields, shown.fields, which)
					-- a jump shows it as it is between two of its turns
					if shown.liquid ~= nil and speed > 0 then
						compared += 1
						assert.near(seen.liquid :: number, shown.liquid :: number, 0.03, which)
					end
				end
				-- all of SHOWN, and the levels of LIQUIDS
				assert.equal(compared, if speed > 0 then 25 else 21, `at {speed} a tick`)
				assert.truthy(resting or speed > 0 or waited > 10, `none waited for more than {waited} ticks`)
			end
		end
	end,

	["what is in view has its update in the frames that draw, and does as much"] = function()
		Horizon.on = false
		type Seen = { updates: number, ticks: number, fields: { [string]: number }, held: number }
		local function stands(spares: boolean, delta: number): { [string]: Seen }
			local out: { [string]: Seen } = {}
			based(function(view: any)
				view:set(360, 240)
				Core.camera:resize(1000, 1000)
				Time.delta = delta
				for _, build in Groups.build do
					local name, update = build.block.name, build.update
					if out[name] ~= nil then
						continue
					end
					local seen: Seen = { updates = 0, ticks = 0, fields = {}, held = 0 }
					out[name] = seen
					build.update = function(self: any)
						seen.updates += 1
						seen.ticks += Time.delta
						update(self)
						-- the frame that draws is the odd one
						seen.fields = fieldsOf(self)
						local items, liquids = self.items, self.liquids
						seen.held = (if items ~= nil then items:total() else 0)
							+ (if liquids ~= nil then liquids:currentAmount() / self.block.liquidCapacity else 0)
					end
				end
				for tick = 1, AWAY + 601 do
					frame(tick, tick <= AWAY, spares)
				end
			end)
			return out
		end
		Idle.on = false
		for _, delta in { 1, 2, 4 } do
			local want, got = stands(false, delta), stands(true, delta)
			for name, all in want do
				local seen, which = got[name], `{name} at {delta}`
				assert.near(seen.ticks, all.ticks, 1e-3, which)
				same(name, seen.fields, all.fields, which)
				assert.near(seen.held, all.held, math.max(2, all.held * 0.03), which)
				-- (200 of 801 ticks have them all)
				if WAITS[name] then
					assert.truthy(seen.updates < all.updates * 0.64, `{which}: {seen.updates} updates of {all.updates}`)
				elseif LIQUIDS[name] or STEADY[name] then
					assert.equal(seen.updates, all.updates, which)
				end
			end
			assert.equal(want["silicon-smelter"].updates, AWAY + 601)
		end
	end,

	["one that is far waits, and a belt has its updates without being asked for"] = function()
		Horizon.on, Idle.on = false, false
		based(function(view: any)
			-- the generator is 100 units to the right of the view's edge
			view:set(296 - 4 - 100 - 100, 200)
			local generator, belts, asked = 0, 0, 0
			for _, build in Groups.build do
				local name, update = build.block.name, build.update
				if name == "combustion-generator" or name == "titanium-conveyor" then
					build.update = function(self: any)
						if name == "combustion-generator" then
							generator += 1
						else
							belts += 1
						end
						update(self)
					end
				end
			end
			Threads.setSlice(function()
				asked += 1
			end)
			for tick = 1, 600 do
				frame(tick, false, true)
			end
			-- once in 30 ticks and as the bounds are laid
			assert.truthy(generator >= 19 and generator <= 25, `{generator} updates of a generator`)
			assert.truthy(belts > 40 * 400, `{belts} updates of belts`)
			assert.truthy(
				asked < belts / 2,
				`asked {asked} times for {belts} updates of belts, and what others there are`
			)
		end)
	end,
})
