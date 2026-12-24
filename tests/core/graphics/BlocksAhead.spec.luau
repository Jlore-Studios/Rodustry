--!strict
-- Rodustry: original file (GPL-3.0).
-- With BlockRenderer.ahead the chunks beside the view are cached before the camera sees them, a list a frame, and drawn too. Beside a renderer
-- without it, as upstream's, each frame has the same lists of what is seen, whatever changes before a chunk is seen or after.
local assert = require("../../assert")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local BlockRenderer: any = require("../../../src/core/graphics/BlockRenderer")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local GameState: any = require("../../../src/core/core/GameState")
local Point2: any = require("../../../src/core/arc/math/geom/Point2")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local SIZE, TILE, CHUNK, AHEAD = 180, 8, 240, 12
local WIDTH, HEIGHT = 320, 180

local function find(name: string): any
	return Vars.content:block(name)
end

type Steps = { [string]: string }

-- What a list draws.
local function contents(list: any): string
	local out = { tostring(list.count) }
	for n = 0, list.count - 1 do
		table.insert(out, `{list:source(n).name} {table.concat({ list:corner(n, 0) }, " ")}`)
	end
	return table.concat(out, "\n")
end

-- One frame of a renderer: what each of its chunks' lists draws, by its place, and how many lists were made for it before and in it.
local function frame(blocks: any, ahead: number): (Steps, number, number)
	local list, call, cache = Core.batch, Core.batch.call, blocks.cacheChunk
	local out: Steps, made, needed = {}, 0, 0
	list:begin()
	Draw.reset()
	Draw.z(0)
	list.call = function(_self: any, step: any)
		if step.name == "list" then
			assert.equal(step.disposed, false)
			assert.equal(out[step.spot], nil, "drawn once")
			out[step.spot] = contents(step.list)
		end
	end
	blocks.cacheChunk = function(self: any, layer: number, cx: number, cy: number)
		made += 1
		needed += if self.chunksToDrawSet:contains(Point2.pack(cx, cy)) then 1 else 0
		cache(self, layer, cx, cy)
	end
	BlockRenderer.ahead = ahead
	local ok, why = pcall(function()
		blocks:processBlocks()
		blocks:drawBlocks()
		Draw.flush()
	end)
	BlockRenderer.ahead = 0
	list.call, blocks.cacheChunk = nil, nil
	list:finish()
	assert.equal(list.call == call, true)
	assert.equal(ok, true, tostring(why))
	return out, made, needed
end

