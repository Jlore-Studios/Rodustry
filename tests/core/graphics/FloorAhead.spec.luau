--!strict
-- Rodustry: original file (GPL-3.0).
-- With FloorRenderer.dynamic a world has the chunks of its floor that somebody saw, and no other. Beside one that has them all from the
-- start, as upstream's, it shows the same in each frame, whatever changes before a chunk is there, while it is made, and after.
local assert = require("../../assert")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local BlockRenderer: any = require("../../../src/core/graphics/BlockRenderer")
local CacheLayer: any = require("../../../src/core/graphics/CacheLayer")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local FloorRenderer: any = require("../../../src/core/graphics/FloorRenderer")
local GameState: any = require("../../../src/core/core/GameState")
local Lod = require("../../../src/core/graphics/Lod")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Threads = require("../../../src/core/arc/util/Threads")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local SIZE, CHUNK = 270, 240
local CHUNKS = SIZE / 30
local FLOORS = { "stone", "sand-floor", "deep-water", "dirt", "basalt" }

local function find(name: string): any
	return Vars.content:block(name)
end

-- What a chunk has in each layer, or nil if it isn't there.
local function contents(floor: any, x: number, y: number): string?
	local chunk = floor.cache[x + 1][y + 1]
	if #chunk == 0 then
		return nil
	end
	local out = {}
	for i, mesh in chunk do
		if not mesh then
			table.insert(out, `{i}: none`)
			continue
		end
		local list = mesh.list
		table.insert(out, `{i}: {list.count}, {mesh.disposed}`)
		for n = 0, list.count - 1 do
			table.insert(out, `{list:source(n).name} {table.concat({ list:corner(n, 0) }, " ")}`)
		end
	end
	return table.concat(out, "\n")
end

local function there(floor: any): number
	local count = 0
	for x = 0, CHUNKS - 1 do
		for y = 0, CHUNKS - 1 do
			if #floor.cache[x + 1][y + 1] > 0 then
				count += 1
			end
		end
	end
	return count
end

local function look(x: number, y: number)
	Core.camera.position:set(x * CHUNK, y * CHUNK)
	Core.camera:update()
end

