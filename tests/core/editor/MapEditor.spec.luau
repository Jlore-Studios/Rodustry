--!strict
-- Rodustry: original file (GPL-3.0).
-- The map editor (src/core/editor) against data/upstream/vectors/editor.json (VectorsUi.java's editor()): random strokes
-- of upstream's own tools, with undoing, redoing, resizing and linking between them. After each step the hash of every
-- tile's text, the hash of what the renderer was told, call by call, and the editor's state must be Java's.

local fs = require("@lune/fs")
local assert = require("../../assert")
local keep = require("../../keep")
local editing = require("../../editing")
local json = require("../../../tools/json")
local EditorTool = require("../../../src/core/editor/EditorTool")
local Groups = require("../../../src/core/gen/Groups")
local MapEditor = require("../../../src/core/editor/MapEditor")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local OperationStack = require("../../../src/core/editor/OperationStack")
local Team = require("../../../src/core/game/Team")
local TileOp = require("../../../src/core/gen/TileOp")
local TileOpData = require("../../../src/core/gen/TileOpData")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/editor.json"))

local function linkable(x: number, y: number): any
	return Vars.world:tile(x, y).build
end

local function run(did: { any })
	local editor = Vars.editor
	local kind = did[1]
	if kind == "undo" then
		editor:undo()
	elseif kind == "redo" then
		editor:redo()
	elseif kind == "resize" then
		editor:resize(did[2], did[3], did[4], did[5])
	elseif kind == "updateRenderer" then
		editor:updateRenderer()
	elseif kind == "addCliffs" then
		editor:addCliffs()
	elseif kind == "show" then
		editor.showBuildings, editor.showTerrain = did[2], did[3]
	elseif kind == "link" then
		linkable(did[2], did[3]):configureAny(linkable(did[4], did[5]):pos())
	elseif kind == "dark" then
		for _, wall in did[2] do
			local tile = Vars.world:tile(wall[1], wall[2])
			tile:setBlock(Vars.content:block("stone-wall"))
			tile.data = wall[3]
		end
	elseif kind == "config" then
		editor.drawBlock.lastConfig = nil
		Vars.content:block(did[2]).lastConfig = did[3]
	elseif kind == "tool" then
		local tool: any = (EditorTool :: any)[did[2]]
		tool.mode = did[3]
		editor.drawBlock = Vars.content:block(did[4])
		editor.drawTeam = Team.get(did[5])
		editor.rotation = did[6]
		editor.brushSize = Num.intBitsToFloat(did[7])
		tool:touched(did[8], did[9])
		tool:touchedLine(did[8], did[9], did[10], did[11])
		if did[12] then
			editor:flushOp()
		end
	else
		assert.equal(kind, "none")
	end
end

local tests: { [string]: () -> () } = {}

tests["a tile operation packs as Java's"] = function()
	for _, op in vectors.ops do
		local x, y, kind, value, hi, lo, data, floorData, overlayData, packed = table.unpack(op)
		local gotHi, gotLo = TileOp.get(x, y, kind, value)
		assert.equal(gotHi, hi)
		assert.equal(gotLo, lo)
		assert.equal(TileOp.x(hi, lo), x)
		assert.equal(TileOp.y(hi, lo), y)
		assert.equal(TileOp.type(hi, lo), kind)
		assert.equal(TileOp.value(hi, lo), value)
		assert.equal(TileOpData.get(data, floorData, overlayData), packed)
		assert.equal(TileOpData.data(packed), data)
		assert.equal(TileOpData.floorData(packed), floorData)
		assert.equal(TileOpData.overlayData(packed), overlayData)
	end
end

tests["undoing goes back 30 operations at most, and redoing forward again"] = function()
	local did: { string } = {}
	local stack = OperationStack.new()
	assert.equal(stack:canUndo(), false)
	assert.equal(stack:canRedo(), false)
	for i = 1, 35 do
		stack:add({
			undo = function()
				table.insert(did, `-{i}`)
			end,
			redo = function()
				table.insert(did, `+{i}`)
			end,
		})
	end
	while stack:canUndo() do
		stack:undo()
	end
	stack:undo()
	assert.equal(#did, 30)
	assert.equal(did[1], "-35")
	assert.equal(did[30], "-6")
	table.clear(did)
	while stack:canRedo() do
		stack:redo()
	end
	stack:redo()
	assert.equal(#did, 30)
	assert.equal(did[1], "+6")
	assert.equal(did[30], "+35")
	stack:undo()
	stack:clear()
	assert.equal(stack:canUndo(), false)
	assert.equal(stack:canRedo(), false)
end

local function quarters(value: number): string
	return string.format("%d", math.round(value * 4))
end

-- A chunk's sprites as VectorsUi's chunkSprites writes them, where a block's icon is 32 units across for each tile of its
-- size and the border 32.
local function chunkSprites(editor: any, cx: number, cy: number): { string }
	editor.renderer:recacheChunk(cx, cy)
	local out: { string } = {}
	local white = 4278190079 -- Color.whiteFloatBits
	for _, sprite in editor.renderer.chunks[cx + cy * editor.renderer.chunksX] or {} do
		local width = sprite.block.size * 32
		local half = width / 2
		local angle = math.rad(sprite.rotation)
		local x = sprite.x - half * math.cos(angle) + half * math.sin(angle)
		local y = sprite.y - half * math.sin(angle) - half * math.cos(angle)
		table.insert(out, `{quarters(x)} {quarters(y)} {sprite.rotation} {width} {white}`)
		if sprite.team ~= nil then
			local color = Num.floatToRawIntBits(sprite.team.color:toFloatBits()) % 4294967296
			table.insert(
				out,
				`{quarters(sprite.x - half)} {quarters(sprite.y - half)} 0 32 {string.format("%.0f", color)}`
			)
		end
	end
	return out
end

for m, map in vectors.maps do
	tests[`strokes, undoing and the rest: map {m}`] = function()
		editing.within(function()
			Mathf.rand:setSeed(m - 1)
			local editor = MapEditor.new()
			Vars.editor = editor
			editor:beginEdit(map.width, map.height)
			for i, step in map.steps do
				local label = `step {i - 1}: {table.concat(
					(function(): { string }
						local out = {}
						for _, part in step.did do
							table.insert(out, tostring(part))
						end
						return out
					end)(),
					" "
				)}`
				local ok, err = pcall(run, step.did)
				if not ok then
					error(`{label}: {err}`, 0)
				end
				assert.equal(Obj.hashCode(editing.world()), step.map, `{label}: the map`)
				assert.equal(Obj.hashCode(editing.told()), step.told, `{label}: the renderer`)
				local chunks = {}
				editor.renderer.recacheChunks:each(function(chunk: number)
					table.insert(chunks, chunk)
				end)
				table.sort(chunks)
				assert.equal(table.concat(chunks, " "), table.concat(step.chunks, " "), `{label}: chunks`)
				local state = step.state
				assert.equal(editor:ops(), state[1], `{label}: ops`)
				assert.equal(editor:canUndo(), state[2], `{label}: canUndo`)
				assert.equal(editor:canRedo(), state[3], `{label}: canRedo`)
				assert.equal(editor.drawBlock.name, state[4], `{label}: drawBlock`)
				assert.equal(editor.drawBlock.lastConfig, state[5], `{label}: lastConfig`)
				assert.equal(Vars.world.tileChanges, state[6], `{label}: tileChanges`)
				assert.equal(Vars.world.floorChanges, state[7], `{label}: floorChanges`)
				assert.equal(Groups.build:size(), state[8], `{label}: buildings`)
			end
			local renderer = editor.renderer
			assert.equal(renderer.chunksX, math.ceil(editor:width() / 60), "chunks across")
			assert.equal(renderer.chunksY, math.ceil(editor:height() / 60), "chunks up")
			for _, chunk in map.sprites do
				local want = {}
				for _, sprite in chunk[3] do
					table.insert(want, table.concat(sprite, " "))
				end
				local got = chunkSprites(editor, chunk[1], chunk[2])
				assert.equal(table.concat(got, "\n"), table.concat(want, "\n"), `chunk {chunk[1]}, {chunk[2]}`)
			end
		end)
	end
end

return keep({}, tests)
