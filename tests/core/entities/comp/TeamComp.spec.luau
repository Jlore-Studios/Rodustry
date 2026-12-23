--!strict
-- Rodustry: original file (GPL-3.0).
-- TeamComp (src/core/entities/comp/TeamComp.luau): the team field, derelict as upstream's is. The readers go
-- through Team.rules(), Team.data() and state.teams over stub cores; inFogTo past its same-team term reads
-- fogControl and errors naming it.

local assert = require("../../../assert")
local GameState = require("../../../../src/core/core/GameState")
local Team = require("../../../../src/core/game/Team")
local TeamComp = require("../../../../src/core/entities/comp/TeamComp")
local Vars = require("../../../../src/core/Vars")

-- Runs fn with a fresh Vars.state, then puts the old one back.
local function withState(fn: () -> ())
	local old = Vars.state
	Vars.state = GameState.new()
	local ok, err = pcall(fn)
	Vars.state = old
	if not ok then
		error(err, 0)
	end
end

local function core(team: any, x: number, y: number): any
	return {
		team = team,
		x = x,
		y = y,
		getX = function(self: any): number
			return self.x
		end,
		getY = function(self: any): number
			return self.y
		end,
		dst2 = function(self: any, px: number, py: number): number
			local dx, dy = self.x - px, self.y - py
			return dx * dx + dy * dy
		end,
	}
end

return {
	["the default team is derelict"] = function()
		assert.truthy(TeamComp.fields.team == Team.derelict)
		assert.truthy(Team.get(0) == Team.derelict)
	end,

	["the readers go through the team's rules, data and cores"] = function()
		withState(function()
			local entity: any = { team = Team.sharded, x = 0, y = 0 }
			assert.equal(TeamComp.core(entity), nil, "no cores yet")
			assert.equal(TeamComp.cheating(entity), false, "no cheat rule by default")
			assert.equal(TeamComp.closestCore(entity), nil)
			assert.equal(TeamComp.closestEnemyCore(entity), nil)

			local mine = core(Team.sharded, 30, 40)
			local theirs = core(Team.crux, 3, 4)
			Vars.state.teams:registerCore(mine)
			Vars.state.teams:registerCore(theirs)
			Vars.state.teams:updateEnemies()
			assert.truthy(rawequal(TeamComp.core(entity), mine))
			assert.truthy(rawequal(TeamComp.closestCore(entity), mine))
			assert.truthy(rawequal(TeamComp.closestEnemyCore(entity), theirs))

			Vars.state.rules.teams:get(Team.sharded).cheat = true
			assert.equal(TeamComp.cheating(entity), true, "the team rule decides")

			assert.equal(TeamComp.inFogTo(entity, Team.sharded), false, "one's own team is never fogged")
			local fogControl = Vars.fogControl
			Vars.fogControl = nil
			local ok, err = pcall(TeamComp.inFogTo, entity, Team.crux)
			Vars.fogControl = fogControl
			assert.equal(ok, false)
			assert.truthy(string.find(tostring(err), "not yet ported (fogControl)", 1, true))
		end)
	end,
}
