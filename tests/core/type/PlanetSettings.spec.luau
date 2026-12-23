--!strict
-- Rodustry: original file (GPL-3.0).
-- What planets and their sectors keep in the settings (src/core/type/{Planet,Sector}.luau) against Java's: campaign rules
-- and stats, the last sector and each sector's info, step by step, and the rules a planet gives a game, from
-- data/upstream/vectors/liquids-control.json (tools/extract/VectorsLiquidsControl.java says what each step is).
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Attribute: any = require("../../../src/core/world/meta/Attribute")
local Blocks: any = require("../../../src/core/content/Blocks")
local CampaignStats = require("../../../src/core/game/CampaignStats") :: any
local CampaignRules = require("../../../src/core/game/CampaignRules") :: any
local ContentType: any = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local Difficulty: any = require("../../../src/core/game/Difficulty")
local I18NBundle: any = require("../../../src/core/arc/util/I18NBundle")
local JsonIO: any = require("../../../src/core/io/JsonIO")
local Liquids: any = require("../../../src/core/content/Liquids")
local Log = require("../../../src/core/arc/util/Log")
local Num = require("../../../src/core/java/Num")
local ObjectMap: any = require("../../../src/core/arc/struct/ObjectMap")
local Rules = require("../../../src/core/game/Rules") :: any
local Settings = require("../../../src/core/arc/Settings") :: any
local Team = require("../../../src/core/game/Team") :: any
local Vars: any = require("../../../src/core/Vars")

local NULL = "null"
local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-control.json"), { null = NULL })
local float = Num.intBitsToFloat

local function planet(name: string): any
	return Vars.content:getByName(ContentType.planet, name)
end

-- A game's content, with settings that hold nothing. What it logs is returned.
local function game(settings: any?): { string }
	Core.settings = settings or Settings.new()
	Core.settings:setJson(JsonIO.json)
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	local logged = {}
	Log.logger = function(_: any, text: string)
		table.insert(logged, text)
	end
	return logged
end

local does: { [string]: (p: any, s: any, arg: any, result: any) -> () } = {
	rules = function(p, _, arg, changed)
		local r = CampaignRules.new()
		p.campaignRules = r
		r.difficulty = Difficulty[arg[1]]
		r.fog, r.rtsAI, r.clearSectorOnLose, r.pauseDisabled = arg[2], arg[3], arg[4], arg[5]
		p:saveRules()
		if changed == true then
			r.fog = not r.fog
			r.hideSpawns = true
		end
	end,
	loadRules = function(p)
		p:loadRules()
	end,
	stats = function(p, _, arg, saved)
		local stats = p:getStats()
		if arg == NULL then
			assert.equal(stats, nil)
			return
		end
		stats.buildingsBuilt:increment(Vars.content:block(arg[1]))
		stats.unitsProduced:increment(Vars.content:unit(arg[2]), 0, 2)
		stats.sectorsLost += 1
		stats.wavesLasted += 3
		if saved == true then
			p:saveStats()
		end
	end,
	loadStats = function(p)
		p:loadStats()
	end,
	clearStats = function(p)
		p:clearStats()
	end,
	parent = function(p, _, arg)
		p.statParent = if arg == NULL then nil else planet(arg)
	end,
	last = function(p, s)
		p:setLastSector(s)
	end,
	start = function(p, _, arg)
		p.startSector = arg
	end,
	getLast = function() end,
	info = function(_, s, arg, saved)
		local info = s.info
		info.items:add(Vars.content:item(arg[1]), arg[2])
		info.wave, info.hasCore = arg[3], arg[4]
		info.name = if arg[5] == NULL then nil else arg[5]
		info.waveSpacing = float(arg[6])
		info.bestCoreType = Vars.content:block(arg[7])
		info.resources:add(Vars.content:getByName(ContentType[arg[8]], arg[9]))
		info.origin = if arg[10] == NULL then nil else planet("serpulo").sectors:get(arg[10])
		if saved == true then
			s:saveInfo()
		end
	end,
	loadInfo = function(_, s)
		s:loadInfo()
	end,
	clearInfo = function(_, s)
		s:clearInfo()
	end,
	junk = function(p, s)
		local bytes = buffer.create(3)
		for i = 0, 2 do
			buffer.writeu8(bytes, i, i + 1)
		end
		Core.settings:put(`{p.name}-s-{s.id}-info`, bytes)
	end,
}

local function text(value: any): string
	return if value == nil then NULL else JsonIO.write(value)
end

-- A text of JSON with each innermost map's entries in order, as the recorder writes them: a map of blocks has them in the
-- order of the blocks' identity hashes.
local function inOrder(s: string): string
	return (
		string.gsub(s, "{([^{}]*)}", function(entries: string): string
			local list = string.split(entries, ",")
			table.sort(list)
			return "{" .. table.concat(list, ",") .. "}"
		end)
	)
end

