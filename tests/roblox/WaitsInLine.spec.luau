--!strict
-- Rodustry: original file (GPL-3.0).
-- A player of Tower Defense who asks for more blocks at once than the limit (TowerConfig's placeRate and breakRate): what is over it
-- waits in their line and is built later. A place's server and the player's client, each on its own (tools/soak).
local assert = require("../assert")
local loader = require("../../bench/loader")
local Soak = require("../../tools/soak/Soak") :: any

return {
	["a line of conveyors over the limit is built in turns, and comes down in turns"] = function()
		local soak = Soak.new({
			mode = "towerDefense",
			config = { placeRate = { count = 10, ticks = 120 }, breakRate = { count = 10, ticks = 120 } },
			players = 1,
			seed = 2,
			loads = { loader.new("server"), loader.new("server") },
		})
		local seat = soak.seats[1]
		seat.acts.act = function() end
		local function wait(ticks: number)
			for _ = 1, ticks do
				soak:step(true)
			end
		end
		wait(240)
		assert.truthy(seat.client.playing(), "they aren't in yet")

		local Vars = seat.client.Vars
		local BuildPlan = seat.load("src/core/entities/units/BuildPlan")
		local Build = seat.load("src/core/world/Build")
		local conveyor, unit = Vars.content:block("conveyor"), Vars.player.unit
		local line: { { number } } = {}
		local x, y = unit.x // 8, unit.y // 8
		for tx = x - 12, x + 12 do
			for ty = y - 12, y + 12 do
				if #line < 25 and Build.validPlace(conveyor, Vars.player.team, tx, ty, 0) then
					table.insert(line, { tx, ty })
				end
			end
		end
		local function standing(): number
			local count = 0
			for _, at in line do
				local tile = soak.server.Vars.world:tile(at[1], at[2])
				if tile:block().name == "conveyor" then
					count += 1
				end
			end
			return count
		end

		for _, at in line do
			unit.plans:addLast(BuildPlan.new(at[1], at[2], 0, conveyor))
		end
		wait(90)
		assert.equal({ standing(), unit.plans.size }, { 10, 15 })
		wait(120)
		assert.equal(standing(), 20)
		wait(120)
		assert.equal({ standing(), unit.plans.size }, { 25, 0 })

		for _, at in line do
			unit.plans:addLast(BuildPlan.new(at[1], at[2]))
		end
		wait(90)
		assert.equal({ standing(), unit.plans.size }, { 15, 15 })
		wait(240)
		assert.equal({ standing(), unit.plans.size }, { 0, 0 })
		assert.equal(soak.order, {})
		soak:close()
	end,
}
