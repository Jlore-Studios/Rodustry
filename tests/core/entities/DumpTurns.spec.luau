--!strict
-- Rodustry: original file (GPL-3.0).
-- Whose turn it is among a building's neighbors to take an item (cdump), when a neighbor goes while the building has nobody to give
-- to, and another comes. Java brings the turn back into the list with the next dump, whoever takes something or not. A drill
-- that went to rest before that dump would go on with another neighbor.
local Api = require("../../../src/api")
local Idle: any = require("../../../src/core/entities/Idle")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

-- Around the drill at 20, 20: what holds 300 of an item, and none more.
local AROUND = { { 18, 20 }, { 20, 18 }, { 22, 20 }, { 20, 22 } }

-- What each of the four was given after one of them went and came back.
local function play(resting: boolean): { [string]: any }
	Idle.on = resting
	local world = Api.createWorld({
		map = {
			width = 60,
			height = 40,
			ground = { { x = 20, y = 20, x2 = 21, y2 = 21, overlay = "ore-copper" } },
			blocks = {
				{ block = "core-shard", x = 50, y = 30, team = "sharded" },
				{ block = "mechanical-drill", x = 20, y = 20, team = "sharded" },
			},
		} :: any,
		mode = "sandbox",
		seed = 1,
	})
	local out: { [string]: any } = {}
	local ok, err = pcall(function()
		local copper, container = Vars.content:item("copper"), Vars.content:block("container")
		local drill = Vars.world:build(20, 20)
		local team = drill.team
		local function put(i: number)
			Vars.world:tile(AROUND[i][1], AROUND[i][2]):setNet(container, team, 0)
		end
		for i = 1, 4 do
			put(i)
		end
		local function fill(i: number, amount: number)
			local build = Vars.world:build(AROUND[i][1], AROUND[i][2])
			build.items:set(copper, amount)
			-- as the net or a script changes them
			drill:noSleep()
			Idle.wake(drill)
		end
		-- Three have had their turn.
		drill.items:add(copper, 3)
		local steps = 0
		while drill.cdump ~= 3 and steps < 3000 do
			world:step(1)
			steps += 1
		end
		assert.equal({ drill.cdump, drill.proximity.size }, { 3, 4 })
		-- Nobody takes any more, and one goes.
		for i = 1, 4 do
			fill(i, 300)
		end
		drill.items:set(copper, 10)
		world:step(60)
		Vars.world:tile(AROUND[4][1], AROUND[4][2]):setNet(Vars.content:block("air"))
		world:step(60)
		out.rests = Idle.rests(drill)
		-- It comes back, and all have room for some.
		put(4)
		for i = 1, 4 do
			fill(i, 0)
		end
		world:step(7)
		out.given = {}
		for i = 1, 4 do
			out.given[i] = Vars.world:build(AROUND[i][1], AROUND[i][2]).items:get(copper)
		end
	end)
	world:close()
	assert.truthy(ok, err)
	return out
end

return keep({ Idle, Time, Vars }, {
	["a drill that rested goes on with the neighbor whose turn it is"] = function()
		local plain, rested = play(false), play(true)
		assert.truthy(rested.rests, "it rests while nobody takes anything")
		assert.equal(rested.given, plain.given)
	end,
})
