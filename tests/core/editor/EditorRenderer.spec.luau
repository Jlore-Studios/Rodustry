--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map editor's renderer draws, against Java's by save-editorrenderer.json (tools/extract/VectorsSavesRender.java,
-- which says what is in it): two maps, frame by frame, as they and what is shown of them change. Everything that reaches
-- the screen or the shadows' buffer is compared in order, with what each kept list holds and where it is seen.
local assert = require("../../assert")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local BlockRenderer = require("../../../src/core/graphics/BlockRenderer")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local DrawList = require("../../../src/view/DrawList")
local EditorSpriteCache = require("../../../src/core/editor/EditorSpriteCache")
local FloorRenderer = require("../../../src/core/graphics/FloorRenderer")
local FrameBuffer = require("../../../src/core/arc/graphics/gl/FrameBuffer")
local frames = require("../../frames")
local GameState: any = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local MapEditor = require("../../../src/core/editor/MapEditor")
local Mat: any = require("../../../src/core/arc/math/Mat")
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics")
local Num = require("../../../src/core/java/Num")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local ScissorStack = require("../../../src/core/arc/graphics/g2d/ScissorStack")
local Sprites = require("../../../src/view/Sprites")
local Team = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local f32 = Num.f32
local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/save-editorrenderer.json"))
local IDENTITY = Mat.new().val

local loaded: { [any]: boolean } = {}

local function find(name: string): any
	local block = Vars.content:block(name)
	if not loaded[block] then
		loaded[block] = true
		block:loadIcon()
		block:load()
	end
	return block
end

local function edit(editor: any, step: { any })
	local what, x, y, name = step[1], step[2], step[3], step[4]
	if what == "floor" then
		Vars.world:tile(x, y):setFloor(find(name):asFloor())
	elseif what == "overlay" then
		Vars.world:tile(x, y):setOverlay(find(name))
	elseif what == "block" then
		Vars.world:tile(x, y):setBlock(find(name), Team.get(step[5]), step[6])
	else
		editor.renderer[what](editor.renderer)
	end
end

