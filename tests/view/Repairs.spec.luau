--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's repair fields (src/view/UnitSteps) go through those of a team who are hurt, not through all who stand near: whoever is hurt, comes
-- near or goes is repaired in the same frame, and as much, as with upstream's search.
local EntityGroup: any = require("../../src/core/entities/EntityGroup")
local Groups: any = require("../../src/core/gen/Groups")
local Mathf: any = require("../../src/core/arc/math/Mathf")
local Needs: any = require("../../src/core/entities/units/Needs")
local Rand: any = require("../../src/core/arc/math/Rand")
local RepairFieldAbility: any = require("../../src/core/entities/abilities/RepairFieldAbility")
local Core: any = require("../../src/core/arc/Core")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local UnitSteps = require("../../src/view/UnitSteps")
local Units: any = require("../../src/core/entities/Units")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

local KINDS = { "nova", "dagger", "nova", "pulsar", "quasar", "nova", "flare", "nova" }
local FRAMES = 160

type Played = { rows: { string }, searches: number, repaired: number }

-- Plays novas and others of two teams. hurts: whether any is ever hurt. short: as UnitSteps has it, or with upstream's search.
local function played(short: boolean, hurts: boolean): Played
	local out: Played = { rows = {}, searches = 0, repaired = 0 }
	EntityGroup.lastId = 100000
	Mathf.rand:setSeed(0, 3)
	local busy = busyworld.new(0, 900, 400)
	local net, delta, update, nearby = Vars.net, Time.delta, RepairFieldAbility.update, Units.nearby
	local clientOf = rawget(net, "client")
	local ok, why = pcall(function()
		busyworld.look(360, 260, 1)
		local said, units = Rand.new(0, 9), {} :: { any }
		for i = 0, 31 do
			local unit = Vars.content
				:unit(KINDS[i % #KINDS + 1])
				:spawn(if i < 16 then Team.crux else Team.sharded, 100 + i % 4 * 30, 100 + i // 4 * 30)
			table.insert(units, unit)
			-- ready soon, each at another time
			for _, ability in unit.abilities do
				if RepairFieldAbility.instanceOf(ability) then
					ability.healTimer = ability.reload - i % 7 * 3
				end
			end
		end
		function net.client(): boolean
			return true
		end
		function RepairFieldAbility.update(self: any, unit: any)
			update(self, unit)
			if self.hasHealed then
				out.repaired += 1
				self.hasHealed = false
			end
		end
		function Needs.Units.nearby(...: any)
			-- a search of a team's units around a place
			out.searches += if select("#", ...) == 5 then 1 else 0
			nearby(...)
		end
		for frame = 1, FRAMES do
			Time.delta = 2
			for i, unit in units do
				unit.health = if hurts then unit.health else unit.maxHealth
				if hurts and said:random(1) < 0.01 then
					unit.health -= 20
				elseif said:random(1) < 0.02 then
					-- One that goes far from most others, and one that comes back. None goes beyond the edges of a team's tree of units, where
					-- a search finds nobody and no unit lives.
					unit.x = if unit.x < 400 then 500 + i % 8 * 80 else 120
				end
			end
			Vars.state.teams:updateTeamStats()
			Groups.unit:updatePhysics()
			UnitSteps.begin()
			if not short then
				RepairFieldAbility.nearby = nil
			end
			for _, unit in units do
				for _, ability in unit.abilities do
					if RepairFieldAbility.instanceOf(ability) then
						ability:update(unit)
					end
				end
			end
			UnitSteps.finish()
			local row = {}
			for i, unit in units do
				table.insert(row, `{i} {unit.type.name} {unit.health}`)
				for _, ability in unit.abilities do
					if RepairFieldAbility.instanceOf(ability) then
						table.insert(
							row,
							`{ability.healTimer} {ability.downTimer} {ability.healthMissing} {ability.healNow}`
						)
					end
				end
			end
			out.rows[frame] = table.concat(row, ", ")
		end
	end)
	RepairFieldAbility.update, Needs.Units.nearby = update, nearby
	net.client, Time.delta = clientOf, delta
	busy.close()
	if not ok then
		error(why, 0)
	end
	return out
end

-- Each game has globals of its own.
local function play(short: boolean, hurts: boolean): Played
	local out: Played
	keep({ Core, Vars }, {
		play = function()
			out = played(short, hurts)
		end,
	}).play()
	return out
end

return {
	["whoever is hurt is repaired as with upstream's search, without one"] = function()
		local want, got = play(false, true), play(true, true)
		assert.truthy(want.repaired > 20, `{want.repaired} repaired`)
		for frame, row in want.rows do
			assert.equal(got.rows[frame], row, `frame {frame}`)
		end
		assert.equal(got.repaired, want.repaired)
		assert.truthy(want.searches > 50, `{want.searches} searches`)
		assert.equal(got.searches, 0)
	end,

	["and so it is while nobody is hurt"] = function()
		assert.equal(play(true, false).rows, play(false, false).rows)
	end,

	["after a client's units, any other search is upstream's, and nobody is held"] = function()
		UnitSteps.finish()
		assert.equal(RepairFieldAbility.nearby, nil)
	end,
}
