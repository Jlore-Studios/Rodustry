--!strict
-- Rodustry: original file (GPL-3.0).
-- What a large map asks of a player's machine: each of the editor's long steps lets a host rest at least once a row, for a
-- phone would stand still for seconds otherwise, and what can be undone takes the room that Java's takes.
local assert = require("../../assert")
local editing = require("../../editing")
local Blocks = require("../../../src/core/content/Blocks") :: any
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream") :: any
local DataOutputStream = require("../../../src/core/java/DataOutputStream") :: any
local DrawOperation = require("../../../src/core/editor/DrawOperation") :: any
local Events = require("../../../src/core/arc/Events") :: any
local MapEditor = require("../../../src/core/editor/MapEditor") :: any
local MapIO = require("../../../src/core/io/MapIO") :: any
local Pixmap = require("../../../src/core/arc/graphics/Pixmap") :: any
local SaveIO = require("../../../src/core/io/SaveIO") :: any
local Threads = require("../../../src/core/arc/util/Threads") :: any
local TileOp = require("../../../src/core/gen/TileOp") :: any
local Tiles = require("../../../src/core/world/Tiles") :: any
local Vars = require("../../../src/core/Vars") :: any

local function edit(run: (editor: any) -> ())
	local remove = Events.collect(function()
		editing.within(function()
			Vars.editor = MapEditor.new()
			local ok, e = pcall(run, Vars.editor)
			Threads.setRest(nil)
			if not ok then
				error(e, 0)
			end
		end)
	end)
	remove()
end

-- How often class[name] is called at most between two rests while run() runs, and how often in all.
local function most(class: any, name: string, run: () -> ()): (number, number)
	local calls, longest, all = 0, 0, 0
	local was = rawget(class, name)
	class[name] = function(...): ...any
		calls += 1
		all += 1
		longest = math.max(longest, calls)
		return was(...)
	end
	Threads.setRest(function()
		calls = 0
	end)
	local ok, e = pcall(run)
	Threads.setRest(nil)
	class[name] = was
	if not ok then
		error(e, 0)
	end
	return longest, all
end

local WIDTH, HEIGHT = 30, 20

return {
	["a new map, another size and the way back from the game rest at each row"] = function()
		edit(function(editor)
			local longest, all = most(Tiles, "set", function()
				editor:beginEdit(WIDTH, HEIGHT)
			end)
			assert.equal(all, WIDTH * HEIGHT)
			assert.equal(longest, HEIGHT)
			longest, all = most(Tiles, "set", function()
				editor:resize(WIDTH + 5, HEIGHT + 4, 1, 2)
			end)
			assert.equal(all, (WIDTH + 5) * (HEIGHT + 4))
			assert.equal(longest, HEIGHT + 4)
			longest, all = most(Tiles, "seti", function()
				editor:updateRenderer()
			end)
			assert.equal(all, (WIDTH + 5) * (HEIGHT + 4))
			assert.equal(longest, WIDTH + 5)
		end)
	end,
	["the picture of a map rests at each column"] = function()
		edit(function(editor)
			editor:beginEdit(WIDTH, HEIGHT)
			local longest, all = most(Pixmap, "set", function()
				MapIO.generatePreview(Vars.world.tiles):dispose()
			end)
			assert.equal(all, WIDTH * HEIGHT)
			assert.equal(longest, HEIGHT)
		end)
	end,
	["a map is written with a rest at every 32 runs of tiles, and a server's world without any"] = function()
		edit(function(editor)
			editor:beginEdit(WIDTH, HEIGHT)
			-- No two neighbors are alike, so that each tile is a run.
			for i, tile in Vars.world.tiles.array do
				if i % 2 == 0 then
					tile:setFloor(Blocks.sand)
					tile:setBlock(Blocks.sandWall)
				end
			end
			local rests = 0
			Threads.setRest(function()
				rests += 1
			end)
			local function write(may: boolean?)
				SaveIO.getSaveWriter():writeMap(DataOutputStream.new(ByteArrayOutputStream.new()), may)
			end
			write(true)
			assert.equal(rests, 2 * math.ceil(WIDTH * HEIGHT / 32))
			-- A server writes its world within a tick, for whoever joins (NetworkIO).
			rests = 0
			write()
			assert.equal(rests, 0)
		end)
	end,
	["an operation takes 8 bytes, and up to three quarters more are ready"] = function()
		local operation = DrawOperation.new()
		assert.truthy(operation:isEmpty())
		for i = 0, 9999 do
			operation:addOperation(TileOp.get(i % 100, i // 100, DrawOperation.opTeam, i))
			assert.equal(operation:size(), i + 1)
		end
		assert.truthy(buffer.len(operation.array) <= 10000 * 8 * 1.75, "the room it takes")
		operation:remove(1)
		assert.equal(operation:size(), 9999)
		operation:remove(10000)
		assert.truthy(operation:isEmpty())
	end,
	["what was filled is undone and redone, also where the operations outgrew their room"] = function()
		edit(function(editor)
			editor:beginEdit(WIDTH, HEIGHT)
			local tiles = Vars.world.tiles.array
			local before = {}
			for i, tile in tiles do
				before[i] = tile.floorField
				tile:setFloor(if i % 3 == 0 then Blocks.sand else Blocks.grass)
			end
			assert.equal(editor.currentOp:size(), #tiles)
			editor:flushOp()
			for _ = 1, 2 do
				editor:undo()
				for i, tile in tiles do
					assert.equal(tile.floorField, before[i])
				end
				editor:redo()
				for i, tile in tiles do
					assert.equal(tile.floorField, if i % 3 == 0 then Blocks.sand else Blocks.grass)
				end
			end
		end)
	end,
} :: { [string]: () -> () }
