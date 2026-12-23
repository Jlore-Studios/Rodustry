--!strict
-- Rodustry: original file (GPL-3.0).
-- The tech tree's objectives (src/core/game/Objectives.luau) against Java (data/upstream/vectors/game-objectives.json,
-- by tools/extract/VectorsGame.java): when each is met and how it shows, over the base game's tree.
local assert = require("../../assert")
local gameobjects = require("../../gameobjects")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local Objectives = require("../../../src/core/game/Objectives") :: any
local Planets = require("../../../src/core/content/Planets") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars") :: any

local cases = gameobjects.load("objectives").tree
local null = gameobjects.null

local function withContent(fn: () -> ())
	local state, content, bundle = Vars.state, Vars.content, Core.bundle
	Vars.init()
	Vars.content:createBaseContent()
	Core.bundle = gameobjects.bundle()
	local ok, err = pcall(fn)
	Vars.state, Vars.content, Core.bundle = state, content, bundle
	if not ok then
		error(err, 0)
	end
end

local function find(written: any): any
	return Vars.content:getByName((ContentType :: any)[written[1]], written[2])
end

return {
	["Research and Produce are met and shown as Java's are"] = function()
		withContent(function()
			local count = 0
			for i, case in cases do
				if case.content == nil then
					continue
				end
				count += 1
				local content = find(case.content)
				local at = `{i}, {content.name}`
				local node = content.techNode
				local parent = if node == nil or node.parent == nil then nil else node.parent.content
				assert.equal(parent and parent.name, if case.parent == null then nil else case.parent[2], at)
				content.alwaysUnlocked = case.unlocked
				if parent ~= nil then
					parent.alwaysUnlocked = case.parentUnlocked
				end
				for name, want in { Research = case.research, Produce = case.produce } do
					local objective = Objectives[name].new(content)
					assert.equal(
						{ objective:complete(), objective:display(), objective:toString() },
						want,
						`{at}: {name}`
					)
				end
			end
			assert.equal(count, 16)
		end)
	end,

	["the sector objectives show as Java's do"] = function()
		withContent(function()
			local preset, planet = Vars.content:getByName(ContentType.sector, "groundZero"), Planets.erekir
			for _, case in cases do
				if case.sector ~= nil then
					local objective = Objectives[case.sector].new(if case.sector == "OnPlanet" then planet else preset)
					assert.equal(objective:display(), case.display)
					assert.equal(objective:toString(), case.string)
				end
			end
		end)
	end,

	["a sector is complete once it is saved, captured and held"] = function()
		local function sector(save: any, captured: boolean, base: boolean): any
			return {
				save = save,
				isCaptured = function(): boolean
					return captured
				end,
				hasBase = function(): boolean
					return base
				end,
			}
		end
		local SectorComplete, OnSector, OnPlanet = Objectives.SectorComplete, Objectives.OnSector, Objectives.OnPlanet
		assert.equal(SectorComplete.new({ sector = sector({}, true, true) }):complete(), true)
		assert.equal(SectorComplete.new({ sector = sector(nil, true, true) }):complete(), false)
		assert.equal(SectorComplete.new({ sector = sector({}, false, true) }):complete(), false)
		assert.equal(SectorComplete.new({ sector = sector({}, true, false) }):complete(), false)
		assert.equal(OnSector.new({ sector = sector(nil, false, true) }):complete(), true)
		assert.equal(OnSector.new({ sector = sector({}, true, false) }):complete(), false)
		local none, held = sector(nil, false, false), sector(nil, false, true)
		assert.equal(OnPlanet.new({ sectors = Seq.with(none, held) }):complete(), true)
		assert.equal(OnPlanet.new({ sectors = Seq.with(none) }):complete(), false)
	end,
}
