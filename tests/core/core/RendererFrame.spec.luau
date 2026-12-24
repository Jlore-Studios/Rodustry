--!strict
-- Rodustry: original file (GPL-3.0).
-- The frames that Renderer.draw() and Pixelator make, the map's picture and what init() leaves, against Java's by
-- liquids-frame.json (tools/extract/VectorsLiquidsFrame.java, which says what is in it). What the renderer has others
-- draw are stand-ins on both sides, which tell when they are asked: each has a spec of its own.
local assert = require("../../assert")
local AssetDescriptor = require("../../../src/core/arc/assets/AssetDescriptor") :: any
local Blending = require("../../../src/core/arc/graphics/Blending") :: any
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EntityGroup = require("../../../src/core/entities/EntityGroup") :: any
local EventType: any = require("../../../src/core/game/EventType")
local Events: any = require("../../../src/core/arc/Events")
local FrameBuffer: any = require("../../../src/core/arc/graphics/gl/FrameBuffer")
local Groups: any = require("../../../src/core/gen/Groups")
local Lod = require("../../../src/core/graphics/Lod")
local Log = require("../../../src/core/arc/util/Log") :: any
local MapPreviewLoader: any = require("../../../src/core/maps/MapPreviewLoader")
local Num = require("../../../src/core/java/Num")
local PlanetParams: any = require("../../../src/core/graphics/g3d/PlanetParams")
local Renderer: any = require("../../../src/core/core/Renderer")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Shaders: any = require("../../../src/core/graphics/Shaders")
local Sprites = require("../../../src/view/Sprites")
local Texture: any = require("../../../src/core/arc/graphics/Texture")
local TextureRegion: any = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local Threads = require("../../../src/core/arc/util/Threads")
local Tiles: any = require("../../../src/core/world/Tiles")
local Vars: any = require("../../../src/core/Vars")
local drawn = require("../../drawn")
local frames = require("../../frames")
local json = require("../../../tools/json")
local keep = require("../../keep")

local f32 = Num.f32
local Trigger = EventType.Trigger

local java: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/liquids-frame.json"))

-- What is told goes on the list where it is said, as {"told", what}: a stencil's step, which waits for nothing.
local function told(what: string)
	Core.batch:stencil(what)
end

local function tells(what: string): () -> ()
	return function()
		told(what)
	end
end

local function number(value: number): string
	local text = tostring(value)
	return if value % 1 == 0 then `{text}.0` else text
end

-- VectorsLiquidsFrame.mark.
local function mark(n: number)
	Draw.rect("plain", n, 2)
	Draw.color(n / 32, 0.5, 0.25, 1)
end

local function same(a: number, b: number): boolean
	return a == b or math.abs(a - b) <= 1e-6 * math.abs(b)
end

-- Two texts whose numbers are the same but for how they are written.
local function reads(got: string, want: string): boolean
	local a, b = string.split(got, " "), string.split(want, " ")
	if #a ~= #b then
		return false
	end
	for i, word in a do
		local x, y = tonumber(word), tonumber(b[i])
		if word ~= b[i] and not (x ~= nil and y ~= nil and same(x, y)) then
			return false
		end
	end
	return true
end

-- What is on the list, with Java's words where it says the same.
local function events(list: any, want: { any }): { any }
	local frame: any = frames.new(list)
	-- A buffer is known by its size.
	setmetatable(frame.buffers, {
		__index = function(_: any, texture: any): string?
			return if texture.name == "framebuffer" then `{texture.width} {texture.height}` else nil
		end,
	})
	local out = frames.events(frame)
	for i, event in out do
		local wanted = want[i]
		if event[1] == "stencil" then
			local text = event[2]
			local at = string.match(text, "^at (.*)$")
			local clear = string.match(text, "^clear (.*)$")
			if at ~= nil then
				out[i] = { "at", tonumber(at) } :: { any }
			elseif clear ~= nil then
				out[i] = { "clear", tonumber(clear) } :: { any }
			else
				local agrees = wanted ~= nil and wanted[1] == "told" and reads(text, wanted[2])
				out[i] = { "told", if agrees then wanted[2] else text }
			end
		end
		if out[i][1] == "at" and wanted ~= nil and wanted[1] == "at" and f32(out[i][2]) == f32(wanted[2]) then
			out[i][2] = wanted[2]
		end
	end
	return out