return keep({ Core, Vars, Log }, {
	["planets and sectors keep in the settings what Java's do"] = function()
		game()
		for i, step in java.planets do
			local op = step[1]
			local p = planet(step[2])
			local s = if step[3] == NULL then nil else p.sectors:get(step[3])
			does[op](p, s, step[4], step[5])
			local at = `step {i}, {op}`
			assert.equal(text(p.campaignRules), step[6], `{at}: rules`)
			assert.equal(inOrder(text(p:getStats())), step[7], `{at}: stats`)
			local last = p:getLastSector()
			assert.equal(if last == nil then NULL else last.id, step[8], `{at}: the last sector`)
			assert.equal(if s == nil then NULL else text(s.info), step[9], `{at}: info`)
		end
	end,

	["a planet gives a game its rules as Java's does"] = function()
		game()
		for i, case in java.rules do
			local p = planet(case[1])
			local r = CampaignRules.new()
			p.campaignRules = r
			r.difficulty = Difficulty[case[2]]
			r.fog, r.hideSpawns, r.randomWaveAI, r.rtsAI, r.pauseDisabled = case[3], case[4], case[5], case[6], case[7]
			local rules = Rules.new()
			rules.attackMode = case[8]
			rules.attributes:set(Attribute.heat, 3)
			if case[13] then
				rules.waveTeam = Team.blue
				for _, name in { "placeRangeCheck", "hideSpawns", "derelictRepair", "staticFog", "lighting" } do
					rules[name] = not rules[name]
				end
			end
			p:applyRules(rules, case[9])
			assert.equal(JsonIO.write(rules), case[10], `case {i}`)
			assert.equal(rules.env, case[11], `case {i}: env`)
			assert.equal(rules.planet == p, case[12], `case {i}: planet`)
		end
	end,

	["a sector's threat reads as Java's does"] = function()
		game()
		Core.bundle = I18NBundle.createEmptyBundle()
		local texts = ObjectMap.new()
		for i, name in { "low", "medium", "high", "extreme", "eradication", "unreasonable" } do
			texts:put("threat." .. name, string.sub("abcdef", i, i))
		end
		Core.bundle:setProperties(texts)
		local s = planet("serpulo").sectors:get(20)
		local preset = Vars.content:getByName(ContentType.sector, "groundZero")
		for i, case in java.threats do
			s.threat, preset.difficulty = float(case[1]), float(case[2])
			s.preset = if preset.difficulty < 0 then nil else preset
			assert.equal(s:displayThreat(), case[3], `case {i}`)
		end
	end,

	["a custom game on serpulo hides its spawns, and one on erekir doesn't"] = function()
		game()
		for name, hides in { serpulo = true, erekir = false } do
			local rules = Rules.new()
			rules.hideSpawns = not hides
			planet(name):applyRules(rules, true)
			assert.equal(rules.hideSpawns, hides, name)
		end
	end,

	["content that starts again finds what was kept"] = function()
		game()
		local p = planet("serpulo")
		p.campaignRules.fog = true
		p:saveRules()
		p:getStats().sectorsLost = 4
		p:saveStats()
		local s = p.sectors:get(7)
		s.info.wave = 31
		s.info.resources:add(Blocks.water)
		s:saveInfo()

		game(Core.settings)
		local again = planet("serpulo")
		assert.equal(again ~= p, true)
		assert.equal(again.campaignRules.fog, true)
		assert.equal(again:getStats().sectorsLost, 4)
		assert.equal(again.sectors:get(7).info.wave, 31)
		assert.equal(again.sectors:get(7).info.resources:toArray(), { Liquids.water })
		assert.equal(again.sectors:get(8).info.wave, 1)
	end,

	["stats are saved by the planet that has them, and info that is cleared isn't kept"] = function()
		game()
		local p, parent = planet("tantros"), planet("serpulo")
		p.statParent = parent
		p:getStats().sectorsLost = 6
		p:saveStats()
		parent.campaignStats = CampaignStats.new()
		parent:loadStats()
		assert.equal(p:getStats().sectorsLost, 6)

		local s = parent.sectors:get(4)
		s.info.wave = 12
		s:saveInfo()
		s:clearInfo()
		assert.equal(s.info.wave, 1)
		s:loadInfo()
		assert.equal(s.info.wave, 1)
	end,

	["info whose resources name content that is gone loads without it"] = function()
		game()
		local s = planet("serpulo").sectors:get(3)
		local json_ = Core.settings.json
		-- JsonIO reads the name of content that isn't there as nil, for the types that have no other to give.
		s.info.resources:add(Blocks.router)
		s.info.resources:add(nil)
		s.info.resources:add(Blocks.duo)
		local kept = s.info
		Core.settings.getJson = function(): any
			return kept
		end
		s:loadInfo()
		assert.equal(s.info.resources.size, 2)
		assert.equal(s.info.resources:toArray(), { Blocks.router, Blocks.duo })
		assert.equal(Core.settings.json, json_)
	end,
})
