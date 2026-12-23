--!strict
-- Rodustry: original file (GPL-3.0).
-- Team (src/core/game/Team.luau) against Java's 256 teams (data/upstream/vectors/team.json, by
-- tools/extract/Vectors.java): the six named teams and the placeholders Team's static block draws from Mathf.rand.
local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local GameState = require("../../../src/core/core/GameState")
local LAccess = require("../../../src/core/logic/LAccess")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Rules = require("../../../src/core/game/Rules")
local Senseable = require("../../../src/core/logic/Senseable")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/team.json"))

local function same(c: any, bits: { number }): boolean
	return calls.same(c.r, calls.float(bits[1]))
		and calls.same(c.g, calls.float(bits[2]))
		and calls.same(c.b, calls.float(bits[3]))
		and calls.same(c.a, calls.float(bits[4]))
end

-- Runs fn with a fresh Vars.state, then puts the old one back.
local function withState(fn: (any) -> ())
	local old = Vars.state
	Vars.state = GameState.new()
	local ok, err = pcall(fn, Vars.state)
	Vars.state = old
	if not ok then
		error(err, 0)
	end
end

return {
	["every team's name, color, palette and flags are Java's, bit for bit"] = function()
		assert.equal(#vectors.teams, 256)
		local wrong = {}
		for _, want in vectors.teams do
			local t = Team.all[want.id + 1]
			local ok = t ~= nil
				and t.id == want.id
				and t.name == want.name
				and same(t.color, want.color)
				and t.hasPalette == want.hasPalette
				and t.ignoreUnitCap == want.ignoreUnitCap
			for i = 1, 3 do
				ok = ok and t ~= nil and same(t.palette[i], want.palette[i]) and t.palettei[i] == want.palettei[i]
			end
			if not ok then
				table.insert(wrong, want.name)
			end
		end
		assert.none(wrong, "teams that differ from Java's")
	end,

	["baseTeams holds the first six, and the named teams are fields"] = function()
		assert.equal(#Team.baseTeams, #vectors.baseTeams)
		for i, id in vectors.baseTeams do
			assert.equal(Team.baseTeams[i], Team.all[id + 1])
		end
		assert.equal(Team.derelict, Team.all[1])
		assert.equal(Team.sharded, Team.all[2])
		assert.equal(Team.crux, Team.all[3])
		assert.equal(Team.malis, Team.all[4])
		assert.equal(Team.green, Team.all[5])
		assert.equal(Team.blue, Team.all[6])
		assert.equal(Team.neoplastic, Team.all[7])
	end,

	["get takes an id's low byte, as Java's (byte)id & 0xff does"] = function()
		assert.equal(Team.get(0), Team.derelict)
		assert.equal(Team.get(255).id, 255)
		assert.equal(Team.get(256), Team.derelict)
		assert.equal(Team.get(-1).id, 255)
		assert.equal(Team.get(-255), Team.sharded)
		assert.equal(Team.get(Num.int32(0x7fffff02)), Team.crux)
	end,

	["loading Team leaves Mathf.rand where it was"] = function()
		-- Team is loaded by now; drawing from a seed gives the seed's sequence, with no team's draws in it.
		Mathf.rand:setSeed(8)
		local first = Mathf.random()
		Mathf.rand:setSeed(8)
		assert.equal(Mathf.random(), first)
		-- The placeholders skip three draws, then draw three a team: team 7's hue is the fourth draw times 360.
		Mathf.rand:setSeed(8)
		for _ = 1, 3 do
			Mathf.random()
		end
		local h = Num.f32(360 * Mathf.random())
		local hsv = Team.all[8].color:toHsv({ 0, 0, 0 })
		assert.near(hsv[1], h, 1e-3, "team 7's hue")
	end,

	["setPalette(color) shades it and clears hasPalette; the three-color form sets it"] = function()
		local t = Team.all[100]
		local c = t.color:cpy()
		t:setPalette(c)
		assert.equal(t.hasPalette, false)
		assert.truthy(t.palette[2]:equals(c:cpy():mul(Num.f32(0.75))), "palette[1] is 0.75 of the color")
		assert.truthy(t.palette[3]:equals(c:cpy():mul(Num.f32(0.5))), "palette[2] is half the color")
		assert.equal(t.palettei[1], c:rgba())
		local a, b = Team.crux.color, Team.malis.color
		t:setPalette(a, b, a)
		assert.equal(t.hasPalette, true)
		assert.truthy(t.color:equals(a), "color is pal1")
		assert.equal(t.palettei[2], b:rgba())
		-- Put the placeholder back as Java made it.
		t:setPalette(c)
	end,

	["compareTo orders by id, and toString is the name"] = function()
		assert.equal(Team.crux:compareTo(Team.sharded), 1)
		assert.equal(Team.sharded:compareTo(Team.crux), -1)
		assert.equal(Team.crux:compareTo(Team.crux), 0)
		assert.equal(Obj.compareTo(Team.derelict, Team.blue), -1)
		assert.equal(Obj.toString(Team.malis), "malis")
		assert.equal(tostring(Team.all[201]), "team#200")
	end,

	["sense gives the id and the color's double bits, senseObject the name"] = function()
		assert.equal(Team.crux:sense(LAccess.id), 2)
		assert.equal(Team.crux:sense(LAccess.color), Team.crux.color:toDoubleBits())
		local nan = Team.crux:sense(LAccess.x)
		assert.truthy(nan ~= nan, "NaN for any other sensor")
		assert.equal(Team.crux:senseObject(LAccess.name), "crux")
		assert.equal(Team.crux:senseObject(LAccess.id), Senseable.noSensed)
		assert.equal(Team.crux:senseContent(nil), 0)
	end,

	["isAI follows waves, attack mode, the default team and PvP"] = function()
		withState(function(state)
			assert.equal(Team.crux:isAI(), false)
			state.rules.waves = true
			assert.equal(Team.crux:isAI(), true)
			assert.equal(Team.sharded:isAI(), false)
			state.rules.pvp = true
			assert.equal(Team.crux:isAI(), false)
			state.rules.pvp = false
			state.rules.waves = false
			state.rules.attackMode = true
			assert.equal(Team.malis:isAI(), true)
			state.rules.defaultTeam = Team.malis
			assert.equal(Team.malis:isAI(), false)
			assert.equal(Team.sharded:isAI(), true)
		end)
	end,

	["Rules' default and wave teams are sharded and crux"] = function()
		local rules = Rules.new()
		assert.equal(rules.defaultTeam, Team.sharded)
		assert.equal(rules.waveTeam, Team.crux)
	end,

	["data, core, active, isAlive and cores read the teams, and the rest errors not yet ported"] = function()
		withState(function()
			assert.truthy(Team.crux:data() ~= nil)
			assert.equal(Team.crux:core(), nil, "no cores yet")
			assert.equal(Team.crux:active(), false)
			assert.equal(Team.crux:isAlive(), false)
			assert.equal(Team.crux:cores().size, 0)
			assert.errors(function()
				Team.crux:coloredName()
			end, "not yet ported")
		end)
	end,

	["rules, items and factory activation read the state"] = function()
		withState(function()
			local state = (require :: any)("../../../src/core/Vars").state
			-- rules() is the team's own TeamRule, made on demand and shared.
			local rule = Team.crux:rules()
			assert.truthy(rawequal(rule, state.rules.teams:get(Team.crux)))
			assert.equal(rule.protectCores, true)
			assert.equal(Team.derelict:rules().protectCores, false, "derelict's rule starts unprotected")

			-- With no core, items() is the shared empty module; with one, its module.
			local ItemModule = (require :: any)("../../../src/core/world/modules/ItemModule")
			assert.truthy(rawequal(Team.crux:items(), ItemModule.empty))
			local held = { team = Team.crux, items = { marker = true } }
			state.teams:get(Team.crux).cores:add(held)
			assert.truthy(rawequal(Team.crux:items(), held.items))

			-- Factories activate once the tick reaches the global plus per-team delay.
			state.rules.unitFactoryActivationDelay = 10
			rule.unitFactoryActivationDelay = 5
			state.tick = 14
			assert.equal(Team.crux:activateUnitFactories(), false)
			state.tick = 15
			assert.equal(Team.crux:activateUnitFactories(), true, "at the delay, not past it")
		end)
	end,
}
