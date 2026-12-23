--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map editor's fill leaves to be drawn: BlockRenderer.recacheWall skips what its last call added, and what is
-- in the sets after it, and in which order, is what upstream's plain loops over each wall's surroundings put there. And a
-- fill, an undo and a redo let a host show something on the way.
local assert = require("../../assert")
local busyworld = require("../../roblox/busyworld")
local keep = require("../../keep")
local CoreWorld: any = require("../../../src/core/core/World")
local EditorTool: any = require("../../../src/core/editor/EditorTool")
local GameState: any = require("../../../src/core/core/GameState")
local IntSet: any = require("../../../src/core/arc/struct/IntSet")
local MapEditor: any = require("../../../src/core/editor/MapEditor")
local MinimapRenderer: any = require("../../../src/core/graphics/MinimapRenderer")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Threads: any = require("../../../src/core/arc/util/Threads")
local Vars: any = require("../../../src/core/Vars")

local function contents(set: any): { number }
	local out = {}
	set:each(function(value: number)
		table.insert(out, value)
	end)
	return out
end

-- BlockRenderer.java's recacheWall, into sets of its own.
local function plain(tile: any, dark: any, updates: any, dirty: { [string]: boolean })
	for cx = tile.x - Vars.darkRadius, tile.x + Vars.darkRadius do
		for cy = tile.y - Vars.darkRadius, tile.y + Vars.darkRadius do
			local other = Vars.world:tile(cx, cy)
			if other ~= nil then
				dark:add(other:pos())
				updates:add(other:pos())
				dirty[`{cx // 30} {cy // 30}`] = true
			end
		end
	end
end

local function open(width: number, height: number): any
	local busy = busyworld.new(1, 640, 480)
	Vars.state:set(GameState.State.menu)
	Vars.renderer.minimap = MinimapRenderer.new()
	Vars.world = CoreWorld.new()
	Vars.editor = MapEditor.new()
	Vars.editor:beginEdit(width, height)
	Vars.renderer.minimap:reset()
	return busy
end

local tests = {
	["a wall's surroundings are marked as upstream's loops mark them"] = function()
		local busy = open(70, 45)
		local blocks, minimap = Vars.renderer.blocks, Vars.renderer.minimap
		blocks.darkEvents:clear()
		local dirty = blocks.floor.dirty
		local rand = Rand.new(7)
		local dark, updates, marked = IntSet.new(), IntSet.new(), {} :: { [string]: boolean }
		for x = 1, #dirty do
			for y = 1, #dirty[x] do
				dirty[x][y] = false
			end
		end
		local x, y = 0, 0
		for i = 1, 400 do
			-- A step up, as a fill goes, a jump, or one set emptied and not the other, as a frame may.
			local how = rand:randomInt(20)
			if how == 0 then
				x, y = rand:randomInt(69), rand:randomInt(44)
			elseif how == 1 then
				blocks.darkEvents:clear()
				dark:clear()
			elseif how == 2 then
				minimap.updates:clear()
				minimap.emptied += 1
				updates:clear()
			else
				y += 1
				if y == 45 then
					x, y = (x + 1) % 70, 0
				end
			end
			local tile = Vars.world:tile(x, y)
			blocks:recacheWall(tile)
			plain(tile, dark, updates, marked)
			if i % 10 == 0 then
				assert.equal(contents(blocks.darkEvents), contents(dark))
				assert.equal(contents(minimap.updates), contents(updates))
			end
			for cx = 1, #dirty do
				for cy = 1, #dirty[cx] do
					assert.equal(dirty[cx][cy], marked[`{cx - 1} {cy - 1}`] == true)
				end
			end
		end
		busy.close()
	end,

	["the minimap says when it took what was marked"] = function()
		local busy = open(20, 20)
		local minimap = Vars.renderer.minimap
		local before = minimap.emptied
		minimap:reset()
		assert.equal(minimap.emptied, before + 1)
		assert.equal(minimap.updates:isEmpty(), true)
		busy.close()
	end,

	["a fill, an undo and a redo rest on the way"] = function()
		local busy = open(60, 50)
		local editor, fill = Vars.editor, EditorTool.fill
		local rests = 0
		Threads.setRest(function()
			rests += 1
		end)
		local function count(run: () -> ()): number
			rests = 0
			run()
			return rests
		end
		local ok, why = pcall(function()
			for _, mode in { 0, -1 } do
				editor.drawBlock = Vars.content:block(if mode == 0 then "sand-floor" else "stone-wall")
				fill.mode = mode
				local filled = count(function()
					fill:touched(30, 25)
					editor:flushOp()
				end)
				-- One for each column, or each stretch that the fill goes on from.
				assert.truthy(filled >= 50, `{filled}`)
				-- 3,000 tiles, 256 at once.
				assert.truthy(count(function()
					editor:undo()
				end) >= 11)
				assert.truthy(count(function()
					editor:redo()
				end) >= 11)
			end
		end)
		Threads.setRest(nil)
		busy.close()
		assert.truthy(ok, tostring(why))
	end,
}

return keep({ Vars }, tests)
