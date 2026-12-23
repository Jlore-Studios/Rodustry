--!strict
-- Rodustry: original file (GPL-3.0).
-- BuildVisibility (src/core/world/meta/BuildVisibility.luau) against BuildVisibility.java: the static conditions with
-- no state, with a fresh game state, and in every case of data/upstream/vectors/buildvisibility.json, which
-- tools/extract/VectorsPower.java writes from Java.

local assert = require("../../../assert")
local keep = require("../../../keep")
local BlockIndexer = require("../../../../src/core/ai/BlockIndexer")
local BuildVisibility = require("../../../../src/core/world/meta/BuildVisibility")
local Blocks = require("../../../../src/core/content/Blocks")
local GameState = require("../../../../src/core/core/GameState")
local Planets = require("../../../../src/core/content/Planets")
local Vars = require("../../../../src/core/Vars")
local World = require("../../../../src/core/core/World")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")

-- Runs fn with a fresh game state, then puts the old one back.
local function withState(fn: (any) -> ())
	local old = Vars.state
	Vars.state = GameState.new()
	local ok, err = pcall(fn, Vars.state)
	Vars.state = old
	if not ok then
		error(err, 0)
	end
end

return keep({}, {
	["hidden and debugOnly never build, shown always does"] = function()
		assert.equal(BuildVisibility.hidden:visible(), false)
		assert.equal(BuildVisibility.debugOnly:visible(), false)
		assert.equal(BuildVisibility.shown:visible(), true)
	end,

	["sandboxOnly and notLegacyLaunchPadOnly build with no state"] = function()
		local old = Vars.state
		Vars.state = nil
		-- legacyLaunchPadOnly needs the loaded Blocks holder either way, so it stays out of this test: with no
		-- holder it is false, with a stand-in holder its unlocked() is missing.
		local ok, err = pcall(function()
			assert.equal(BuildVisibility.sandboxOnly:visible(), true)
			assert.equal(BuildVisibility.notLegacyLaunchPadOnly:visible(), true)
			assert.equal(BuildVisibility.lightingOnly:visible(), true)
			assert.equal(BuildVisibility.fogOnly:visible(), true)
		end)
		Vars.state = old
		if not ok then
			error(err, 0)
		end
	end,

	["the editor, campaign and fog conditions follow a fresh state"] = function()
		withState(function(state)
			assert.equal(BuildVisibility.editorOnly:visible(), false)
			assert.equal(BuildVisibility.campaignOnly:visible(), true)
			assert.equal(BuildVisibility.fogOnly:visible(), true)
			assert.equal(BuildVisibility.legacyLaunchPadOnly:visible(), false)
			assert.equal(BuildVisibility.notLegacyLaunchPadOnly:visible(), true)
			state.rules.editor = true
			assert.equal(BuildVisibility.editorOnly:visible(), true)
			assert.equal(BuildVisibility.worldProcessorOnly:visible(), true)
			assert.equal(BuildVisibility.fogOnly:visible(), true)
		end)
	end,

	["every condition is Java's in every case"] = function()
		local old = Vars.state
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		-- Whether a map has core zones: no, as in Java's run, then yes.
		local present = false
		Vars.indexer = {
			isBlockPresent = function(_self: any, block: any): boolean
				assert.equal(block, Blocks.coreZone)
				return present
			end,
		}
		local ok, err = pcall(function()
			withState(function(state)
				local count = 0
				local rules, campaign = state.rules, Planets.serpulo.campaignRules
				local sector = { planet = Planets.serpulo }
				for name, cases in json.decode(fs.readFile("data/upstream/vectors/buildvisibility.json")) do
					count += 1
					for i = 0, #cases - 1 do
						local function bit(n: number): boolean
							return bit32.btest(i, n)
						end
						state.state = if bit(1) then GameState.State.playing else GameState.State.menu
						rules.sector = if bit(2) then sector else nil
						campaign.legacyLaunchPads = bit(4)
						Blocks.advancedLaunchPad.unlocked = bit(8)
						rules.editor = bit(16)
						rules.infiniteResources = bit(32)
						rules.lighting = bit(64)
						rules.fog = bit(128)
						rules.allowEditWorldProcessors = bit(256)
						local want = string.sub(cases, i + 1, i + 1) == "1"
						assert.equal(BuildVisibility[name]:visible(), want, `{name}, case {i}`)
					end
				end
				assert.equal(count, 12)
				state.state = GameState.State.playing
				present = true
				assert.equal(BuildVisibility.coreZoneOnly:visible(), true)
			end)
		end)
		Vars.state = old
		Vars.indexer = nil
		if not ok then
			error(err, 0)
		end
	end,

	["coreZoneOnly asks the block indexer whether the map has a core zone"] = function()
		local old, oldWorld, oldIndexer = Vars.state, Vars.world, Vars.indexer
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local ok, err = pcall(function()
			withState(function(state)
				Vars.indexer = BlockIndexer.new()
				local world: any = World.new()
				Vars.world = world
				for _, zone in { false, true } do
					state.state = GameState.State.menu
					local tiles = world:resize(3, 3)
					world:beginMapLoad()
					tiles:fill()
					tiles:eachTile(function(tile: any)
						tile:setFloor(Blocks.stone:asFloor())
					end)
					if zone then
						tiles:getn(1, 1):setFloor(Blocks.coreZone:asFloor())
					end
					world:endMapLoad()
					assert.equal(BuildVisibility.coreZoneOnly:visible(), true, "in the menu")
					state.state = GameState.State.playing
					assert.equal(BuildVisibility.coreZoneOnly:visible(), zone)
				end
			end)
		end)
		Vars.state, Vars.world, Vars.indexer = old, oldWorld, oldIndexer
		if not ok then
			error(err, 0)
		end
	end,

	["coreZoneOnly errors without an indexer, and the Rules conditions read the new fields"] = function()
		withState(function()
			local indexer = Vars.indexer
			Vars.indexer = nil
			assert.errors(function()
				BuildVisibility.coreZoneOnly:visible()
			end, "Vars.indexer isn't set")
			Vars.indexer = indexer
			assert.equal(BuildVisibility.worldProcessorOnly:visible(), false)
			assert.equal(BuildVisibility.sandboxOnly:visible(), false)
			assert.equal(BuildVisibility.lightingOnly:visible(), true)
		end)
	end,
})