end

-- Files by name: one called "none" isn't there.
local function shelf(): any
	local textures: { [string]: any } = {}
	return {
		asked = {},
		getFileHandleResolver = function(): any
			return function(name: string): any
				return {
					exists = function(): boolean
						return string.sub(name, 1, 4) ~= "none"
					end,
					extEquals = function(_: any, ext: string): boolean
						return string.match(name, "%.(%w+)$") == ext
					end,
				}
			end
		end,
		isLoaded = function(_: any, name: string, type_: any): boolean
			assert.equal(type_ == Texture, true)
			return textures[name] ~= nil
		end,
		load = function(self: any, name: string, type_: any, p: any?): any
			assert.equal(type_ == Texture, true)
			local how = if p == nil then "" else ` {p.wrapU.name} {p.wrapV.name} {p.minFilter.name} {p.magFilter.name}`
			told(`assets.load {name}{how}`)
			local asked = AssetDescriptor.new(name, type_, p)
			table.insert(self.asked, asked)
			return asked
		end,
		finishLoadingAsset = function(_: any, asset: any)
			told(`assets.finishLoadingAsset {asset.fileName}`)
			textures[asset.fileName] = Texture.new(asset.fileName, 300, 200)
		end,
		get = function(_: any, name: string): any
			return textures[name]
		end,
	}
end

local function glow(): any
	return {
		resize = function(_: any, width: number, height: number)
			told(`bloom.resize {width} {height}`)
		end,
		setBloomIntensity = function(_: any, intensity: number)
			told(`bloom.setBloomIntensity {number(intensity)}`)
		end,
		capture = function(self: any)
			told(`bloom.capture {self.blurPasses}`)
		end,
		render = tells("bloom.render"),
	}
end

local function lander(): any
	return {
		drawLaunch = tells("launch.drawLaunch"),
		drawLaunchGlobalZ = function()
			told("launch.drawLaunchGlobalZ")
			mark(5)
		end,
	}
end

-- What the renderer has others draw.
local function standIns(renderer: any)
	local floor = {
		drawFloor = tells("floor.drawFloor"),
		beginDraw = tells("floor.beginDraw"),
		drawLayer = function(_: any, layer: any)
			told(`floor.drawLayer {layer == require("../../../src/core/graphics/CacheLayer").walls}`)
		end,
	}
	renderer.blocks = {
		floor = floor,
		checkChanges = tells("blocks.checkChanges"),
		processBlocks = function()
			told("blocks.processBlocks")
			mark(1)
		end,
		drawShadows = tells("blocks.drawShadows"),
		drawDarkness = tells("blocks.drawDarkness"),
		drawBlocks = function()
			told("blocks.drawBlocks")
			mark(2)
		end,
	}
	renderer.overlays = {
		drawBottom = tells("overlays.drawBottom"),
		drawTop = tells("overlays.drawTop"),
	}
	renderer.fog = { drawFog = tells("fog.drawFog") }
	renderer.lights = {
		add = function(self: any, run: () -> ())
			told("lights.add")
			self.added = run
		end,
		draw = function(self: any)
			told("lights.draw")
			self.added()
			mark(3)
		end,
	}
	renderer.planets = {
		render = function(_: any, p: any)
			told(`planets.render {p.viewW} {p.viewH} {p.alwaysDrawAtmosphere} {p.drawUi}`)
		end,
	}
end

local size = { width = 0, height = 0 }

