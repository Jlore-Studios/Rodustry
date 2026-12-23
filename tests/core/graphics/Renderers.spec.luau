--!strict
-- Rodustry: original file (GPL-3.0).
-- FloorRenderer and BlockRenderer, with FrameBuffer, CacheBatch and CacheLayer's shader layers, against Java's by
-- renderers.json (tools/extract/VectorsRenderers.java, which says what is in it): five small worlds, each loaded, then
-- twenty frames of it as it changes: floors, walls and buildings, damage, fog, the player's team, and the camera.
-- One renderer draws them all, as the game's does, so what is left of a world shows in the next.
-- Everything that reaches the screen or a frame buffer is compared in order, and so is what each chunk's list holds.
local assert = require("../../assert")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local BlockRenderer = require("../../../src/core/graphics/BlockRenderer")
local BuildingCacheLayer = require("../../../src/core/graphics/BuildingCacheLayer")
local CacheLayer = require("../../../src/core/graphics/CacheLayer")
local Color = require("../../../src/core/arc/graphics/Color")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local DrawList = require("../../../src/view/DrawList")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local FloorRenderer = require("../../../src/core/graphics/FloorRenderer")
local FrameBuffer = require("../../../src/core/arc/graphics/gl/FrameBuffer")
local GameState: any = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local Lod = require("../../../src/core/graphics/Lod")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Sprites = require("../../../src/view/Sprites")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/renderers.json"))

local loaded: { [any]: boolean } = {}
local atlas: any = nil
-- The filters of the shadows' and the darkness's textures, after each world is loaded.
local filters: { string } = {}

local function find(name: string): any
	local block = Vars.content:block(name)
	if not loaded[block] then
		loaded[block] = true
		block:loadIcon()
		block:load()
		-- VectorsRenderers.adjust.
		if name == "battery" then
			block.drawCached = true
		elseif name == "arkyic-boulder" or name == "salt" then
			block.emitLight, block.lightRadius, block.lightClipSize = true, 30, 60
			block.lightColor, block.obstructsLight = Color.new(1, 0.75, 0.25, 0.5), false
		elseif name == "dirt" then
			block.emitLight, block.forceDrawLight, block.lightRadius, block.lightClipSize = true, true, 20, 40
			block.lightColor = Color.new(0.25, 1, 0.5, 0.5)
		elseif name == "ore-lead" or name == "sand-floor" then
			block.obstructsLight = true
		elseif name == "pebbles" then
			block.obstructsLight = false
		elseif name == "conveyor" then
			block.visualRotationOffset = 15
		elseif name == "copper-wall" or name == "copper-wall-large" then
			block.drawCached, block.drawDynamic = true, false
		elseif name == "titanium-wall" then
			block.drawCached, block.buildingCacheLayer = true, BuildingCacheLayer.under
		elseif name == "ore-scrap" then
			block.emitLight, block.lightRadius, block.lightClipSize = true, 24, 48
			block.lightColor = Color.new(0.5, 0.25, 1, 0.5)
		elseif name == "metal-floor-2" then
			block.variantRegions[1] = Core.atlas:find("router")
		end
	end
	return block
end

