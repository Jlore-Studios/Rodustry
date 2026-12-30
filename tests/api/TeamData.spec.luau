--!strict
-- Rodustry: original file (GPL-3.0).
-- What a tick's statistics go over: the teams of a world that have something, not all 256 (src/core/game/Teams.luau).
local Api = require("../../src/api") :: any
local assert = require("../assert")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

return {
	["teams that never had anything have no data, and the first unit of one is counted in its place"] = function()
		local world = Api.createWorld({
			map = { width = 50, height = 40, blocks = { { block = "core-shard", x = 10, y = 10 } } },
			seed = 3,
		})
		local ok, err = pcall(function()
			world:step(5)
			local teams: any = Vars.state.teams
			local function with(): { number }
				local out = {}
				for _, team in Team.all do
					if teams:getOrNull(team) ~= nil then
						table.insert(out, team.id)
					end
				end
				return out
			end
			-- The core's, and the one that the waves are of.
			assert.equal(with(), { Team.sharded.id, Team.crux.id })
			Vars.content:unit("dagger"):spawn(Team.green, 200, 200)
			-- Between two that are there, and nobody has asked for it.
			teams.map[Team.green.id + 1] = nil
			teams:get(Team.blue).buildings:add({} :: any)
			teams:updateTeamStats()
			local present = {}
			for _, data in teams.present do
				table.insert(present, data.team.id)
			end
			assert.equal(present, { Team.sharded.id, Team.crux.id, Team.green.id, Team.blue.id })
			assert.equal(teams:get(Team.green).unitCount, 1)
			teams:get(Team.blue).buildings:clear()
		end)
		world:close()
		if not ok then
			error(err, 0)
		end
	end,
}