-- Runs body(list, renderer) in a game with a renderer whose parts tell.
local function game(body: (any, any) -> ())
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.initWorld()
	Vars.headless = true
	local list = drawn.setupRenderer()
	-- At once, each runnable says its layer as its turn comes.
	local runnable = list.drawRunnable
	list.drawRunnable = function(self: any, run: () -> ())
		if self.sort and not self.flushing then
			local z = self.zField
			runnable(self, function()
				told(`at {z}`)
				run()
			end)
		else
			run()
		end
	end
	Core.settings = Settings.new()
	Scl.setProduct(1)
	Core.app = {
		post = function() end,
		isDesktop = function(): boolean
			return true
		end,
	}
	Core.assets = shelf()
	Core.graphics = {
		getWidth = function(): number
			return size.width
		end,
		getHeight = function(): number
			return size.height
		end,
		clear = function(_: any, color: any)
			told(`clear {Num.floatToRawIntBits(color:toFloatBits()) % 4294967296}`)
		end,
		readPixels = function(_: any, _: any, _: number, _: number, w: number, h: number): buffer
			return buffer.create(w * h * 4)
		end,
	}
	Vars.control = {
		input = {
			logicCutscene = false,
			drawCommanded = function()
				told("input.drawCommanded")
				mark(4)
			end,
		},
	}
	Vars.ui = {
		showInfo = function(_: any, text: string)
			told(`ui.showInfo {text}`)
		end,
		showException = function(_: any, text: string)
			told(`ui.showException {text}`)
		end,
		showErrorMessage = function(_: any, text: string)
			told(`ui.showErrorMessage {text}`)
		end,
	}
	local groups, check = Groups.draw, MapPreviewLoader.checkPreviews
	Groups.draw = EntityGroup.new({}, false, false)
	MapPreviewLoader.checkPreviews = tells("checkPreviews")

	-- Walls to see the hitboxes of.
	local world = Vars.world
	world:resize(5, 5)
	world:beginMapLoad()
	world.tiles:fill()
	world:endMapLoad()
	for i = 0, 24, 3 do
		world:tile(i % 5, i // 5):setBlock(Vars.content:block("stone-wall"))
	end
	Vars.headless = false
	local ok, why = xpcall(function()
		local renderer = Renderer.new()
		Vars.renderer = renderer
		standIns(renderer)
		for _, name in { "preDraw", "draw", "drawOver", "postDraw" } do
			Events.run(Trigger[name], tells(`event {name}`))
		end
		renderer:addCustomBackground("mine", function()
			told("custom")
			mark(30)
		end)
		body(list, renderer)
	end, debug.traceback)
	Groups.draw, MapPreviewLoader.checkPreviews = groups, check
	list.drawRunnable = nil
	Lod.disable = false
	Vars.disableUI, Vars.enableDarkness, Vars.mobile, Vars.checkScreenshotMemory = false, true, false, true
	Vars.headless = true
	Draw.reset()
	Draw.z(0)
	drawn.teardownRenderer()
	Core.assets = nil
	Vars.init()
	if not ok then
		error(why, 0)
	end
end

local function marker(id: number, from: any): any
	return {
		world = from[1],
		light = from[2],
		autoscale = from[3],
		draw = function(_: any, scale: number)
			told(`marker {id} {number(scale)}`)
			mark(6 + id)
		end,
		drawLight = function(_: any, scale: number)
			told(`light {id} {number(scale)}`)
			mark(6 + id)
		end,
	}
end

-- Gives the renderer and the game what a frame of Java's had.
local function prepare(renderer: any, now: any)
	local rules, camera = Vars.state.rules, Core.camera
	size.width, size.height = now.width, now.height
	camera.position:set(f32(now.x), f32(now.y))
	camera.width, camera.height = f32(now.w), f32(now.h)
	if now.lost == 0 then
		camera.position.x = 0 / 0
	elseif now.lost == 1 then
		camera.position.y = 0 / 0
	end
	Vars.player = { x = f32(now.playerX), y = f32(now.playerY) }
	function Vars.player.getX(self: any): number
		return self.x
	end
	function Vars.player.getY(self: any): number
		return self.y
	end
	renderer.animateWater, renderer.animateShields = now.water, now.shields
	renderer.drawLight, rules.lighting = now.drawLight, now.lighting
	Vars.enableDarkness, rules.fog = now.darkness, now.fog
	renderer.pixelate = now.pixelate
	renderer.targetscale, renderer.camerascale = f32(now.target), f32(now.scale)
	renderer.bloom = if now.bloom then glow() else nil
	Core.settings:clear()
	if now.set then
		Core.settings:put("bloomintensity", now.intensity)
		Core.settings:put("bloomblur", now.blur)
	end
	Core.settings:put("drawhitboxes", now.hitboxes)
	renderer.launchAnimator = if now.launch == 0 then nil else lander()
	renderer.landTime = if now.launch == 1 then 50 else 0

	rules.env = now.env
	renderer.envRenderers:clear()
	for mask = 0, 3 do
		renderer:addEnvRenderer(mask, function()
			told(`env {mask}`)
			if mask == 0 then
				for i, z in now.probes do
					Draw.z(f32(z))
					mark(10 + i - 1)
				end
			end
		end)
	end

	rules.objectives.all:clear()
	local id = 0
	local function markers(from: { any }): { any }
		local out = {}
		for i, each in from do
			out[i] = marker(id, each)
			id += 1
		end
		return out
	end
	for _, goal in now.goals do
		rules.objectives.all:add({
			markers = markers(goal[2]),
			qualified = function(): boolean
				return not goal[1]
			end,
		})
	end
	local onMap = Vars.state.markers
	for name, from in { worldMarkers = now.worldMarkers, lightMarkers = now.lightMarkers } do
		onMap[name]:clear()
		if name == "lightMarkers" then
			id = 8
		else
			id = 6
		end
		onMap[name]:addAll(Seq.new(markers(from)))
	end

	Groups.draw:clear()
	for i, thing in now.things do
		Groups.draw:add({
			x = f32(thing[1]),
			y = f32(thing[2]),
			remove = function() end,
			clipSize = function(): number
				return f32(thing[3])
			end,
			draw = function()
				told(`entity {i - 1}`)
				mark(20 + i - 1)
			end,
		})
	end

	rules.backgroundTexture = now.picture
	rules.backgroundScl, rules.backgroundSpeed = f32(now.scl), f32(now.speed)
	rules.backgroundOffsetX, rules.backgroundOffsetY = f32(now.offsetX), f32(now.offsetY)
	rules.planetBackground = nil
	if now.planet ~= 0 then
		rules.planetBackground = PlanetParams.new()
		rules.planetBackground.drawSkybox = now.planet == 1
		-- It is drawn without them, whatever it says.
		rules.planetBackground.drawUi = true
	end
	rules.customBackgroundCallback = if now.custom == 0 then nil elseif now.custom == 1 then "mine" else "missing"
end

local function begin(list: any)
	list:begin()
	Draw.reset()
	Draw.blend()
	Draw.z(0)
end

local function after(renderer: any): { any }
	local camera, effect = Core.camera, renderer.effectBuffer
	return {
		camera.position.x,
		camera.position.y,
		camera.width,
		camera.height,
		renderer.targetscale,
		effect:getWidth(),
		effect:getHeight(),
		renderer.backgroundBuffer == nil,
	} :: { any }
end

local function sameAfter(label: string, got: { any }, want: { any })
	assert.equal(#got, #want, label)
	for i, value in got do
		local should = if type(value) == "number" then f32(drawn.number(want[i])) else want[i]
		local is = value == should
			or type(value) == "number" and (f32(value) == should or value ~= value and should ~= should)
		assert.equal(is, true, `{label}, {i}: {value}, Java {want[i]}`)
	end
end

local function names(regions: { any }): { string }
	local out = {}
	for i, region in regions do
		out[i] = region.name
	end
	return out
end

return keep({ Core, Vars, Events, Log, Shaders }, {
	["it makes its parts, and the shaders they draw with"] = function()
		Vars.init()
		drawn.setupRenderer()
		local init, shaders = Shaders.init, 0
		Shaders.init = function()
			shaders += 1
		end
		local renderer = Renderer.new()
		Shaders.init = init
		for name, class in
			{
				blocks = require("../../../src/core/graphics/BlockRenderer") :: any,
				fog = require("../../../src/core/graphics/FogRenderer") :: any,
				minimap = require("../../../src/core/graphics/MinimapRenderer") :: any,
				overlays = require("../../../src/core/graphics/OverlayRenderer") :: any,
				lights = require("../../../src/core/graphics/LightRenderer") :: any,
				pixelator = require("../../../src/core/graphics/Pixelator") :: any,
			}
		do
			assert.equal(rawequal(getmetatable(renderer[name]), class), true, name)
		end
		assert.equal(shaders, 1)

		-- The small buffer that the pixelator fills the screen with keeps its pixels' edges, and goes with it.
		local texture = renderer.pixelator.buffer:getTexture()
		assert.equal(texture:getMinFilter() == Texture.TextureFilter.nearest, true)
		assert.equal(texture:getMagFilter() == Texture.TextureFilter.nearest, true)
		-- However little is seen, it is two by two.
		Vars.renderer = renderer
		Vars.control = { input = { logicCutscene = false } }
		Core.graphics = {
			getWidth = function(): number
				return 800
			end,
			getHeight = function(): number
				return 600
			end,
		}
		Core.camera.width, Core.camera.height = 1, 1
		renderer.draw = function() end
		renderer.pixelator:drawPixelate()
		renderer.pixelator.buffer:end_()
		assert.equal({ renderer.pixelator.buffer:getWidth(), renderer.pixelator.buffer:getHeight() }, { 2, 2 })

		texture = renderer.pixelator.buffer:getTexture()
		assert.equal(texture:isDisposed(), false)
		renderer.pixelator:dispose()
		assert.equal(texture:isDisposed(), true)
		drawn.teardownRenderer()
	end,

	["a frame draws what Java's does, in its order and on its layers"] = function()
		game(function(list, renderer)
			for f, now in java.frames do
				local label = `frame {f}`
				prepare(renderer, now)
				begin(list)
				if renderer.pixelate then
					renderer.pixelator:drawPixelate()
				else
					-- A host may let its screen's next frame go by wherever nothing is half done (Threads.slice): it is the same frame.
					local drawing, waits = coroutine.create(function()
						renderer:draw()
					end), 0
					Threads.setSlice(function()
						waits += 1
						coroutine.yield()
					end)
					repeat
						local went, fault = coroutine.resume(drawing)
						if not went then
							Threads.setSlice(nil)
							error(debug.traceback(drawing, tostring(fault)), 0)
						end
					until coroutine.status(drawing) == "dead"
					Threads.setSlice(nil)
					assert.truthy(waits >= 4, `it could wait {waits} times`)
				end
				-- Nothing of the frame is left over: this is drawn at once.
				mark(31)
				list:finish()
				assert.equal(frames.difference(label, events(list, now.drawn), now.drawn), nil)
				sameAfter(label, after(renderer), now.after)
				assert.equal(Draw.getBlend() == Blending.normal, true, label)
			end
			assert.equal(#java.frames, 60)
		end)
	end,

	["a picture of the map is drawn as Java's is, and leaves the camera where it was"] = function()
		game(function(list, renderer)
			-- As the last frame left the game.
			for _, now in java.frames do
				size.width, size.height = now.width, now.height
			end
			local before = java.frames[#java.frames]
			prepare(renderer, before)
			renderer.effectBuffer:resize(java.shots[1].after[6], java.shots[1].after[7])
			renderer.backgroundBuffer = FrameBuffer.new(math.max(size.width, size.height), 1)
			renderer.backgroundBuffer:resize(math.max(size.width, size.height), math.max(size.width, size.height))
			for i, now in java.shots do
				local label = `picture {i}`
				Vars.mobile, Vars.checkScreenshotMemory = now.mobile, now.checked
				Vars.world.tiles = if now.size == 5 then Vars.world.tiles else Tiles.new(now.size, now.size)
				Core.camera.position:set(10, 20)
				Core.camera.width, Core.camera.height = 300, 200
				Core.settings:clear()
				renderer.landTime = 0
				-- Upstream's Pixelator would end a buffer here that it never began.
				renderer.pixelate = false
				begin(list)
				local want = now.drawn
				local dispose, gone = FrameBuffer.dispose, 0
				FrameBuffer.dispose = function(self: any)
					gone += 1
					dispose(self)
				end
				local logger, executor = Log.logger, Core.executor
				Log.logger = function() end
				-- Java's has nothing to write its file with, and says so.
				Core.executor = nil
				renderer:takeMapScreenshot()
				Log.logger, Core.executor = logger, executor
				FrameBuffer.dispose = dispose
				assert.equal(gone, if #want == 1 then 0 else 1, label)
				list:finish()
				assert.equal(frames.difference(label, events(list, want), want), nil)
				sameAfter(label, after(renderer), now.after)
				assert.equal({ renderer.drawWeather, Vars.disableUI, Lod.disable }, now.left, label)
			end

			-- One that can't be drawn says so.
			Vars.mobile = false
			Vars.world.tiles = Tiles.new(5, 5)
			local logged, during = 0, nil :: any
			Log.logger = function()
				logged += 1
			end
			renderer.draw = function()
				during = { Lod.disable, Vars.disableUI, renderer.drawWeather }
				error("nothing to draw with")
			end
			begin(list)
			renderer:takeMapScreenshot()
			renderer.draw = nil
			assert.equal(during, { true, true, false })
			assert.equal({ Lod.disable, logged }, { false, 1 } :: { any })
			local shown = frames.events(frames.new(list))
			assert.equal(shown[#shown], { "stencil", "ui.showException @screenshot.error" })
		end)
	end,

	["init makes and loads what Java's does"] = function()
		game(function(list)
			local want = java.init
			Core.atlas = Sprites.atlas()
			Core.assets = shelf()
			Core.settings:clear()
			Vars.player = { team = require("../../../src/core/game/Team").sharded }
			local renderer = Renderer.new()
			Vars.renderer = renderer
			begin(list)
			local function said(run: () -> ()): { any }
				begin(list)
				run()
				list:finish()
				return events(list, {})
			end
			assert.equal(
				said(function()
					renderer:init()
				end),
				want.told
			)
			assert.equal(
				getmetatable(renderer.planets),
				require("../../../src/core/graphics/g3d/PlanetRenderer") :: any
			)

			-- Bloom that is asked for again, turned off, can't be made, and can.
			local first = renderer.bloom
			assert.equal(first ~= nil, want.blooms[1])
			assert.equal({ first.glowWidth, first.glowHeight }, { size.width // 4, size.height // 4 })
			assert.equal({ first.hasDepth, first.blending }, { false, true })
			renderer:toggleBloom(true)
			assert.equal(rawequal(renderer.bloom, first), want.blooms[2])
			renderer:toggleBloom(false)
			assert.equal(renderer.bloom == nil, want.blooms[3])
			local graphics = Core.graphics
			Core.graphics = {}
			local logged = 0
			Log.logger = function()
				logged += 1
			end
			assert.equal(
				said(function()
					renderer:toggleBloom(true)
				end),
				want.failed
			)
			assert.equal(logged, 1)
			Core.graphics = graphics
			assert.equal(renderer.bloom == nil and not Core.settings:getBool("bloom", true), want.blooms[4])
			renderer:toggleBloom(true)
			assert.equal(renderer.bloom ~= nil, want.blooms[5])

			-- One that is set up again takes the place of the last, which is let go of.
			local gone = 0
			renderer.bloom.dispose = function()
				gone += 1
			end
			local last = renderer.bloom
			renderer:setupBloom()
			assert.equal(gone, 1)
			assert.equal(renderer.bloom ~= nil and not rawequal(renderer.bloom, last), true)
			Core.graphics = {}
			renderer:setupBloom()
			Core.graphics = graphics
			assert.equal(renderer.bloom, nil)

			assert.equal(names(renderer.bubbles), want.bubbles)
			assert.equal(names(renderer.splashes), want.splashes)
			assert.equal({ names(renderer.fluidFrames[1]), names(renderer.fluidFrames[2]) }, want.fluid)
			local masks = {}
			for i, env in renderer.envRenderers do
				masks[i + 1] = env.env
			end
			assert.equal(masks, want.masks)
			for _, asked in Core.assets.asked do
				if asked.fileName == "sprites/clouds.png" then
					local clouds = Texture.new("clouds", 8, 8)
					asked.loaded(clouds)
					local wrap, min, mag =
						clouds:getUWrap().name, clouds:getMinFilter().name, clouds:getMagFilter().name
					assert.equal(wrap, clouds:getVWrap().name)
					assert.equal({ { "told", `wrap {wrap} {wrap}` }, { "told", `filter {min} {mag}` } }, want.clouds)
				end
			end

			-- A world drops the picture behind the last one.
			Vars.world.tiles = Tiles.new(0, 0)
			local behind = FrameBuffer.new(8, 8)
			renderer.backgroundBuffer = behind
			Events.fire(EventType.WorldLoadEvent.new())
			assert.equal(renderer.backgroundBuffer == nil and behind:getTexture():isDisposed(), want.dropped)
			Events.fire(EventType.WorldLoadEvent.new())
			local before = renderer.fluidFrames
			assert.equal(rawequal(renderer:getFluidFrames(), before), want.kept)
			Events.fire(EventType.ClientLoadEvent.new())
			assert.equal(not rawequal(renderer.fluidFrames, before), want.again)
			renderer.fluidFrames = nil
			assert.equal(#renderer:getFluidFrames(), want.made)
			renderer.fluidFrames[1][1] = TextureRegion.new(behind:getTexture())
			assert.equal(names(renderer:getFluidFrames()[1])[1] == names(before[1])[1], want.disposed)
		end)
	end,
})
