--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/states/States beside the whole client: it plays its states as a player would, times each frame, and leaves the client as it was.
local assert = require("../assert")
local beside = require("../../tools/states/beside").beside
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local FloorRenderer = require("../../src/core/graphics/FloorRenderer") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign") :: any
local Results = require("../../tools/states/Results")
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

-- Runs it to its end. The clock is the test's: a frame is as long as Roblox says, and 5 ms of it the client's step.
local function run(shown: clients.Shown, options: any, each: ((said: string) -> ())?): (any, any)
	local States = beside(shown.player.world)
	States.ARRIVES, States.RESTS, States.OPENS, States.PULSES = 0.1, 0.1, 0.5, 2
	local clock, step = 0, Core.app.step
	-- What the client's own step is told to take, over what another one set.
	Core.app.step = function(self: any, seconds: number, loaded: boolean)
		step(self, seconds, loaded)
		clock += 0.005
	end
	local own, said, burned = Core.app.step, "", 0
	-- 20 ms, which go by the clock.
	options.burns = function(seconds: number)
		burned += seconds
		clock += seconds
	end
	options.costs = options.costs or 0
	options.pulse = options.pulse or function(): number
		return 2
	end
	options.clock = function(): number
		return clock
	end
	options.say = function(text: string)
		said = text
	end
	local it = States.start(options)
	local frames = 0
	while not it.done do
		shown.frame(1)
		clock += 1 / 60 - 0.005
		if each ~= nil then
			each(said)
		end
		frames += 1
		assert.truthy(frames < 3000, `it goes on and on: {said} after {clock} s`)
	end
	assert.equal(Core.app.step, own, "the client's step is its own again")
	assert.equal(rawget(Vars.net.provider, "receive"), nil)
	return it.result, States, burned
end

-- How far some numbers went.
local function ranges(): any
	local seen: { [string]: { least: number, most: number } } = {}
	return {
		of = function(name: string, value: number)
			local one = seen[name] or { least = value, most = value }
			one.least, one.most = math.min(one.least, value), math.max(one.most, value)
			seen[name] = one
		end,
		over = function(wants: { [string]: number })
			for name, least in wants do
				local one = seen[name]
				assert.truthy(one ~= nil and one.most - one.least > least, `{name}: {one and one.most - one.least}`)
			end
		end,
	}
end

