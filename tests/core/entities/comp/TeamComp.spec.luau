--!strict
-- Rodustry: original file (GPL-3.0).
-- TeamComp (src/core/entities/comp/TeamComp.luau): the team field, derelict as upstream's is. core() reads the
-- team's data; cheating() reads Team.rules(), inFogTo() reads fogControl, and closestCore()/closestEnemyCore()
-- read the teams' active sets, which wait for their systems.

local assert = require("../../../assert")
local Team = require("../../../../src/core/game/Team")
local TeamComp = require("../../../../src/core/entities/comp/TeamComp")

return {
	["the default team is derelict"] = function()
		assert.truthy(TeamComp.fields.team == Team.derelict)
		assert.truthy(Team.get(0) == Team.derelict)
	end,

	["core reads the team's data, and the rest wait for their systems"] = function()
		local entity = { team = Team.sharded }
		assert.equal(TeamComp.core(entity), nil, "no cores yet")
		local cases = {
			{ name = "cheating", args = {} },
			{ name = "inFogTo", args = { Team.crux } },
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
