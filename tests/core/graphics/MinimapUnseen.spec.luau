--!strict
-- Rodustry: original file (GPL-3.0).
-- The small map's picture on a large map, where a host has what nobody looks at take its time (MinimapRenderer.unseen, changes): what somebody sees is
-- there as soon as without that, the picture is the same in the end, and what is built is on it within the ticks that it may wait.
local assert = require("../../assert")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Core = require("../../../src/core/arc/Core") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local MinimapFragment = require("../../../src/core/ui/fragments/MinimapFragment") :: any
local MinimapRenderer = require("../../../src/core/graphics/MinimapRenderer") :: any
local Rand = require("../../../src/core/arc/math/Rand") :: any
local Team = require("../../../src/core/game/Team") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any
local World = require("../../../src/core/core/World") :: any

local WIDE, TALL = 260, 400
-- What the client's entry script has.
local UNSEEN, CHANGES = 150, 20
-- How long a frame is, in ticks.
local DELTA = 2

type Large = {
	map: any,
	pixels: () -> string,
	-- How many of the rows that the small map shows, by the camera and its zoom, the texture doesn't have.
	missing: () -> number,
}

local function large(test: (at: Large) -> ()): () -> ()
	return function()
		Vars.init()
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		-- As their images say.
		Blocks.stone.mapColor:set(0.4, 0.4, 0.5, 1)
		Blocks.grass.mapColor:set(0.2, 0.6, 0.3, 1)
		Blocks.sand.mapColor:set(0.8, 0.7, 0.5, 1)
		Vars.state = GameState.new()
		Vars.state:set(GameState.State.playing)
		Core.camera = { position = { x = 0, y = 0 } }
		local at: any = {}
		Vars.ui = {
			editor = {
				isShown = function(): boolean
					return false
				end,
			},
			minimapfrag = setmetatable({ shownField = false }, MinimapFragment),
		}
		local _, registered = listeners.capture(function()
			Vars.world = World.new()
			at.map = MinimapRenderer.new()
		end)
		Vars.world:beginMapLoad()
		Vars.world:resize(WIDE, TALL):fill()
		for y = 0, TALL - 1 do
			for x = 0, WIDE - 1 do
				Vars.world:tile(x, y):setFloor(if (x + y * 3) % 7 < 3 then Blocks.stone else Blocks.grass)
			end
		end
		Vars.world:endMapLoad()
		at.map:reset()
		function at.pixels(): string
			return buffer.tostring(at.map:getTexture().image.pixels)
		end
		function at.missing(): number
			local image = at.map:getTexture().image
			local half = 16 * at.map.zoom
			local middle = math.clamp(Core.camera.position.y / 8, half, TALL - half)
			local none = 0
			for y = math.max(0, math.floor(middle - half)), math.min(TALL - 1, math.ceil(middle + half)) do
				if image == nil or image:getRaw(5, TALL - 1 - y) == 0 then
					none += 1
				end
			end
			return none
		end
		Time.delta = DELTA
		MinimapRenderer.later, MinimapRenderer.unseen, MinimapRenderer.changes = true, UNSEEN, CHANGES
		local ok, err = xpcall(test :: (Large) -> any, debug.traceback, at)
		listeners.remove(registered)
		assert.equal(ok, true, tostring(err))
	end
end

-- How many frames it takes until nothing that is shown is missing, and until the picture is whole.
local function paint(at: Large): (number, number)
	at.map:updateAll()
	local shown, frames = 0, 0
	while at.map.made ~= nil do
		frames += 1
		assert.truthy(frames < 5000)
		at.map:update()
		if shown == 0 and at.missing() == 0 then
			shown = frames
		end
	end
	return shown, frames
end

