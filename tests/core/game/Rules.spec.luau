--!strict
-- Rodustry: original file (GPL-3.0).
-- Rules, Gamemode, Difficulty, CampaignRules, GameStats and CampaignStats (src/core/game/) against Java
-- (data/upstream/vectors/game-rules.json, by tools/extract/VectorsGame.java): every field and its default, what each
-- mode and difficulty changes, and the multiplier methods over random rules.
local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local Attribute = require("../../../src/core/world/meta/Attribute")
local CampaignRules = require("../../../src/core/game/CampaignRules")
local CampaignStats = require("../../../src/core/game/CampaignStats")
local Difficulty = require("../../../src/core/game/Difficulty")
local Groups = require("../../../src/core/gen/Groups") :: any
local GameState = require("../../../src/core/core/GameState")
local GameStats = require("../../../src/core/game/GameStats")
local Gamemode = require("../../../src/core/game/Gamemode")
local Items = require("../../../src/core/content/Items")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local Planets = require("../../../src/core/content/Planets")
local MapObjectives = require("../../../src/core/game/MapObjectives")
local Rules = require("../../../src/core/game/Rules")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

local null = {}
local vectors = json.decode(fs.readFile("data/upstream/vectors/game-rules.json"), { null = null })

local MISSING = "<missing>"

-- Whether a value is what Java's vector says, by the Java type of its field (VectorsGame.enc).
local function matches(fieldType: string, got: any, want: any): boolean
	if want == null then
		return got == nil
	elseif fieldType == "float" then
		return calls.same(got, calls.float(want))
	elseif fieldType == "Color" then
		return calls.same(got.r, calls.float(want[1]))
			and calls.same(got.g, calls.float(want[2]))
			and calls.same(got.b, calls.float(want[3]))
			and calls.same(got.a, calls.float(want[4]))
	elseif fieldType == "Team" then
		return got.id == want
	elseif fieldType == "Attributes" then
		for i, bits in want do
			if not calls.same(got:get(Attribute.all[i]), calls.float(bits)) then
				return false
			end
		end
		return #want == #Attribute.all
	elseif fieldType == "Seq" then
		if got.size ~= #want then
			return false
		end
		for i, item in want do
			local stack = got:get(i - 1)
			if stack.item.name ~= item[1] or stack.amount ~= item[2] then
				return false
			end
		end
		return true
	elseif fieldType == "ObjectSet" or fieldType == "ObjectIntMap" or fieldType == "StringMap" then
		return got.size == want.size
	elseif fieldType == "Planet" or fieldType == "Difficulty" then
		return got.name == want
	elseif fieldType == "MapObjectives" then
		return getmetatable(got) == MapObjectives and got.all.size == 0
	elseif fieldType == "TeamRules" then
		return getmetatable(got) == Rules.TeamRules
	elseif fieldType == "long" then
		return got == 0 and want == "0000000000000000"
	end
	return got == want
end

-- The fields that differ from Java's defaults, but for the changed ones, which must hold what Java's changed to.
local function differences(fields: { any }, object: any, changed: { [string]: any }?): { string }
	local wrong, known = {}, {}
	for _, field in fields do
		known[field.name] = true
		local want = field.value
		if changed ~= nil and (changed :: any)[field.name] ~= nil then
			want = (changed :: any)[field.name]
		end
		if not matches(field.type, object[field.name], want) then
			table.insert(wrong, field.name)
		end
	end
	for name in object do
		if not known[name] then
			table.insert(wrong, `{name} {MISSING}`)
		end
	end
	return wrong
end

-- Runs fn in a game with the items and planets made, then puts the old state back.
local function withContent(fn: () -> ())
	local state, content = Vars.state, Vars.content
	Vars.init()
	Vars.content:createBaseContent()
	Vars.state = GameState.new()
	local ok, err = pcall(fn)
	Vars.state, Vars.content = state, content
	if not ok then
		error(err, 0)
	end
end

