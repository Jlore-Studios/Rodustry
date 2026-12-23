--!strict
-- Rodustry: original file (GPL-3.0).
-- What a building shows a player, against Java's: its name and its cursor, a construction site's too
-- (tools/extract/VectorsWorldMaps.java writes data/upstream/vectors/world-shown.json). And what Java's headless run can't
-- show: tapping a site, where its table goes, and a hosted game's health updates.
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
		local viewer: any
		Vars.player = {
			team = function()
				return viewer
			end,
		}
		local emoji = Team.crux.emoji
		Team.crux.emoji = "(crux)"
		local ok, err = pcall(function()
			assert.truthy(#java >= 36, "Java's rows")
			for _, row in java do
				local block, team = Vars.content:block(row[1]), Team.all[row[2] + 1]
				viewer = Team.all[row[3] + 1]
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

	["tapping a site has a builder build it"] = function()
		start()
		local builder, plans = true, {} :: { any }
		local input = { buildWasAutoPaused = true, isBuilding = false }
		Vars.control = { input = input }
		Vars.player = {
			isBuilder = function()
				return builder
			end,
			unit = function()
				return {
					addBuild = function(_, plan: any, tail: boolean)
						table.insert(plans, { plan, tail })
					end,
				}
			end,
		}
		local sorter = Vars.content:block("sorter")
		local building = site(sorter, Team.sharded)
		building.rotation = 2
		building.lastConfig = Vars.content:item("lead")

		builder = false
		building:tapped()
		assert.equal(#plans, 0, "no builder")
		assert.equal(input.isBuilding, false)

		builder = true
		building:tapped()
		assert.equal(#plans, 1)
		local plan, tail = plans[1][1], plans[1][2]
		assert.equal({ plan.x, plan.y, plan.rotation, plan.breaking, tail }, { 3, 3, 2, false, false })
		assert.equal(plan.block, sorter)
		assert.equal(plan.config, building.lastConfig)
		assert.equal(input.isBuilding, true, "building was paused by itself, so it goes on")

		input.buildWasAutoPaused, input.isBuilding = false, false
		building:tapped()
		assert.equal(#plans, 2)
		assert.equal(input.isBuilding, false, "the player paused it")

		building.current = Vars.content:block("air")
		building:tapped()
		assert.equal(#plans, 2, "air can't be placed")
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
