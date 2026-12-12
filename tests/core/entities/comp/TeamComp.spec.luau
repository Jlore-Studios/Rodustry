--!strict
-- Rodustry: original file (GPL-3.0).
-- TeamComp (src/core/entities/comp/TeamComp.luau): the team field, derelict as upstream's is. cheating() reads
-- Team.rules() and core() reads Team.data(), so both error until ItemModule and Teams are ported; inFogTo() reads
-- fogControl and closestCore()/closestEnemyCore() read state.teams, which wait for M4.

local assert = require("../../../assert")
local Team = require("../../../../src/core/game/Team")
local TeamComp = require("../../../../src/core/entities/comp/TeamComp")

return {
	["the default team is derelict"] = function()
		assert.truthy(TeamComp.fields.team == Team.derelict)
		assert.truthy(Team.get(0) == Team.derelict)
	end,

	["the readers wait for their systems"] = function()
		local entity = { team = Team.sharded }
		local cases = {
			{ name = "cheating", args = {} },
			{ name = "inFogTo", args = { Team.crux } },
			{ name = "core", args = {} },
			{ name = "closestCore", args = {} },
			{ name = "closestEnemyCore", args = {} },
		}
		for _, case in cases do
			local ok, err = pcall(function()
				return (TeamComp :: any)[case.name](entity, table.unpack(case.args))
			end)
			assert.truthy(not ok, `TeamComp.{case.name} runs`)
			assert.truthy(string.find(err, "not yet ported", 1, true) ~= nil, `TeamComp.{case.name} errors: {err}`)
		end
	end,
}
