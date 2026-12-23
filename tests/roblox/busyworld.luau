--!strict
-- Rodustry: original file (GPL-3.0).
-- A game with much to draw, for the specs of roblox/client/render and tools/frame: the port's own server runs it
-- (src/api/World), a base of conveyors, drills, turrets and walls between two rivers, with units of two teams that
-- fight in front of it, and the port's own renderers draw it into a real draw list.
--
-- frame() draws in the order of Renderer.draw (upstream's), which isn't ported yet.
local BlockRenderer = require("../../src/core/graphics/BlockRenderer")
local CacheLayer = require("../../src/core/graphics/CacheLayer")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../../src/view/DrawList")
local EventType = require("../../src/core/game/EventType")
local Events = require("../../src/core/arc/Events")
local FogRenderer = require("../../src/core/graphics/FogRenderer")
local FrameBuffer = require("../../src/core/arc/graphics/gl/FrameBuffer")
local Groups: any = require("../../src/core/gen/Groups")
local Layer = require("../../src/core/graphics/Layer")
local LightRenderer = require("../../src/core/graphics/LightRenderer")
local Lod = require("../../src/core/graphics/Lod")
local Renderer: any = require("../../src/core/core/Renderer")
local Shaders: any = require("../../src/core/graphics/Shaders")
local Sprites = require("../../src/view/Sprites")
local Team = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local World = require("../../src/api/World")

local busyworld = {}

local SIZE = 90

local function map(): any
	local blocks: { any } = { { block = "core-foundation", x = 30, y = 45 } }
	local ground: { any } = {
		{ x = 0, y = 0, x2 = SIZE - 1, y2 = 8, floor = "deep-water" },
		{ x = 0, y = 9, x2 = SIZE - 1, y2 = 11, floor = "shallow-water" },
		{ x = 0, y = 12, x2 = SIZE - 1, y2 = 60, floor = "grass" },
		{ x = 12, y = 20, x2 = 20, y2 = 40, floor = "darksand" },
		{ x = 14, y = 22, x2 = 19, y2 = 38, overlay = "ore-copper" },
		{ x = 40, y = 20, x2 = 47, y2 = 30, overlay = "ore-lead" },
	}
	local function put(block: string, x: number, y: number, rotation: number?, team: string?)
		table.insert(blocks, { block = block, x = x, y = y, rotation = rotation, team = team })
	end
	-- Drills on both sides of conveyors that lead to the core.
	for y = 22, 36, 2 do
		put("mechanical-drill", 14, y)
		put("mechanical-drill", 17, y)
	end
	for y = 22, 44 do
		put("conveyor", 16, y, 1)
	end
	for x = 16, 28 do
		put("titanium-conveyor", x, 45, 0)
	end
	for x = 40, 46, 2 do
		put("mechanical-drill", x, 22)
		put("mechanical-drill", x, 25)
	end
	for x = 33, 47 do
		put("conveyor", x, 24, 2)
	end
	for y = 24, 42 do
		put("conveyor", 32, y, 1)
	end
	-- Power.
	for x = 20, 27 do
		for y = 50, 55 do
			put("solar-panel", x, y)
		end
	end
	for x = 20, 28, 4 do
		put("power-node", x, 49)
	end
	for x = 34, 40, 2 do
		put("silicon-smelter", x + (x - 34) // 2, 50)
	end
	-- The front.
	for y = 14, 58 do
		put("titanium-wall", 60, y)
		put("copper-wall", 61, y)
	end
	for y = 16, 56, 4 do
		put("duo", 57, y)
		put("hail", 58, y)
	end
	for y = 18, 54, 9 do
		put("lancer", 55, y)
		put("mender", 53, y)
	end
	put("force-projector", 50, 40)
	-- Rock on the map's edge.
	for x = 0, SIZE - 1 do
		for y = 61, SIZE - 1 do
			put("stone-wall", x, y, 0, "derelict")
		end
	end
	return { width = SIZE, height = SIZE, floor = "stone", ground = ground, blocks = blocks }
end

export type Busy = { list: any, renderer: any, world: World.World, close: () -> () }

-- The game, with units: count of each side. width and height are the screen's, in pixels.
function busyworld.new(count: number, width: number, height: number, rules: { [string]: any }?): Busy
	local world = World.create({
		map = map(),
		rules = rules or { waveTimer = false },
		seed = 7,
	})
	local before = {
		batch = Core.batch,
		atlas = Core.atlas,
		camera = Core.camera,
		graphics = Core.graphics,
		headless = Vars.headless,
		renderer = Vars.renderer,
		player = Vars.player,
		control = Vars.control,
	}
	Core.atlas = Sprites.atlas()
	local list = DrawList.new()
	Core.batch = list
	-- The rest of it is the server's: how long a frame is.
	Core.graphics = setmetatable({
		getWidth = function(): number
			return width
		end,
		getHeight = function(): number
			return height
		end,
		getDensity = function(): number
			return 1
		end,
		getFrameId = function(): number
			return 1
		end,
	}, { __index = before.graphics })
	Vars.headless = false
	Shaders.init()
	Vars.content:load()
	local renderer = Renderer.new()
	renderer.blocks = BlockRenderer.new()
	renderer.fog = FogRenderer.new()
	renderer.lights = LightRenderer.new()
	renderer.minimap = { update = function() end, updatePixel = function() end, updateAll = function() end }
	renderer.effectBuffer = FrameBuffer.new()
	renderer.animateShields, renderer.animateWater, renderer.drawStatus = true, true, true
	Vars.renderer = renderer
	renderer.enableEffects = true
	local function no(): boolean
		return false
	end
	Vars.control = {
		-- Silent: any call does nothing.
		sound = setmetatable({}, {
			__index = function(): any
				return function() end
			end,
		}),
		input = { isPlacing = no, isBreaking = no, isRebuildSelecting = no },
	}
	Vars.player = { team = Team.sharded, unit = nil, x = 0, y = 0, name = "one", locale = "en" }
	list:begin()
	Events.fire(EventType.ClientLoadEvent.new())
	Events.fire(EventType.WorldLoadEvent.new())

	local types = { "dagger", "mace", "flare", "crawler", "horizon", "nova" }
	for i = 0, count - 1 do
		local kind = Vars.content:unit(types[i % #types + 1])
		kind:spawn(Team.sharded, (62 + i // 20 * 2) * 8, (16 + i % 20 * 2) * 8)
		kind:spawn(Team.crux, (76 + i // 20 * 2) * 8, (16 + i % 20 * 2) * 8)
	end
	return {
		list = list,
		renderer = renderer,
		world = world,
		close = function()
			Core.batch, Core.atlas, Core.camera, Core.graphics =
				before.batch, before.atlas, before.camera, before.graphics
			Vars.headless, Vars.renderer, Vars.player = before.headless, before.renderer, before.player
			Vars.control = before.control
			world:close()
		end,
	}
end

-- Runs the game for a tick, as a client's, with its effects.
function busyworld.step(busy: Busy)
	busy.world:step(1)
end

-- Draws a frame, seen from x, y in world units, at so many pixels to one. The list is finished: begin() the next one
-- as soon as it has been read.
function busyworld.frame(busy: Busy, x: number, y: number, scale: number)
	local list, renderer, camera = busy.list, busy.renderer, Core.camera
	local blocks, rules = renderer.blocks, Vars.state.rules
	renderer.camerascale = scale
	camera.position:set(x, y)
	camera:resize(Core.graphics.getWidth() / scale, Core.graphics.getHeight() / scale)
	Lod.update()
	Draw.reset()
	renderer.effectBuffer:resize(Core.graphics.getWidth(), Core.graphics.getHeight())
	Draw.proj(camera)
	blocks:checkChanges()
	blocks:processBlocks()
	Draw.sort(true)
	Draw.draw(Layer.floor, function()
		blocks.floor:drawFloor()
	end)
	Draw.draw(Layer.block - 1, function()
		blocks:drawShadows()
	end)
	Draw.draw(Layer.block - 0.09, function()
		blocks.floor:beginDraw()
		blocks.floor:drawLayer(CacheLayer.walls)
	end)
	if rules.lighting then
		Draw.draw(Layer.light, function()
			renderer.lights:draw()
		end)
	end
	Draw.draw(Layer.darkness, function()
		blocks:drawDarkness()
	end)
	Draw.drawRange(Layer.shields, 1, function()
		renderer.effectBuffer:begin(require("../../src/core/arc/graphics/Color").clear)
	end, function()
		renderer.effectBuffer:end_()
		renderer.effectBuffer:blit(Shaders.shield)
	end)
	Draw.reset()
	if rules.fog then
		Draw.draw(Layer.fogOfWar, function()
			renderer.fog:drawFog()
		end)
	end
	blocks:drawBlocks()
	Groups.draw:draw(function(entity: any)
		entity:draw()
	end)
	Draw.reset()
	Draw.flush()
	Draw.sort(false)
	list:finish()
end

return busyworld
