--!strict
-- Rodustry: original file (GPL-3.0).
-- What the small map does with tiles that changed: a base that falls changes thousands at once, and the frames after it pay nothing for that. The picture is
-- held to one that is painted anew: when thousands changed, while nothing does, and when a few change again.
local assert = require("../../assert")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Core = require("../../../src/core/arc/Core") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local MinimapRenderer = require("../../../src/core/graphics/MinimapRenderer") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any
local World = require("../../../src/core/core/World") :: any

local WIDE, TALL = 110, 90

return keep({ Core, MinimapRenderer, Time, Vars }, {
	["after thousands of tiles changed at once, the frames without a change go through no table, and the picture stays right"] = function()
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
		Blocks.sand.mapColor:set(0.9, 0.8, 0.5, 1)
		Blocks.grass.mapColor:set(0.2, 0.7, 0.3, 1)
		Blocks.stone.mapColor:set(0.4, 0.4, 0.4, 1)
		local world = Vars.world
		for _, tile in world.tiles do
			tile.floorField = Blocks.stone
		end
		map:updateAll()

		-- How often the changed tiles are gone through, and over how many slots.
		local updates, walks, slots = map.updates, 0, 0
		local iterator = updates.iterator
		updates.iterator = function(self: any): any
			walks += 1
			slots += self.mask + 1
			return iterator(self)
		end
		local draws = 0
		local draw = map.texture.draw
		map.texture.draw = function(...: any)
			draws += 1
			draw(...)
		end
		local function shown(): string
			return buffer.tostring(map.pixmap.pixels)
		end
		-- The same world's picture from another map, all of it at once.
		local function anew(): string
			local other: any
			listeners.capture(function()
				other = MinimapRenderer.new()
			end)
			other:reset()
			other:updateAll()
			return buffer.tostring(other.pixmap.pixels)
		end

		for round = 1, 3 do
			-- Nearly all of the world at once.
			local before = shown()
			for _, tile in world.tiles do
				if (tile.x + tile.y + round) % 5 > 0 then
					tile.floorField = if (tile.x + round) % 2 == 0 then Blocks.sand else Blocks.grass
					map:updatePixel(tile)
				end
			end
			assert.truthy(updates.size > 7000, `{updates.size} tiles`)
			walks, slots, draws = 0, 0, 0
			local emptied = map.emptied
			map:update()
			local many = shown()
			assert.equal(many == before, false)
			assert.equal(many == anew(), true, "thousands")
			assert.equal({ walks, draws, updates.size, map.emptied - emptied }, { 1, 1, 0, 1 })

			-- A second of nothing.
			for _ = 1, 60 do
				map:update()
			end
			assert.equal({ walks, draws, map.emptied - emptied }, { 1, 1, 61 })
			assert.equal(shown() == many, true, "nothing changed")

			-- A few: as many slots as if there had never been more.
			slots = 0
			for x = 0, 9 do
				local tile = world:tile(x * 10, 7 * round)
				tile.floorField = Blocks.stone
				map:updatePixel(tile)
			end
			-- One of them is of a world that was larger.
			updates:add(bit32.bor(bit32.lshift(WIDE + 5, 16), 3))
			map:update()
			local few = shown()
			assert.equal(few == many, false)
			assert.equal(few == anew(), true, "a few")
			assert.equal({ walks, draws }, { 2, 2 })
			assert.truthy(slots <= 256, `{slots} slots for ten tiles`)
		end

		-- Another world forgets what waited, however many those were.
		for _, tile in world.tiles do
			map:updatePixel(tile)
		end
		map:reset()
		assert.equal(updates.size, 0)
		assert.truthy(updates.mask < 256, `{updates.mask + 1} slots`)
	end,
})
