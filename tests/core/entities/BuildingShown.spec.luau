--!strict
-- Rodustry: original file (GPL-3.0).
-- What a building shows a player, against Java's: its name and its cursor, a construction site's too
-- (tools/extract/VectorsWorldMaps.java writes data/upstream/vectors/world-shown.json). And what Java's headless run can't
-- show: where its table goes, and a hosted game's health updates.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")

local Align = require("../../../src/core/arc/util/Align")
local ConstructBlock: any = require("../../../src/core/world/blocks/ConstructBlock")
local Core: any = require("../../../src/core/arc/Core")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Rules: any = require("../../../src/core/game/Rules")
local Team: any = require("../../../src/core/game/Team")
local UI: any = require("../../../src/core/core/UI")
local Vars: any = require("../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/world-shown.json"))

local function start()
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	Vars.initWorld()
	Vars.content:init()
	Vars.state.rules = Rules.new()
	Vars.world:resize(8, 8)
	Vars.world.tiles:fill()
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.bundle:getProperties():put("block.derelict", "Derelict")
	Core.bundle:getProperties():put("block.constructing", "{0} [under construction]")
end

local function site(block: any, team: any): any
	local tile = Vars.world:tile(3, 3)
	tile:setBlock(ConstructBlock.get(1), team, 0)
	tile.build.current = block
	return tile.build
end

return keep({ Core, Vars }, {
	["names and cursors are Java's"] = function()
		start()
		-- The entities lane's Player keeps its team in a field.
		Vars.player = { team = nil :: any }
		local emoji = Team.crux.emoji
		Team.crux.emoji = "(crux)"
		local ok, err = pcall(function()
			assert.truthy(#java.buildings == 36, "Java's rows")
			for _, row in java.buildings do
				local block, team = Vars.content:block(row[1]), Team.all[row[2] + 1]
				local viewer = Team.all[row[3] + 1]
				Vars.player.team = viewer
				local tile = Vars.world:tile(3, 3)
				tile:setBlock(block, team, 0)
				local found = { tile.build:getDisplayName(), block:getDisplayName(tile), tile.build:getCursor().name }
				local building = site(block, team)
				table.insert(found, building:getDisplayName())
				table.insert(found, building:getCursor().name)
				assert.equal(
					found,
					{ row[4], row[5], row[6], row[7], row[8] },
					`{row[1]} of {team.name} to {viewer.name}`
				)
			end
		end)
		Team.crux.emoji = emoji
		if not ok then
			error(err, 0)
		end
	end,

	["a time is written as Java's"] = function()
		assert.truthy(#java.times > 20, "Java's times")
		for _, row in java.times do
			assert.equal(UI.formatTime(row[1]), row[2], tostring(row[1]))
		end
	end,

	["its table goes under it"] = function()
		start()
		local at: any
		Core.input = {
			mouseScreen = function(_, x: number, y: number)
				return { x = x * 2, y = y * 3 }
			end,
		}
		Core.scene = { marginLeft = 5, marginBottom = 7 }
		local tile = Vars.world:tile(3, 3)
		tile:setBlock(Vars.content:block("graphite-press"), Team.sharded, 0)
		tile.build:updateTableAlign({
			setPosition = function(_, x: number, y: number, align: number)
				at = { x, y, align }
			end,
		})
		-- Two tiles wide, it is centered on (28, 28), and its lower edge is at 20.
		assert.equal(at, { 28 * 2 - 5, 19 * 3 - 7, Align.top })
	end,

	["a server queues each changed health"] = function()
		start()
		local queued = {} :: { any }
		Vars.netServer = {
			buildHealthUpdate = function(_, build: any)
				table.insert(queued, build)
			end,
		}
		local tile = Vars.world:tile(3, 3)
		tile:setBlock(Vars.content:block("copper-wall"), Team.sharded, 0)
		tile.build:damage(1)
		assert.equal(#queued, 0, "not hosting")
		Vars.net = {
			server = function()
				return true
			end,
			client = function()
				return false
			end,
		}
		tile.build:damage(1)
		assert.equal(#queued, 1)
		assert.equal(queued[1], tile.build)
	end,
})
