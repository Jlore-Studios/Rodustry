--!strict
-- Rodustry: original file (GPL-3.0).
-- FloorRenderer and BlockRenderer, with FrameBuffer, CacheBatch and CacheLayer's shader layers, against Java's by
-- renderers.json (tools/extract/VectorsRenderers.java, which says what is in it): four small worlds, each loaded, then
-- fourteen frames of it as it changes: floors, walls and buildings, damage, fog, the player's team, and the camera.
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

local function find(name: string): any
	local block = Vars.content:block(name)
	if not loaded[block] then
		loaded[block] = true
		block:loadIcon()
		block:load()
		-- VectorsRenderers.adjust.
		if name == "copper-wall" or name == "copper-wall-large" then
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
				assert.equal(source.disposed, false, "a list out of use is drawn")
				-- An empty one is as good as none: Java makes no draw call of it.
				if source.list.count > 0 then
					local chunk = chunkOf(scene, source)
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
	if got == nil or want == nil or got[1] ~= want[1] then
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

	local fogX, id, placing, destroyed = 14, 0, false, false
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
				return placing
			end,
			isBreaking = function()
				return false
			end,
			isRebuildSelecting = function()
				return false
			end,
		},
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
		none = function() end,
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
		newgame = function()
			rules.limitMapArea = false
			Events.fire(EventType.Trigger.newGame)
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
			placing, destroyed = frame.placing, number % 2 == 0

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
			floor:drawFloor()
			blocks:processBlocks()
			floor:beginDraw()
			floor:drawLayer(CacheLayer.walls)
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
return keep({ Core, Vars, Time, Mathf }, {
	["four worlds are drawn as Java draws them, frame by frame"] = function()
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
			for i, world in vectors.worlds do
				table.move(run(blocks, world, `world {i}`), 1, 1000, #failures + 1, failures)
			end
		end)
		listeners.remove(registered)
		FloorRenderer.growSprites = true
		assert.equal(ok, true, tostring(err))
		assert.equal(#failures, 0, `{#failures} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 12))}`)
	end,
})