local function set(object: any, fields: { [string]: any })
	for name, value in fields do
		object[name] = if type(value) == "number" then calls.float(value) else value
	end
end

return {
	["every field of Rules starts at Java's default"] = function()
		withContent(function()
			assert.none(differences(vectors.rules, Rules.new(), nil), "Rules' fields")
			assert.equal(#vectors.rules, 118, "how many fields Java's has")
		end)
	end,

	["with no content made, the loadout's item and the planet are nil, as Java's are"] = function()
		local items, planets = Rules.holders.Items, Rules.holders.Planets
		assert.truthy(rawequal(items, Items), "Items fills its holder")
		assert.truthy(rawequal(planets, Planets), "Planets fills its holder")
		Rules.holders.Items, Rules.holders.Planets = {}, {}
		local ok, rules = pcall(Rules.new)
		Rules.holders.Items, Rules.holders.Planets = items, planets
		assert.truthy(ok)
		assert.equal((rules :: any).planet, nil)
		assert.equal((rules :: any).loadout.size, 1)
		assert.equal((rules :: any).loadout:first().item, nil)
		assert.equal((rules :: any).loadout:first().amount, 100)
	end,

	["TeamRule's defaults are Java's, and derelict's start unprotected"] = function()
		assert.none(differences(vectors.teamRule, Rules.TeamRule.new()), "TeamRule's fields")
		assert.none(differences(vectors.teamRule, Rules.TeamRule.new(Team.crux)), "crux's TeamRule")
		assert.none(
			differences(vectors.teamRule, Rules.TeamRule.new(Team.derelict), vectors.derelictRule),
			"derelict's TeamRule"
		)
		local rules = Rules.new()
		assert.truthy(rawequal(rules.teams:get(Team.blue), rules.teams:get(Team.blue)), "a team's rule is kept")
	end,

	["the multiplier methods and mode match Java's over random rules"] = function()
		local wrong = {}
		for i, case in vectors.methods do
			local rules: any = Rules.new()
			local team = Team.all[case.team + 1]
			set(rules, case.rules)
			set(rules.teams:get(team), case.teamRule)
			for name, want in case.results do
				if name == "mode" then
					if rules:mode().name ~= want then
						table.insert(wrong, `case {i}: mode`)
					end
				else
					local got = rules[name](rules, team)
					if not (if type(want) == "boolean" then got == want else calls.same(got, calls.float(want))) then
						table.insert(wrong, `case {i}: {name}`)
					end
				end
			end
		end
		assert.none(wrong, "rules methods that differ from Java's")
		assert.equal(#vectors.methods, 60)
	end,

	["hasEnv and the bans read their fields"] = function()
		local rules = Rules.new()
		assert.equal(rules:hasEnv(1), true)
		assert.equal(rules:hasEnv(2), false)
		local block, unit = {}, {}
		assert.equal(rules:isBanned(block), false)
		rules.bannedBlocks:add(block)
		assert.equal(rules:isBanned(block), true)
		rules.blockWhitelist = true
		assert.equal(rules:isBanned(block), false)
		assert.equal(rules:isBanned({}), true)
		assert.equal(rules:isBannedUnitType(unit), false)
		rules.unitWhitelist = true
		assert.equal(rules:isBannedUnitType(unit), true)
	end,

	["retainContentFields takes the map's spawns and weather, and lists with patched content"] = function()
		local function content(patched: boolean): any
			return {
				isPatchContent = function()
					return patched
				end,
			}
		end
		local function source(patched: boolean): Rules.Rules
			local rules = Rules.new()
			rules.bannedBlocks = ObjectSet.with(content(false), content(patched))
			rules.bannedUnits = ObjectSet.with(content(patched))
			rules.loadout = Seq.with({ item = content(patched), amount = 1 })
			return rules
		end
		local rules, plain, patched = Rules.new(), source(false), source(true)
		local blocks, units, loadout = rules.bannedBlocks, rules.bannedUnits, Seq.new()
		rules.loadout = loadout
		rules:retainContentFields(plain)
		assert.truthy(rawequal(rules.spawns, plain.spawns))
		assert.truthy(rawequal(rules.weather, plain.weather))
		assert.truthy(rawequal(rules.bannedBlocks, blocks))
		assert.truthy(rawequal(rules.bannedUnits, units))
		assert.truthy(rawequal(rules.loadout, loadout))
		rules:retainContentFields(patched)
		assert.truthy(rawequal(rules.bannedBlocks, patched.bannedBlocks))
		assert.truthy(rawequal(rules.bannedUnits, patched.bannedUnits))
		assert.truthy(rawequal(rules.loadout, patched.loadout))
	end,

	["each game mode sets what Java's does, and fits the maps Java's does"] = function()
		withContent(function()
			assert.equal(#Gamemode.all, #vectors.modes)
			for i, want in vectors.modes do
				local mode = Gamemode.all[i]
				assert.equal(mode.name, want.name)
				assert.equal(mode.ordinal, i - 1)
				assert.equal(mode.hidden, want.hidden)
				assert.truthy(rawequal((Gamemode :: any)[want.name], mode))
				local rules = Rules.new()
				Vars.state.rules = rules
				assert.truthy(rawequal(mode:apply(rules), rules), "apply returns the rules")
				assert.none(differences(vectors.rules, rules, want.changed), `{want.name}'s rules`)
				assert.none(
					differences(vectors.teamRule, rules.teams:get(rules.waveTeam), want.waveTeam),
					`{want.name}'s wave team`
				)
				assert.equal(rules:mode().name, want.mode)
				for _, case in want.valid do
					local map = { spawns = case[1], teams = { size = case[2] } }
					assert.equal(mode:valid(map), case[3], `{want.name} on {case[1]} spawns, {case[2]} teams`)
				end
			end
		end)
	end,

	["the difficulties and their percentages are Java's"] = function()
		assert.equal(#Difficulty.all, #vectors.difficulties)
		for i, want in vectors.difficulties do
			local d: any = Difficulty.all[i]
			assert.equal(d.name, want.name)
			assert.equal(d.ordinal, i - 1)
			assert.truthy(rawequal((Difficulty :: any)[want.name], d))
			for _, field in { "enemyHealthMultiplier", "enemySpawnMultiplier", "waveTimeMultiplier" } do
				assert.truthy(calls.same(d[field], calls.float(want[field])), `{want.name}.{field}`)
			end
		end
		for _, case in vectors.percentStats do
			assert.equal(Difficulty.percentStat(calls.float(case[1])), case[2])
			assert.equal(Difficulty.percentStatNeg(calls.float(case[1])), case[3])
		end
	end,

	["CampaignRules lays its rules over a sector's as Java's does"] = function()
		withContent(function()
			assert.none(differences(vectors.campaignRules, CampaignRules.new()), "CampaignRules' fields")
			for i, case in vectors.campaign do
				local campaign: any = CampaignRules.new()
				for name, value in case.rules do
					campaign[name] = if name == "difficulty" then (Difficulty :: any)[value] else value
				end
				local rules = Rules.new()
				rules.attackMode = case.attackMode
				rules.teams:get(rules.waveTeam).rtsAi = case.rtsAi
				local planet = Planets[case.planet]
				assert.equal(planet.showRtsAIRule, case.showRtsAIRule)
				campaign:apply(planet, rules)
				local changed = table.clone(case.changed)
				if changed.attackMode == nil then
					changed.attackMode = case.attackMode
				end
				local waveTeam = table.clone(case.waveTeam)
				if waveTeam.rtsAi == nil then
					waveTeam.rtsAi = case.rtsAi
				end
				if waveTeam.rtsMaxSquad == nil then
					waveTeam.rtsMaxSquad = 50
				end
				assert.none(differences(vectors.rules, rules, changed), `case {i}'s rules`)
				assert.none(
					differences(vectors.teamRule, rules.teams:get(rules.waveTeam), waveTeam),
					`case {i}'s wave team`
				)
			end
		end)
	end,

	["turning the RTS AI on or off in a running game resets the wave team's units"] = function()
		local old, group = Vars.state, Groups.unit
		Vars.state = GameState.new()
		local rules = Rules.new()
		rules.attackMode = true
		local reset = {}
		local function unit(name: string, team: any, player: boolean): any
			return {
				team = team,
				isPlayer = function(): boolean
					return player
				end,
				resetController = function()
					table.insert(reset, name)
				end,
			}
		end
		Groups.unit = Seq.with(
			unit("first", rules.waveTeam, false),
			unit("player", rules.waveTeam, true),
			unit("other", rules.defaultTeam, false),
			unit("last", rules.waveTeam, false)
		)
		local campaign = CampaignRules.new()
		campaign.rtsAI = true
		local planet = { showRtsAIRule = true }
		local ok, err = pcall(function()
			campaign:apply(planet, rules)
			assert.equal(reset, {}, "in no game")
			Vars.state.state = GameState.State.playing
			campaign:apply(planet, rules)
			assert.equal(reset, {}, "on already")
			campaign.rtsAI = false
			campaign:apply(planet, rules)
			assert.equal(reset, { "first", "last" })
		end)
		Vars.state, Groups.unit = old, group
		if not ok then
			error(err, 0)
		end
	end,

	["GameStats and CampaignStats start empty, and count by block"] = function()
		assert.none(differences(vectors.gameStats, GameStats.new()), "GameStats' fields")
		assert.none(differences(vectors.campaignStats, CampaignStats.new()), "CampaignStats' fields")
		local stats, block = GameStats.new(), {}
		assert.equal(stats:getPlaced(block), 0)
		assert.equal(stats:getDestroyed(block), 0)
		stats.placedBlockCount:increment(block, 3)
		stats.destroyedBlockCount:increment(block, 2)
		assert.equal(stats:getPlaced(block), 3)
		assert.equal(stats:getDestroyed(block), 2)
	end,

	["GameState's boss and hasSpawns read the teams and the rules"] = function()
		local old = Vars.state
		Vars.state = GameState.new()
		local ok, err = pcall(function()
			local state = Vars.state
			assert.equal(state:boss(), nil)
			local boss = {}
			state.teams.bosses:add(boss)
			assert.truthy(rawequal(state:boss(), boss))

			assert.equal(state:hasSpawns(), false)
			state.rules.spawns:add({})
			assert.equal(state:hasSpawns(), false, "no waves")
			state.rules.waves = true
			assert.equal(state:hasSpawns(), true)
			state.rules.spawns:clear()
			assert.equal(state:hasSpawns(), false)
			state.teams:get(Team.crux).cores:add({ team = Team.crux })
			assert.equal(state:hasSpawns(), false, "a core, but no attack mode")
			state.rules.attackMode = true
			assert.equal(state:hasSpawns(), true)
		end)
		Vars.state = old
		if not ok then
			error(err, 0)
		end
	end,

	["copy is every rule again, in objects of its own"] = function()
		-- JsonIO.spec.luau holds the text a copy goes through to Java's.
		local rules = Rules.new()
		rules.waves = true
		rules.dragMultiplier = 0.5
		rules.teams:get(Team.crux).infiniteResources = true
		rules.attributes:set(Attribute.heat, 2)
		local copy = rules:copy()
		assert.truthy(copy.waves)
		assert.equal(copy.dragMultiplier, 0.5)
		assert.truthy(copy.teams:get(Team.crux).infiniteResources)
		assert.equal(copy.attributes:get(Attribute.heat), 2)
		copy.teams:get(Team.crux).infiniteResources = false
		copy.attributes:set(Attribute.heat, 3)
		assert.truthy(rules.teams:get(Team.crux).infiniteResources)
		assert.equal(rules.attributes:get(Attribute.heat), 2)
	end,
}