local function scene(run: (ahead: any, whole: any) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.state = GameState.new()
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	local scl = Draw.sclField
	Draw.sclField = 1 / Core.atlas:find("scale_marker").width
	for _, name in { "stone-wall", "copper-wall", "deep-water", "stone", "sand-floor", "dirt", "basalt", "ice" } do
		find(name):loadIcon()
		find(name):load()
	end
	local blocks: any
	listeners.capture(function()
		Vars.indexer = BlockIndexer.new()
		Vars.world = World.new()
		blocks = BlockRenderer.new()
	end)
	local whole = blocks.floor
	local ahead: any
	listeners.capture(function()
		ahead = FloorRenderer.new()
	end)
	local function nothing() end
	Vars.renderer.blocks = blocks
	Vars.renderer.minimap = { updateAll = nothing, update = nothing, updatePixel = nothing }
	Vars.player = { team = Team.sharded }
	-- What the world tells the one it tells the other.
	local recache = whole.recacheTile
	function whole.recacheTile(self: any, a: any, b: number?)
		recache(self, a, b)
		recache(ahead, a, b)
	end

	local tiles = Vars.world:resize(SIZE, SIZE)
	tiles:fill()
	for _, tile in tiles do
		tile:setFloor(find(FLOORS[(tile.x // 7 + tile.y // 5) % #FLOORS + 1]):asFloor())
		if (tile.x // 11 + tile.y // 13) % 5 == 0 then
			tile:setBlock(find("stone-wall"))
		end
	end
	Core.camera:resize(CHUNK * 1.5, CHUNK)
	-- From here on a change is told.
	Vars.headless = false
	FloorRenderer.growSprites = false
	local ok, err = xpcall(function()
		list:begin()
		Draw.reset()
		Draw.z(0)
		look(4.5, 4.5)
		whole:reload()
		FloorRenderer.dynamic = true
		ahead:reload()
		run(ahead, whole)
		list:finish()
	end, debug.traceback)
	FloorRenderer.dynamic, FloorRenderer.jumps, FloorRenderer.cached = false, false, nil
	FloorRenderer.growSprites = true
	Threads.setSlice(nil)
	Draw.sclField = scl
	drawn.teardownRenderer()
	assert.equal(ok, true, tostring(err))
end

-- A frame as the game has it: Renderer.draw, then what draws the floor.
local function frame(ahead: any, whole: any)
	ahead:cacheAhead()
	ahead:drawFloor()
	whole:drawFloor()
end

-- Frames until there is all that is near, and how many it took. No frame leaves anything of what it drew behind.
local function settle(ahead: any, whole: any, each: (() -> ())?): number
	local batch, frames = Core.batch, 0
	repeat
		local before = there(ahead)
		frame(ahead, whole)
		frames += 1
		assert.truthy(there(ahead) - before <= 1, "one a frame")
		assert.equal(Core.batch == batch and FloorRenderer.growSprites == false, true)
		if each ~= nil then
			each()
		end
	until ahead.ahead == nil and there(ahead) == before
	return frames
end

-- Those that are there are the whole one's.
local function same(ahead: any, whole: any, where: string)
	for x = 0, CHUNKS - 1 do
		for y = 0, CHUNKS - 1 do
			-- One off the screen may wait to be drawn anew, in both.
			local dirty = ahead.dirty[x + 1][y + 1] or whole.dirty[x + 1][y + 1]
			local got = contents(ahead, x, y)
			if got ~= nil and not dirty then
				assert.equal(got == contents(whole, x, y), true, `{where}: chunk {x}, {y}`)
			end
		end
	end
end

return keep({ Core, Vars, FloorRenderer, Lod }, {
	["what the camera sees is there as the world is, then bit by bit what is around it, and no other"] = function()
		scene(function(ahead, whole)
			assert.equal(there(whole), CHUNKS * CHUNKS)
			-- One and a half chunks wide and one high, in the middle of a chunk.
			local seen = there(ahead)
			assert.truthy(seen >= 3 and seen <= 9, tostring(seen))
			same(ahead, whole, "loaded")
			-- Those around it have no hurry.
			assert.truthy(settle(ahead, whole) > 100)
			local around = there(ahead)
			assert.truthy(around > seen and around <= 25, tostring(around))
			same(ahead, whole, "around")
			assert.equal(contents(ahead, 0, 0), nil)

			-- Elsewhere the nearest is the first one.
			look(1.5, 1.5)
			frame(ahead, whole)
			assert.equal(contents(ahead, 1, 1) ~= nil, true)
			assert.equal(there(ahead), around + 1)
			settle(ahead, whole)
			assert.equal(contents(ahead, 0, 0) ~= nil, true)
			assert.equal(contents(ahead, 8, 8), nil)
			same(ahead, whole, "elsewhere")
		end)
	end,

	["where the camera jumped to, all that it sees is there in the first frame, and in a flight one a frame"] = function()
		scene(function(ahead, whole)
			settle(ahead, whole)
			FloorRenderer.jumps = true
			local before = there(ahead)
			look(1.5, 1.5)
			-- Each is told as soon as it is there, the nearest first.
			local told = {}
			FloorRenderer.cached = function(chunk: { any })
				table.insert(told, there(ahead) - before)
				if #told == 1 then
					assert.equal(chunk == ahead.cache[2][2], true)
				end
			end
			frame(ahead, whole)
			FloorRenderer.cached = nil
			assert.equal(#told, there(ahead) - before)
			for i, count in told do
				assert.equal(count, i)
			end
			-- One and a half wide and one high, about the middle of a chunk.
			local now = there(ahead)
			assert.truthy(now - before >= 3, tostring(now - before))
			assert.equal(contents(ahead, 1, 1) ~= nil, true)
			same(ahead, whole, "jumped")
			-- With the middle there, what is beside it comes one by one.
			for x = 0, CHUNKS - 1 do
				for y = 0, CHUNKS - 1 do
					if x ~= 1 or y ~= 1 then
						table.clear(ahead.cache[x + 1][y + 1])
					end
				end
			end
			frame(ahead, whole)
			assert.equal(there(ahead), 2)
			settle(ahead, whole)
			same(ahead, whole, "around")
		end)
	end,

	["a change shows whether it came before a chunk was there or after"] = function()
		scene(function(ahead, whole)
			local world = Vars.world
			-- In one that isn't there yet, in one that is, and between two.
			world:tile(20, 20):setFloor(find("ice"):asFloor())
			world:tile(135, 135):setFloor(find("ice"):asFloor())
			world:tile(59, 40):setBlock(find("stone-wall"))
			frame(ahead, whole)
			same(ahead, whole, "changed")
			local text = contents(ahead, 4, 4) :: string
			assert.truthy(string.find(text, "ice", 1, true) ~= nil)
			look(1.5, 1.5)
			settle(ahead, whole)
			same(ahead, whole, "looked at")
			assert.truthy(string.find(contents(ahead, 0, 0) :: string, "ice", 1, true) ~= nil)
			world:tile(20, 20):setFloor(find("stone"):asFloor())
			world:tile(21, 40):setBlock(find("stone-wall"))
			for _ = 1, 2 do
				frame(ahead, whole)
			end
			same(ahead, whole, "changed again")
			assert.equal(string.find(contents(ahead, 0, 0) :: string, "ice", 1, true), nil)
		end)
	end,

	["a change while a chunk is drawn, and one that comes into view before it is whole"] = function()
		scene(function(ahead, whole)
			local world = Vars.world
			local begun: any
			for _ = 1, 100 do
				frame(ahead, whole)
				begun = ahead.ahead
				if begun ~= nil then
					break
				end
			end
			local x, y = begun.x, begun.y
			-- In each frame until it is whole, so that the last change comes after its column was drawn.
			local frames = 0
			while ahead.ahead == begun do
				assert.equal(contents(ahead, x, y), nil, "no part of one shows")
				frames += 1
				world:tile(x * 30, y * 30 + 15):setBlock(find("air"))
				world:tile(x * 30, y * 30 + 15):setFloor(find(if frames % 2 == 0 then "ice" else "dirt"):asFloor())
				frame(ahead, whole)
			end
			assert.truthy(frames > 4, tostring(frames))
			settle(ahead, whole)
			look(x + 0.5, y + 0.5)
			frame(ahead, whole)
			assert.equal(contents(ahead, x, y) == contents(whole, x, y), true, "changed meanwhile")

			-- The view goes to one that is half drawn, and to one far off, whose neighbors come after it.
			for _ = 1, 100 do
				if ahead.ahead ~= nil then
					break
				end
				frame(ahead, whole)
			end
			begun = ahead.ahead
			look(begun.x + 0.5, begun.y + 0.5)
			for _ = 1, 9 do
				frame(ahead, whole)
			end
			assert.equal(contents(ahead, begun.x, begun.y) ~= nil, true)
			look(8.5, 0.5)
			settle(ahead, whole)
			assert.equal(contents(ahead, 8, 0) ~= nil, true)
			same(ahead, whole, "elsewhere")
		end)
	end,

	["who draws while a chunk waits has the frame's own list"] = function()
		scene(function(ahead, whole)
			local batch, waits = Core.batch, 0
			Threads.setSlice(function()
				waits += 1
				assert.equal(Core.batch == batch, true)
				assert.equal(FloorRenderer.growSprites, false)
			end)
			look(7.5, 7.5)
			settle(ahead, whole)
			Threads.setSlice(nil)
			assert.truthy(waits > 30)
			assert.equal(Core.batch == batch, true)
			same(ahead, whole, "in slices")
			for _, layer in CacheLayer.all do
				ahead:drawLayer(layer)
			end
		end)
	end,

	["a picture of the whole map has all of it"] = function()
		scene(function(ahead, whole)
			Core.camera:resize(SIZE * 8, SIZE * 8)
			Lod.disable = true
			frame(ahead, whole)
			Lod.disable = false
			assert.equal(there(ahead), CHUNKS * CHUNKS)
			same(ahead, whole, "the picture")
		end)
	end,

	["the map editor has all that it asks for at once"] = function()
		scene(function(ahead)
			ahead:reload(false)
			assert.equal(there(ahead), CHUNKS * CHUNKS)
			ahead:reload()
			look(1.5, 7.5)
			ahead:drawFloor(true, false)
			assert.equal(contents(ahead, 1, 7) ~= nil, true)
		end)
	end,
})