local function scene(run: (look: (x: number, y: number) -> (number, number, number)) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.state = GameState.new()
	drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	local scl = Draw.sclField
	Draw.sclField = 1 / Core.atlas:find("scale_marker").width
	for _, name in { "copper-wall", "titanium-wall", "stone" } do
		find(name):loadIcon()
		find(name):load()
	end
	local with: any, without: any
	listeners.capture(function()
		Vars.indexer = BlockIndexer.new()
		Vars.world = World.new()
		with, without = BlockRenderer.new(), BlockRenderer.new()
	end)
	local function nothing() end
	-- What the world tells the one it tells the other.
	Vars.renderer.blocks = setmetatable({}, {
		__index = function(_self: any, name: string): any
			if type(BlockRenderer[name]) ~= "function" then
				return with[name]
			end
			return function(_: any, ...: any)
				with[name](with, ...)
				without[name](without, ...)
			end
		end,
	})
	Vars.renderer.minimap = { updateAll = nothing, update = nothing, updatePixel = nothing }
	Vars.player = { team = Team.sharded }
	Vars.world:resize(SIZE, SIZE):fill()
	for _, tile in Vars.world.tiles do
		tile:setFloor(find("stone"):asFloor())
		-- None in the middle column of chunks.
		if (tile.x // 3 + tile.y // 4) % 5 == 0 and tile.x // 30 ~= 3 then
			tile:setBlock(find("copper-wall"), Team.sharded)
		end
	end
	Core.camera:resize(WIDTH, HEIGHT)
	Vars.headless = false
	local ok, err = xpcall(function()
		with.floor.cacheAhead, without.floor.cacheAhead = nothing, nothing
		with.drawDestroyed, without.drawDestroyed = nothing, nothing
		with:reload()
		without:reload()
		run(function(x: number, y: number): (number, number, number)
			Core.camera.position:set(x * TILE, y * TILE)
			Core.camera:update()
			local got, made, needed = frame(with, AHEAD)
			local want = frame(without, 0)
			for spot, what in want do
				assert.equal(got[spot], what, `{spot} from {x}, {y}`)
			end
			local beside = 0
			for spot in got do
				if want[spot] == nil then
					beside += 1
					-- It is near, and has nothing that is seen.
					local cx, cy = string.match(spot, "(%d+) (%d+)$")
					local far = math.max(
						math.abs(((tonumber(cx) :: number) + 0.5) * CHUNK - x * TILE) - (CHUNK + WIDTH) / 2,
						math.abs(((tonumber(cy) :: number) + 0.5) * CHUNK - y * TILE) - (CHUNK + HEIGHT) / 2
					)
					-- What is near is asked as the camera comes to another tile.
					assert.truthy(far <= (AHEAD + 1) * TILE, `{spot}: {far}`)
				end
			end
			return made, needed, beside
		end)
	end, debug.traceback)
	Draw.sclField = scl
	drawn.teardownRenderer()
	assert.equal(ok, true, tostring(err))
end

return keep({ Core, Vars, BlockRenderer }, {
	["a camera that flies finds what comes into view already there"] = function()
		scene(function(look)
			local _, needed = look(40, 40)
			assert.truthy(needed > 0, "what is seen from the start is there at once")
			local late, most, beside = 0, 0, 0
			local function to(fromX: number, fromY: number, dx: number, dy: number, count: number)
				for i = 1, count do
					local made, missed, more = look(fromX + dx * i, fromY + dy * i)
					late += missed
					most = math.max(most, made)
					beside = math.max(beside, more)
				end
			end
			-- Once around, a tile in two frames.
			for _ = 1, 12 do
				look(40, 40)
			end
			to(40, 40, 0.5, 0, 180)
			to(130, 40, 0, 0.5, 180)
			to(130, 130, -0.5, 0, 180)
			to(40, 130, -0.5, -0.5, 180)
			assert.equal(late, 0, "nothing was made as it came into view")
			assert.equal(most, 1, "a list a frame")
			assert.truthy(beside >= 4, tostring(beside))
		end)
	end,

	["one that jumps, and what changes beside the view, are as without it"] = function()
		scene(function(look)
			local x, y = 40, 40
			local seed = 17
			local function some(most: number): number
				seed = (seed * 1103515245 + 12345) % 2 ^ 31
				return seed // 65536 % most
			end
			for i = 1, 400 do
				if i % 25 == 0 then
					x, y = some(SIZE), some(SIZE)
				else
					x, y = x + some(3) - 1, y + some(3)
				end
				look(x, y)
				-- Near the view, in it or beside it.
				local tile = Vars.world:tile(x + some(80) - 40, y + some(60) - 30)
				if tile ~= nil then
					local block = if some(2) == 0 then "titanium-wall" else "copper-wall"
					tile:setBlock(if some(3) == 0 then Vars.content:block("air") else find(block), Team.sharded)
				end
			end
			-- Another team's player has other lists.
			Vars.player.team = Team.crux
			look(x, y)
		end)
	end,

	["without a block in it a chunk beside the view has none"] = function()
		scene(function(look)
			local beside = 0
			for _ = 1, 20 do
				-- From the chunks 1 and 2, the column of chunk 3 is next, and has none. Below and above are two each, of two layers.
				_, _, beside = look(68, 45)
			end
			assert.equal(beside, 8)
		end)
	end,
})