-- Which chunk a step draws: the floor's, with its layer, or the editor's.
local function chunkOf(blocks: any, renderer: any, step: any): { any }
	for x, column in blocks.floor.cache do
		for y, layers in column do
			for i, mesh in layers do
				if mesh == step then
					return { "floor", x - 1, y - 1, i - 1 }
				end
			end
		end
	end
	for i, chunk in renderer.chunks do
		if chunk == step then
			return { "editor", i % renderer.chunksX, i // renderer.chunksX }
		end
	end
	error("a list that is no chunk's")
end

local function run(blocks: any, map: any, where: string): { string }
	local failures: { string } = {}
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	local scl, frameId = Draw.sclField, 0
	Draw.sclField = 1 / Core.atlas:find("scale_marker").width
	Core.graphics = MockGraphics.new()
	Core.graphics.getFrameId = function(): number
		return frameId
	end
	local renderer = Vars.renderer
	renderer.effectBuffer = FrameBuffer.new()
	local function nothing() end
	renderer.minimap = { updateAll = nothing, update = nothing, updatePixel = nothing }
	renderer.blocks = blocks
	Vars.player = { team = Team.sharded }
	Vars.headless = false
	Vars.state:set(GameState.State.menu)

	local ok, err = pcall(function()
		local editor = MapEditor.new()
		Vars.editor = editor
		find("stone")
		editor:beginEdit(map.width, map.height)
		local frame = frames.new(list)
		frame.moved = nil
		local lists: { [string]: any } = {}
		local steps: { [string]: any } = {}
		for number, want in map.frames do
			local label = `{where}, frame {number - 1}`
			editor.showFloor, editor.showTerrain, editor.showBuildings = want.show[1], want.show[2], want.show[3]
			for _, step in want.edits do
				edit(editor, step)
			end
			frameId = want.id
			local index = number - 1
			renderer.animateWater = index % 3 ~= 0
			Core.camera.position:set(index * 7, 5)
			Core.camera:resize(320, 200)
			Draw.proj(0, 0, 640, 400)
			Draw.trans(Mat.new():setToTranslation(index, 3))
			-- What the edits drew isn't the frame's, but the projection they left is where it starts.
			list:finish()
			frame.buffers = { [blocks.shadows:getTexture()] = "shadows", [blocks.dark:getTexture()] = "dark" }
			frames.events(frame)
			list:begin()
			Draw.proj(Draw.proj())
			Draw.trans(Draw.trans())
			ScissorStack.push(Rect.new(5, 6, 300 + index, 200))
			editor.renderer:draw(f32(want.at[1]), f32(want.at[2]), f32(want.at[3]), f32(want.at[4]))
			ScissorStack.pop()
			Draw.flush()
			list:finish()

			for _, entry in want.lists do
				lists[entry.list] = entry
			end
			local views = 0
			local got = frames.events(frame, function(source: any): { any }?
				if source.list.count == 0 then
					assert.equal(getmetatable(source) == EditorSpriteCache, false, `{label}: a chunk of nothing`)
					return nil
				end
				assert.equal(source.disposed, false, `{label}: a list out of use is drawn`)
				assert.equal(frame.transform, IDENTITY, `{label}: a list is moved`)
				local chunk = chunkOf(blocks, editor.renderer, source)
				local key = table.concat(chunk, " ")
				if steps[key] ~= nil and steps[key] ~= source then
					assert.equal(steps[key].disposed, true, `{label}: {key} was there before`)
				end
				steps[key] = source
				views += 1
				local view, m = want.views[views], frame.projection
				for i, at in { 1, 5, 7, 8 } do
					if view == nil or math.abs(m[at] - view[i]) > 1e-6 * math.max(1, math.abs(view[i])) then
						local is, should = frames.show({ m[1], m[5], m[7], m[8] }), frames.show(view)
						table.insert(failures, `{label}: {key} is seen through {is}, Java {should}`)
						break
					end
				end
				if lists[key] == nil then
					table.insert(failures, `{label}: Java didn't draw the list {key}`)
				else
					local why = frames.contents(vectors.names, source.list, lists[key])
					if why ~= nil then
						table.insert(failures, `{label}, the list {key}: {why}`)
					end
				end
				return chunk
			end)
			-- Java's recorder has no steps for the transform: it is looked at for each list, above, and at the end, below.
			local told = {}
			for _, step in got do
				if step[1] ~= "trans" then
					table.insert(told, step)
				end
			end
			table.insert(failures, frames.difference(label, told, want.drawn))
			assert.equal(views, #want.views, `{label}: lists`)
			if frameId % 2 == 0 then
				assert.equal(editor.renderer.recacheChunks.size, 0, `{label}: chunks to come`)
			end
			local at, trans, proj = Core.camera.position, Draw.trans().val, Draw.proj().val
			local after: { any } = {
				at.x,
				at.y,
				Core.camera.width,
				Core.camera.height,
				trans[7],
				trans[8],
				proj[1],
				proj[8],
				renderer.animateWater,
			}
			for i, value in want.after do
				after[i] = if type(value) == "number" and f32(value) == after[i] then value else after[i]
			end
			assert.equal(after, want.after, `{label}: what is left`)
			list:begin()
		end
		editor.renderer:dispose()
		for _, chunk in editor.renderer.chunks do
			assert.equal(chunk.disposed, true)
		end
	end)
	Groups.clear()
	Draw.shader()
	Draw.reset()
	Draw.z(0)
	Draw.sclField = scl
	drawn.teardownRenderer()
	if not ok then
		table.insert(failures, `{where}: {err}`)
	end
	return failures
end

return keep({ Core, Vars }, {
	["two maps are drawn as Java draws them, frame by frame"] = function()
		Vars.init()
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.state = GameState.new()
		local blocks: any
		local _, registered = listeners.capture(function()
			Vars.indexer = BlockIndexer.new()
			Vars.world = World.new()
			blocks = BlockRenderer.new()
		end)
		-- VectorsRenderers says why.
		FloorRenderer.growSprites = false
		listeners.add(registered)
		local failures: { string } = {}
		local ok, err = pcall(function()
			for i, map in vectors.maps do
				table.move(run(blocks, map, `map {i}`), 1, 1000, #failures + 1, failures)
			end
		end)
		listeners.remove(registered)
		FloorRenderer.growSprites = true
		assert.equal(ok, true, tostring(err))
		assert.equal(#failures, 0, `{#failures} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 12))}`)
	end,

	["a sprite cache is built once, then drawn"] = function()
		Core.batch = DrawList.new()
		local region = Sprites.atlas():find("router")
		local cache = EditorSpriteCache.new()
		assert.equal(cache:isEmpty(), true)
		local ok, err = pcall(cache.render, cache)
		assert.equal(
			{ ok, tostring(err):match("[%w]+Exception: .*") } :: { any },
			{
				false,
				"IllegalStateException: Cache is empty, call build() first.",
			} :: { any }
		)
		cache:draw(region, 1, 2, 0, 0, 8, 8, 0, 0)
		assert.equal(cache:isEmpty(), false)
		cache:build()
		ok, err = pcall(cache.draw, cache, region, 1, 2, 0, 0, 8, 8, 0, 0)
		assert.equal(
			{ ok, tostring(err):match("[%w]+Exception: .*") } :: { any },
			{
				false,
				"IllegalStateException: This cache is already built. Call #clear() before drawing new sprites.",
			} :: { any }
		)
		cache:dispose()
		assert.equal(cache.disposed, true)
	end,
})
