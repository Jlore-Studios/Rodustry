--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map editor costs the client: `lune run tools/frame/editor [side ...]`. For a new map of each size it opens the
-- editor and fills all of the map with floors, a wall and a building, and prints how long each fill takes, what it
-- leaves for the next frame to draw, and how long undoing it takes. The Roblox side of a frame isn't in it.
local process = require("@lune/process")

local busyworld = require("../../tests/roblox/busyworld")
local Core: any = require("../../src/core/arc/Core")
local CoreWorld: any = require("../../src/core/core/World")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local EditorTool: any = require("../../src/core/editor/EditorTool")
local GameState: any = require("../../src/core/core/GameState")
local MapEditor: any = require("../../src/core/editor/MapEditor")
local MinimapRenderer: any = require("../../src/core/graphics/MinimapRenderer")
local Vars: any = require("../../src/core/Vars")

local sides = {}
for i = 1, #process.args do
	local side = assert(tonumber(process.args[i]), `not a size: {process.args[i]}`)
	table.insert(sides, side)
end
if #sides == 0 then
	sides = { 200, 500 }
end

local WIDTH, HEIGHT = 1920, 1080
local busy = busyworld.new(1, WIDTH, HEIGHT)
local list = busy.list
Vars.state:set(GameState.State.menu)
local minimap = MinimapRenderer.new()
Vars.renderer.minimap = minimap
local frame = 0
Core.graphics.getFrameId = function(): number
	return frame
end

local function timed(run: () -> ()): number
	local began = os.clock()
	run()
	return (os.clock() - began) * 1000
end

-- One of the editor's frames that takes up what changed, as MapView draws it.
local function draw()
	frame += 2
	list:begin()
	Draw.reset()
	Draw.proj(0, 0, WIDTH, HEIGHT)
	local side = HEIGHT - 80
	Vars.editor.renderer:draw(420, 40, side, side)
	list:finish()
end

for _, side in sides do
	Vars.world = CoreWorld.new()
	Vars.editor = MapEditor.new()
	local editor = Vars.editor
	print(`{side} by {side}`)
	print(string.format(
		"  %-28s %8.0f ms",
		"opened",
		timed(function()
			editor:beginEdit(side, side)
			minimap:reset()
		end)
	))
	print(string.format("  %-28s %8.1f ms", "a frame", (draw() :: any) or timed(draw)))
	print(string.format("  %-28s %8s %8s %8s %8s", "", "fill", "a frame", "undo", "a frame"))
	for _, case in
		{
			{ "sand-floor", 0 },
			{ "deep-water", -1 },
			{ "ore-copper", 0 },
			{ "stone-wall", -1 },
			{ "copper-wall", -1 },
		}
	do
		local fill = EditorTool.fill
		editor.drawBlock = Vars.content:block(case[1])
		fill.mode = case[2]
		if case[1] == "ore-copper" then
			-- Water has none.
			editor:undo()
			draw()
		end
		local filled = timed(function()
			fill:touched(side // 2, side // 2)
			editor:flushOp()
		end)
		local first = timed(draw)
		local undone = timed(function()
			editor:undo()
		end)
		local second = timed(draw)
		editor:redo()
		draw()
		local name = `{case[1]}{if case[2] == 0 then ", replacing" else ""}`
		print(string.format("  %-28s %8.0f %8.0f %8.0f %8.0f", name, filled, first, undone, second))
	end
end
busy.close()
