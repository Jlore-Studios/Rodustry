--!strict
-- Rodustry: original file (GPL-3.0).
-- The small map's picture is painted by rows, in a flat loop over what nearly all tiles are (MinimapRenderer's painter): here it is held to the color
-- of each tile asked by itself, over random floors, water, ores, walls, buildings, fog and limits of the map.
local assert = require("../../assert")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Core = require("../../../src/core/arc/Core") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local MinimapRenderer = require("../../../src/core/graphics/MinimapRenderer") :: any
local Rand = require("../../../src/core/arc/math/Rand") :: any
local Team = require("../../../src/core/game/Team") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any
local World = require("../../../src/core/core/World") :: any

local WIDE, TALL = 110, 90

return keep({ Core, MinimapRenderer, Time, Vars }, {
	["each tile of a picture that is painted by rows has the color that it has alone"] = function()
		Vars.init()
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.state = GameState.new()
		Vars.state:set(GameState.State.playing)
		Core.camera = { position = { x = 0, y = 0 } }
		Vars.ui = {
			editor = {
				isShown = function(): boolean
					return false
				end,
			},
		}
		local map: any
		local _, registered = listeners.capture(function()
			Vars.world = World.new()
			map = MinimapRenderer.new()
		end)
		assert.truthy(#registered > 0)
		Vars.world:beginMapLoad()
		Vars.world:resize(WIDE, TALL):fill()
		Vars.world:endMapLoad()
		map:reset()
		Time.delta = 2
		local world, rules = Vars.world, Vars.state.rules
		local rand = Rand.new(5, 9)
		local floors = { Blocks.stone, Blocks.grass, Blocks.sand, Blocks.water, Blocks.deepwater }
		local walls = { Blocks.stoneWall, Blocks.sandWall }
		for i, block in
			{
				Blocks.stone,
				Blocks.grass,
				Blocks.sand,
				Blocks.water,
				Blocks.deepwater,
				Blocks.stoneWall,
				Blocks.sandWall,
				Blocks.oreCopper,
			}
		do
			-- As their images say.
			block.mapColor:set(0.1 * i, 0.9 - 0.1 * i, 0.2 + 0.1 * i, 1)
		end
		local shades: { [string]: boolean } = {}
		for round = 1, 4 do
			rules.fog, rules.limitMapArea = round % 2 == 0, round > 2
			rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 20, 30, 60, 50
			local floor = floors[1]
			for _, tile in world.tiles do
				if rand:chance(0.3) then
					floor = floors[rand:randomInt(#floors - 1) + 1]
				end
				tile.build, tile.data = nil, 0
				tile.floorField, tile.overlayField = floor, if rand:chance(0.1) then Blocks.oreCopper else Blocks.air
				tile.blockField = Blocks.air
				local kind = rand:randomInt(9)
				if kind < 2 then
					tile.blockField, tile.data = walls[kind + 1], rand:randomInt(5)
				elseif kind == 2 then
					-- As much of a building as a color asks for.
					local team = Team.baseTeams[rand:randomInt(3) + 1]
					tile.blockField = Blocks.copperWall
					tile.build = { team = team, wasVisible = rand:chance(0.5), tile = tile, block = Blocks.copperWall }
				end
			end
			map:updateAll()
			local painted = buffer.tostring(map.pixmap.pixels)
			buffer.fill(map.pixmap.pixels, 0, 0)
			for _, tile in world.tiles do
				map:updatePixel(tile)
			end
			map:update()
			assert.equal(buffer.tostring(map.pixmap.pixels) == painted, true, `round {round}`)
			for i = 1, 4000, 4 do
				shades[painted:sub(i, i + 3)] = true
			end
		end
		local count = 0
		for _ in shades do
			count += 1
		end
		assert.truthy(count > 25, `{count} colors`)
	end,
})