return keep({ Core, MinimapRenderer, Time, Vars }, {
	["what the small map shows is there as soon as ever, and the rest in the end"] = large(function(at)
		for _, y in { 0, 700, 1600, 3199 } do
			Core.camera.position.y = y
			MinimapRenderer.unseen = nil
			local soon, all = paint(at)
			local whole = at.pixels()
			at.map:reset()
			MinimapRenderer.unseen = UNSEEN
			local shown, late = paint(at)
			assert.equal(shown, soon, `the rows about {y}`)
			assert.truthy(late > all * 2 and late < all * 5, `{all} frames, and now {late}`)
			assert.equal(at.pixels() == whole, true)
			at.map:reset()
		end
	end),

	["it goes on as fast as ever once somebody looks: the large map, another zoom, or the camera elsewhere"] = large(
		function(at)
			local map = at.map
			-- Rows made in so many frames.
			local function rows(frames: number): number
				local before = map.made
				for _ = 1, frames do
					map:update()
				end
				return map.made - before
			end
			Core.camera.position.y = TALL * 4
			map:setZoom(1)
			map:updateAll()
			while at.missing() > 0 do
				map:update()
			end
			local fast = 1200 // WIDE
			assert.truthy(rows(8) <= 8 * fast // 3)
			Vars.ui.minimapfrag.shownField = true
			assert.equal(rows(4), 4 * fast)
			Vars.ui.minimapfrag:hide()
			assert.truthy(rows(8) <= 8 * fast // 3)
			map:setZoom(4)
			assert.equal(rows(4), 4 * fast)
			map:setZoom(1)
			assert.truthy(rows(8) <= 8 * fast // 3)
			Core.camera.position.y = 0
			assert.equal(rows(4), 4 * fast)
			-- Whoever asks for the pixels has them all.
			map:getPixmap()
			assert.equal(map.made, nil)
		end
	),

	["what is built is on the picture within a third of a second, and at once on a small map or without it"] = large(
		function(at)
			local map = at.map
			paint(at)
			local function late(y: number): number
				local before = at.pixels()
				Vars.world:tile(9, y):setFloor(Blocks.sand)
				map:update(Vars.world:tile(9, y))
				for frame = 1, 60 do
					map:update()
					if at.pixels() ~= before then
						return frame * DELTA
					end
				end
				return math.huge
			end
			for y = 1, 12 do
				local ticks = late(y)
				assert.truthy(ticks <= CHANGES + DELTA, `{ticks} ticks`)
				for _ = 1, y do
					map:update()
				end
			end
			-- However many change meanwhile, it is copied once.
			local texture, drawn = map:getTexture(), 0
			local draw = texture.draw
			texture.draw = function(...: any)
				drawn += 1
				draw(...)
			end
			for i = 1, 60 do
				map:update(Vars.world:tile(i, 30))
				map:update()
			end
			assert.truthy(drawn <= 60 * DELTA // CHANGES + 1, `copied {drawn} times`)
			texture.draw = nil
			for _ = 1, CHANGES do
				map:update()
			end
			MinimapRenderer.changes = nil
			assert.equal(late(40), 2)
		end
	),

	["each tile of a picture that is painted by rows has the color that it has alone"] = large(function(at)
		local map, world, rules = at.map, Vars.world, Vars.state.rules
		local rand = Rand.new(5, 9)
		local floors = { Blocks.stone, Blocks.grass, Blocks.sand, Blocks.water, Blocks.deepwater }
		local walls = { Blocks.stoneWall, Blocks.sandWall }
		for i, block in { Blocks.water, Blocks.deepwater, Blocks.stoneWall, Blocks.sandWall, Blocks.oreCopper } do
			block.mapColor:set(0.15 * i, 0.9 - 0.1 * i, 0.3 + 0.1 * i, 1)
		end
		MinimapRenderer.later, MinimapRenderer.changes = false, nil
		local shades: { [string]: boolean } = {}
		for round = 1, 4 do
			rules.fog, rules.limitMapArea = round % 2 == 0, round > 2
			rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 20, 30, 150, 200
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
	end),
})