local function show(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local out = {}
	for i, item in value do
		out[i] = show(item)
	end
	return `[{table.concat(out, " ")}]`
end

type Scene = {
	list: any,
	blocks: any,
	buffers: { [any]: string },
	projection: any,
	noted: { number },
	lists: { [string]: any },
	checked: { [any]: any },
	-- The chunk of every step that was ever drawn, and those that were out of use at the end of a frame.
	steps: { [any]: { any } },
	gone: { [any]: boolean },
}

-- Which chunk a step draws: "floor" or "blocks", its place and its layer.
local function chunkOf(scene: Scene, step: any): { any }
	for x, column in scene.blocks.floor.cache do
		for y, layers in column do
			for i, mesh in layers do
				if mesh == step then
					return { "floor", x - 1, y - 1, i - 1 }
				end
			end
		end
	end
	for x, column in scene.blocks.cacheChunks do
		for y, chunk in column do
			for i, cache in if chunk then chunk.caches else {} do
				if cache == step then
					return { "blocks", x - 1, y - 1, i - 1 }
				end
			end
		end
	end
	error("a list that is no chunk's")
end

-- What is on the frame's list, written as VectorsRenderers writes it, and the lists it draws, by their chunk.
local function events(scene: Scene): ({ any }, { [string]: any })
	local list = scene.list
	local out: { any }, lists: { [string]: any } = {}, {}
	local targets = { "screen" }
	for i = 0, list.count - 1 do
		local kind, source = list:kind(i), list:source(i)
		if kind == DrawList.PROJECTION then
			scene.projection = source.val
		elseif kind == DrawList.BLIT then
			table.insert(out, { "blit", scene.buffers[source.texture] or "?", source.shader.name })
		elseif kind == DrawList.CALL then
			if source.name == "bufferBegin" then
				local name = scene.buffers[source.buffer:getTexture()]
				table.insert(targets, name)
				table.insert(out, { "target", name })
				if source.clear ~= nil then
					local packed = Num.floatToRawIntBits(source.clear:toFloatBits()) % 4294967296
					table.insert(out, { "clear", packed } :: { any })
				end
			elseif source.name == "bufferEnd" then
				table.remove(targets)
				table.insert(out, { "target", targets[#targets] })
			elseif source.name == "list" then
				assert.equal(scene.gone[source], nil, "a list out of use is drawn")
				-- An empty one is as good as none: Java makes no draw call of it.
				if source.list.count > 0 then
					local chunk = table.clone(scene.steps[source] or chunkOf(scene, source))
					scene.steps[source] = table.clone(chunk)
					lists[table.concat(chunk, " ")] = source
					if chunk[1] == "blocks" then
						table.insert(chunk, list:layer(i))
					end
					table.insert(out, chunk)
				end
			else
				table.insert(out, { source.name })
			end
		else
			local m, noted = scene.projection, scene.noted
			if m ~= nil and not (m[1] == noted[1] and m[5] == noted[2] and m[7] == noted[3] and m[8] == noted[4]) then
				scene.noted = { m[1], m[5], m[7], m[8] }
				table.insert(out, { "proj", m[1], m[5], m[7], m[8] } :: { any })
			end
			local command = drawn.command(list, i)
			command[2] = scene.buffers[source] or command[2]
			local shader = list:shader(i)
			table.insert(out, if shader == nil then command else { "shaded", shader.name, command } :: { any })
		end
	end
	assert.equal(targets, { "screen" }, "a frame buffer is left open")
	return out, lists
end

local function same(got: any, want: any): boolean
	if got ~= nil and want ~= nil and want[1] == "p" then
		-- A white pixel: x, y, color and layer.
		return drawn.unlike(
			got,
			{ "r", "white", want[2], want[3], 0, 0, 1, 1, 0, want[4], 0, want[5], "normal", 0.25, 0.25, 0.75, 0.75 }
		) == nil
	elseif got == nil or want == nil or got[1] ~= want[1] then
		return false
	elseif got[1] == "shaded" then
		return got[2] == want[2] and same(got[3], want[3])
	elseif got[1] == "r" or got[1] == "q" then
		return drawn.unlike(got, want) == nil
	end
	for k = 1, math.max(#got, #want) do
		local equal = if got[1] == "proj" and k > 1 then drawn.near(got[k], want[k]) else got[k] == want[k]
		if not equal then
			return false
		end
	end
	return true
end

local function compare(failures: { string }, where: string, got: { any }, want: { any })
	for i = 1, math.max(#got, #want) do
		if not same(got[i], want[i]) then
			table.insert(failures, `{where}, step {i}: got {show(got[i])}, Java {show(want[i])} ({#got} and {#want})`)
			return
		end
	end
end

-- What a chunk's list holds, against Java's mesh of it: every sprite's name, and the corners of some.
local function contents(list: any, want: any): string?
	local names = want.names
	if list.count ~= #names then
		return `{list.count} sprites, Java {#names}`
	end
	for i = 0, list.count - 1 do
		local name = vectors.names[names[i + 1] + 1]
		if list:source(i).name ~= name then
			return `sprite {i} is {list:source(i).name}, Java {name}`
		end
	end
	local some, at = want.some, 0
	for i = 0, list.count - 1, want.every do
		for n = 0, 3 do
			local x, y, color, u, v = list:corner(i, n)
			local a, b, c, d, e = table.unpack(some, at + 1, at + 5)
			at += 5
			local near = math.abs(x - a) < 0.012 and math.abs(y - b) < 0.012
			-- The page is 8192 pixels, and a texture coordinate on it 16 bits.
			if not near or color ~= c or math.abs(u - d) > 0.01 or math.abs(v - e) > 0.01 then
				local name = list:source(i).name
				return `sprite {i} ({name}), corner {n}: {x} {y} {color} {u} {v}, Java {a} {b} {c} {d} {e}`
			end
		end
	end
	assert.equal(at, #some)
	return nil
end

local function run(blocks: any, world: any, worldName: string): { string }
	local list = drawn.setupRenderer()
	atlas = atlas or Sprites.atlas()
	Core.atlas = atlas
	local scl, rules = Draw.sclField, Vars.state.rules
	Draw.sclField = 1 / atlas:find("scale_marker").width

	local fogX, id, doing, destroyed = 14, 0, 0, false
	local minimap: { any } = {}
	local renderer = Vars.renderer
	renderer.drawStatus = true
	renderer.effectBuffer = FrameBuffer.new()
	renderer.minimap = {
		updateAll = function()
			table.insert(minimap, { "all" })
		end,
		update = function(_: any, tile: any)
			table.insert(minimap, { "tile", tile.x, tile.y } :: { any })
		end,
		updatePixel = function(_: any, tile: any)
			table.insert(minimap, { "pixel", tile.x, tile.y } :: { any })
		end,
	}
	Vars.fogControl = {
		isDiscovered = function(): boolean
			return true
		end,
		isVisibleTile = function(_: any, team: any, x: number, _y: number): boolean
			return not rules.fog or team == nil or team:isAI() or math.clamp(x, 0, world.width - 1) >= fogX
		end,
	}
	local team = Team.sharded
	Vars.player = {
		team = function()
			return team
		end,
	}
	Vars.control = {
		input = {
			isPlacing = function()
				return doing == 1
			end,
			isBreaking = function()
				return doing == 2
			end,
			isRebuildSelecting = function()
				return doing >= 3
			end,
		},
	}
	Core.scene = {
		hasKeyboard = function()
			return doing == 4
		end,
	}
	Core.settings = {
		getBool = function(_: any, name: string): boolean
			return name == "destroyedblocks" and destroyed
		end,
	}
	rules.fog, rules.staticFog = world.fog, false
	rules.limitMapArea = world.limit
	rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 6, 3, 40, 14

	renderer.blocks = blocks
	local scene: Scene = {
		list = list,
		blocks = blocks,
		buffers = {},
		projection = nil,
		noted = { 0, 0, 0, 0 },
		lists = {},
		checked = {},
		steps = {},
		gone = {},
	}
	local failures: { string } = {}

	local function put(x: number, y: number, name: string, teamId: number, rotation: number)
		local tile = Vars.world:tile(x, y)
		tile:setBlock(find(name), Team.get(teamId), rotation)
		if tile.build ~= nil then
			id += 1
			tile.build.id = id
		end
	end

	local edits: { [string]: (...any) -> () } = {
		floor = function(x, y, name)
			Vars.world:tile(x, y):setFloor(find(name):asFloor())
		end,
		overlay = function(x, y, name)
			Vars.world:tile(x, y):setOverlay(find(name))
		end,
		block = put,
		hurt = function(x, y, health)
			Vars.world:build(x, y).health = f32(health)
		end,
		fog = function(on, x)
			rules.fog, fogX = on, x
		end,
		team = function(to)
			team = Team.get(to)
		end,
		shadows = function(buildings, terrain)
			blocks:updateShadows(buildings, terrain)
		end,
		shadow = function(x, y, buildings, terrain)
			blocks:updateShadowTile(Vars.world:tile(x, y))
			blocks:processShadows(buildings, terrain)
		end,
		newgame = function(limited)
			rules.limitMapArea = limited
			Events.fire(EventType.Trigger.newGame)
		end,
		building = function(x, y)
			blocks:updateShadow(Vars.world:build(x, y))
		end,
		forget = function(x, y)
			Vars.world:build(x, y).wasVisible = false
		end,
		reload = function(all, bare)
			if all then
				blocks:reload()
			else
				blocks.floor:reload(bare)
			end
		end,
		plan = function(x, y, name, rotation)
			Team.sharded:data().plans:addLast(Teams.BlockPlan.new(x, y, rotation, find(name), nil))
		end,
	}

	-- What was drawn since the last time, against Java's.
	local function check(where: string, want: { any }, told: { any })
		list:finish()
		scene.buffers = {
			[blocks.shadows:getTexture()] = "shadows",
			[blocks.dark:getTexture()] = "dark",
			[renderer.effectBuffer:getTexture()] = "effect",
		}
		local got, lists = events(scene)
		compare(failures, where, got, want)
		for _, entry in told do
			scene.lists[entry.list] = entry
		end
		for key, step in lists do
			local entry = scene.lists[key]
			if entry == nil then
				table.insert(failures, `{where}: Java didn't draw the list {key}`)
			elseif scene.checked[step] ~= entry then
				scene.checked[step] = entry
				local why = contents(step.list, entry)
				if why ~= nil then
					table.insert(failures, `{where}, the list {key}: {why}`)
				end
			end
		end
		-- A list is out of use once its chunk has another, and not before.
		for step in scene.steps do
			if step.disposed == (pcall(chunkOf, scene, step)) then
				table.insert(failures, `{where}: a list is {if step.disposed then "" else "not "}disposed of`)
			end
			scene.gone[step] = step.disposed or nil
		end
		list:begin()
	end

	local ok, err = pcall(function()
		Vars.headless = true
		blocks.cracks = {}
		for size = 1, BlockRenderer.maxCrackSize do
			blocks.cracks[size] = {}
			for i = 0, BlockRenderer.crackRegions - 1 do
				blocks.cracks[size][i + 1] = atlas:find(`cracks-{size}-{i}`)
			end
		end
		local tiles = Vars.world:resize(world.width, world.height)
		Vars.world:beginMapLoad()
		tiles:fill()
		for i, cell in world.cells do
			local tile = Vars.world:tile(Num.idiv(i - 1, world.height), Num.imod(i - 1, world.height))
			local overlay, wall = Num.idiv(cell, 10) % 10, Num.idiv(cell, 100)
			tile:setFloor(find(world.floors[cell % 10 + 1]):asFloor())
			if overlay ~= 0 and tile:floor().supportsOverlay then
				tile:setOverlay(find(vectors.overlays[overlay]))
			end
			if wall ~= 0 then
				tile:setBlock(find(vectors.walls[wall]))
			end
		end
		for _, entry in world.puts do
			put(table.unpack(entry, 2))
		end
		Draw.reset()
		Draw.z(0)
		list:begin()
		Vars.world:endMapLoad()
		check(`{worldName}, loading`, world.loaded, {})

		for _, buffer in { blocks.shadows, blocks.dark } do
			table.insert(filters, buffer:getTexture():getMinFilter().name)
			table.insert(filters, buffer:getTexture():getMagFilter().name)
		end
		Vars.headless = false
		for number, frame in world.frames do
			Draw.reset()
			Draw.z(0)
			for _, edit in frame.edits do
				edits[edit[1]](table.unpack(edit, 2))
			end
			for _, link in frame.links do
				Vars.world:build(link[1], link[2]):configureAny(link[3])
			end
			local camera = Core.camera
			camera.position:set(f32(frame.camera[1]), f32(frame.camera[2]))
			camera:resize(f32(frame.camera[3]), f32(frame.camera[4]))
			camera:update()
			Time.delta, Time.time, Time.globalTime = f32(frame.delta), f32(frame.now), f32(frame.globalNow)
			renderer.animateWater, renderer.drawLight = frame.water, frame.light
			renderer.effectBuffer:resize(frame.effect, 90)
			Vars.state:set(if frame.paused then GameState.State.paused else GameState.State.playing)
			doing, destroyed = frame.doing, number % 2 == 0
			rules.lighting, renderer.drawStatus, Lod.l2 = frame.lighting, frame.status, frame.near

			Draw.reset()
			Draw.z(0)
			Draw.proj(camera)
			local floor = blocks.floor
			for i = 0, frame.under - 1 do
				local x, y = camera.position.x + i * 20, camera.position.y
				floor:drawUnderwater(function()
					Draw.rect("router", x, y)
				end)
			end
			blocks:checkChanges()
			floor:drawFloor(frame.process, frame.bare)
			blocks:processBlocks()
			floor:beginDraw()
			floor:drawLayer(CacheLayer.walls, frame.late)
			blocks:drawDarkness()
			blocks:drawShadows()
			blocks:drawBlocks()
			list:call({ name = "lights" })
			drawn.lights()
			check(`{worldName}, frame {number}`, frame.drawn, frame.lists)

			if show(minimap) ~= show(frame.minimap) then
				table.insert(
					failures,
					`{worldName}, frame {number}: the minimap is told {#minimap}, Java's {#frame.minimap}`
				)
			end
			table.clear(minimap)
			local data = 0
			for _, tile in Vars.world.tiles do
				data += (tile.data % 256) * (tile:pos() % 97 + 1)
			end
			if data ~= frame.data then
				table.insert(
					failures,
					`{worldName}, frame {number}: the tiles' data come to {data}, Java's {frame.data}`
				)
			end
			assert.equal(blocks.updateFloors.size, #frame.vents)
			for i, vent in frame.vents do
				local state = blocks.updateFloors:get(i - 1)
				if state.tile.x ~= vent[1] or state.tile.y ~= vent[2] or not drawn.near(state.data, vent[3]) then
					table.insert(
						failures,
						`{worldName}, frame {number}: the vent {i} is {state.data}, Java {show(vent)}`
					)
				end
			end
			Groups.effect:clear()
		end
	end)
	Groups.clear()
	Team.sharded:data().plans:clear()
	Draw.shader()
	Draw.reset()
	Draw.z(0)
	Draw.sclField = scl
	drawn.teardownRenderer()
	if not ok then
		table.insert(failures, `{worldName}: {err}`)
	end
	return failures
end
-- What no frame shows, on the last world.
local function unseen(blocks: any)
	drawn.setupRenderer()
	Core.atlas = atlas
	Vars.player = {
		team = function()
			return Team.sharded
		end,
	}
	local ok, err = pcall(function()
		-- Three chunks have room in a SpriteCache, until one of the last cache's is cached anew: its buffer's limit is
		-- then what is used (SpriteCache.endCache), and getSpriteCapacity() reads the limit.
		local function cache(x: number, y: number): number
			blocks:cacheChunk(0, x, y)
			return blocks.cacheChunks[x + 1][y + 1].spriteCacheIndices[1]
		end
		blocks:reload()
		assert.equal({ cache(0, 0), cache(1, 0), cache(2, 0), cache(0, 1) }, { 0, 0, 0, 1 })
		assert.equal({ cache(0, 0), cache(1, 1) }, { 0, 1 }, "one of an earlier cache changes nothing")
		assert.equal({ cache(1, 1), cache(2, 1) }, { 1, 2 }, "one of the last cache closes it")
		blocks:reload()
		assert.equal(cache(2, 1), 0, "a world starts over")

		-- A change has the blocks on screen found again if it is within three tiles of the camera's edge.
		local camera = Core.camera
		camera.position:set(200, 100)
		camera:resize(160, 80)
		local function near(x: number, y: number): boolean
			blocks.lastCamX, blocks.lastCamY = 25, 12
			blocks:invalidateTile({ x = x, y = y })
			return blocks.lastCamX == -99 and blocks.lastCamY == -99
		end
		assert.equal(
			{ near(25 + 13, 12), near(25 - 13, 12), near(25 + 14, 12), near(25 - 14, 12) },
			{ true, true, false, false }
		)
		assert.equal(
			{ near(25, 12 + 8), near(25, 12 - 8), near(25, 12 + 9), near(25, 12 - 9) },
			{ true, true, false, false }
		)

		blocks.lastCamX, blocks.lastCamY = 25, 12
		Vars.world:tile(25 + 13, 12):setBlock(find("white-tree"))
		assert.equal(blocks.lastCamX, -99, "a block set there")

		-- A chunk that isn't on screen waits until it is.
		blocks.chunksToDrawSet:clear()
		blocks.dirtyChunks:clear()
		blocks:cacheChunk(1, 0, 0)
		blocks:recacheBuilding(BuildingCacheLayer.normal, { x = 3, y = 3 })
		assert.equal(blocks.cacheChunks[1][1].dirty[BuildingCacheLayer.normal.ordinal + 1], true)
		assert.equal(blocks.dirtyChunks.size, 0)
		blocks.chunksToDrawSet:add(0)
		blocks:recacheBuilding(BuildingCacheLayer.normal, { x = 3, y = 3 })
		assert.equal(blocks.dirtyChunks:contains(0), true)
		blocks:recacheBuilding(BuildingCacheLayer.normal, { x = -31, y = 3 })
		blocks:recacheBuilding(BuildingCacheLayer.normal, { x = 3, y = 60 })
		assert.equal(blocks.dirtyChunks.size, 1)
	end)
	drawn.teardownRenderer()
	assert.equal(ok, true, tostring(err))
end

return keep({ Core, Vars, Time, Mathf }, {
	["what is underwater is drawn with Java's blending"] = function()
		local blend: any = FloorRenderer.underwaterBlend
		assert.equal({ blend.src, blend.dst, blend.srcAlpha, blend.dstAlpha }, vectors.blend)
	end,

	["five worlds are drawn as Java draws them, frame by frame"] = function()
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
		table.clear(filters)
		listeners.add(registered)
		local failures: { string } = {}
		local ok, err = pcall(function()
			for i, world in vectors.worlds do
				table.move(run(blocks, world, `world {i}`), 1, 1000, #failures + 1, failures)
			end
			unseen(blocks)
		end)
		listeners.remove(registered)
		FloorRenderer.growSprites = true
		Lod.l2 = true
		assert.equal(ok, true, tostring(err))
		assert.equal(filters, vectors.filters)
		assert.equal(#failures, 0, `{#failures} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 12))}`)
	end,
})