-- These states, each timed as the clock goes, and nothing left open or held.
local function played(result: any, states: string)
	assert.equal(table.concat(result.failed, "\n"), "")
	local names = {}
	for i, row in result.rows do
		names[i] = row.state
		assert.equal(#row.rounds, 1, row.state)
		assert.truthy(row.first ~= nil, row.state)
		for n, value in { 60, 16.667, 16.667, 16.667, 5 } do
			assert.near(row.rounds[1][n], value, 0.01, `{row.state}: {Results.COLUMNS[n].name}`)
		end
		assert.equal(row.rounds[1][7], 4, "in ms")
		assert.equal(row.rounds[1][9], 2)
	end
	assert.equal(table.concat(names, ", "), states)
	assert.equal(Core.scene:getDialog(), nil)
	assert.equal(Core.input:held(), false)
end

return keep({ Core, FileSystem, FloorRenderer, OwnedCampaign, Time, UI, Vars }, {
	["the world at rest and a flight"] = ingame(function(shown: clients.Shown)
		local detached, saw = Core.settings:getBool("detach-camera"), ranges()
		local result = run(shown, { groups = { "small", "flying" }, rounds = 1, seconds = 1 }, function(said)
			if string.find(said, "flying", 1, true) ~= nil then
				saw.of("flight", Core.camera.position.x)
			end
		end)
		played(result, "small world, flying")
		saw.over({ flight = 30 })
		assert.equal(Vars.control.input.panning, false)
		assert.equal(Core.settings:getBool("detach-camera"), detached)
	end),
	["the planets, opened, turned, zoomed and closed"] = ingame(function(shown: clients.Shown)
		-- Their map is for the owner of a campaign.
		OwnedCampaign.ask = function() end
		local planets, saw = Vars.ui.planet, ranges()
		local result = run(shown, { groups = { "planets" }, rounds = 1, seconds = 1 }, function()
			if planets:isShown() then
				saw.of("turn", planets.state.camPos.x)
				saw.of("zoom", planets.zoom)
			end
		end)
		played(result, "planets opens, planets stands, planets turned, planets zoomed, planets closes")
		saw.over({ turn = 0.5, zoom = 0.4 })
	end),
	["research, opened, moved, zoomed and closed"] = ingame(function(shown: clients.Shown)
		local research, saw = Vars.ui.research, ranges()
		local view, stands = research.view, {}
		local result = run(shown, { groups = { "research" }, rounds = 1, seconds = 1 }, function(said)
			if research:isShown() then
				stands[said] = stands[said] or `{view.panX} {view.panY} {view.scaleX}`
				saw.of("pan", research.view.panX)
				saw.of("scale", research.view.scaleX)
			end
		end)
		played(result, "research opens, research stands, research moved, research zoomed, research closes")
		saw.over({ pan = 50, scale = 0.2 })
		assert.equal(stands["round 1 of 1: research"], stands["round 0 of 1: research"], "from where it began")
	end),
	["what a frame costs beside so much work, and only in rounds of its own"] = ingame(function(shown: clients.Shown)
		local result, States, burned =
			run(shown, { groups = { "small" }, rounds = 2, seconds = 0.5, costs = 2, burn = 30 })
		local row = result.rows[1]
		assert.equal(#row.rounds, 2)
		assert.near(row.rounds[2][2], 16.667, 0.01, "nothing is burned while it is timed")
		assert.equal(#row.costs, 2)
		for _, one in row.costs do
			assert.near(one[1], 16.667, 0.01)
			assert.equal(one[2], 2)
		end
		-- Each of the frames in those: of 46.7 ms.
		assert.near(burned, 2 * States.BURNS * 30 / 46.667, 0.2)
	end),
	["a world being entered, with the frames that were late"] = ingame(function(shown: clients.Shown)
		local late = false
		local connect, leave = Vars.ui.join.connect, Vars.ui.paused.runExitSave
		-- What the server and the menu do is another spec's.
		Vars.ui.join.connect = function()
			late = true
			Vars.state:set((require("../../src/core/core/GameState") :: any).State.playing)
		end
		Vars.ui.paused.runExitSave = function()
			Vars.state:set((require("../../src/core/core/GameState") :: any).State.menu)
		end
		local result = run(shown, { groups = { "entering" }, rounds = 1, seconds = 0.2, costs = 1 })
		Vars.ui.join.connect, Vars.ui.paused.runExitSave = connect, leave
		assert.equal(table.concat(result.failed, "\n"), "")
		assert.truthy(late)
		assert.equal(result.rows[1].state, "a world entered")
		assert.equal(#result.rows[1].costs, 0, "none for what happens once")
	end),
	["what the server sets is there while it is played, and gone afterwards"] = ingame(function(shown: clients.Shown)
		local asked = {}
		local result = run(shown, {
			groups = { "base", "fight" },
			rounds = 1,
			seconds = 0.2,
			scene = function(name: string)
				table.insert(asked, name)
				if name == "fight" then
					error("no room")
				end
			end,
		})
		assert.equal(table.concat(asked, " "), "base clear fight base clear fight")
		assert.equal(result.rows[1].state, "a base of 2,000")
		assert.equal(result.rows[2].state, "flying over a base")
		assert.equal(#result.failed, 2)
		assert.truthy(string.find(result.failed[1], `fight, round 0: the server's "fight"`, 1, true), result.failed[1])
	end),
	["the place without the game"] = function()
		local world = (require("./host") :: any).new()
		world.services.Players = {}
		local States = beside(world)
		States.ARRIVES, States.PULSES = 0.1, 2
		local clock = 0
		local row = States.empty({
			pulse = function(): number
				return 2
			end,
			rounds = 3,
			seconds = 0.5,
			costs = 2,
			burns = function(seconds: number)
				clock += seconds
			end,
			clock = function(): number
				return clock
			end,
		}, function()
			clock += 0.01
		end)
		assert.equal({ row.state, #row.rounds, #row.costs }, { "empty", 3, 2 } :: { any })
		assert.near(row.rounds[1][2], 10, 1e-6)
		assert.near(row.costs[2][1], 10, 1e-6)
		assert.equal(row.rounds[1][7], 4)
	end,
	["a flag is on in every other pair of rounds, and as it was afterwards"] = ingame(function(shown: clients.Shown)
		local before, order = FloorRenderer.jumps, ""
		local result, States = run(shown, {
			groups = { "small" },
			rounds = 2,
			seconds = 0.2,
			flag = `core/graphics/FloorRenderer.jumps={not before}`,
			pulse = function(): number
				local now = if FloorRenderer.jumps == before then "a" else "b"
				order ..= if string.sub(order, -1) == now then "" else now
				return 2
			end,
		})
		-- The first time that is in no middle, and a, b, b, a.
		assert.equal(order, "aba")
		assert.equal(FloorRenderer.jumps, before)
		assert.equal(#result.rows, 2)
		for _, row in result.rows do
			assert.equal(#row.rounds, 2, row.variant)
		end
		assert.truthy(Results.sides(result) ~= nil)
		for _, wrong in
			{ "jumps=false", "core/graphics/FloorRenderer.jumps", "core/graphics/FloorRenderer.jumps=maybe" }
		do
			assert.errors(function()
				States.flag(wrong)
			end)
		end
	end),
	["a state that can't be played is said, and the rest goes on"] = ingame(function(shown: clients.Shown)
		local show = Vars.ui.planet.show
		Vars.ui.planet.show = function() end
		local result = run(shown, { groups = { "planets", "small" }, rounds = 1, seconds = 0.2 })
		Vars.ui.planet.show = show
		assert.equal(#result.failed, 2)
		assert.truthy(string.find(result.failed[1], "planets, round 0: planets didn't open", 1, true), result.failed[1])
		assert.equal(result.rows[1].state, "small world")
	end),
})
