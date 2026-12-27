--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/Renderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no OpenGL of its own; a host shows what is drawn.

-- Draws the game.
--
-- The translation:
-- - The statics (laserOpacity, unitLaserOpacity, bridgeOpacity) are this module's fields, which blocks read.
-- - A Renderer listens for ResetEvent for good, as Java's does: make one a game. It makes Core.camera.
-- - update() asks for no OpenGL errors: there is no OpenGL here.
-- - graphics.clear() and what draw() puts on the draw list (src/view/DrawList) are the host's to show.
-- - bubbles, splashes and fluidFrames are Luau arrays, from 1.
-- - What draw() runs at each layer is made once, by passes(), and not every frame.
-- - takeMapScreenshot() reads its picture by Core.graphics:readPixels, the host's, and writes it on Core.executor, which
--   is upstream's Vars.mainExecutor.
local Bloom = require("../arc/graphics/g2d/Bloom")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw") :: any
local Camera = require("../arc/graphics/Camera")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local FrameBuffer = require("../arc/graphics/gl/FrameBuffer")
local Layer = require("../graphics/Layer")
local Lod = require("../graphics/Lod")
local Log = require("../arc/util/Log")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local PerfCounter = require("./PerfCounter")
local Pixmap = require("../arc/graphics/Pixmap")
local PixmapIO = require("../arc/graphics/PixmapIO")
local Scl = require("../arc/scene/ui/layout/Scl")
local ScreenUtils = require("../arc/util/ScreenUtils")
local Seq = require("../arc/struct/Seq")
local Shaders = require("../graphics/Shaders") :: any
local Texture = require("../arc/graphics/Texture")
local TextureLoader = require("../arc/assets/loaders/TextureLoader") :: any
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local Throwable = require("../java/Throwable")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32
local writeu8 = buffer.writeu8
local Trigger = (EventType :: any).Trigger

-- Loaded as a Renderer is made: blocks read this module's fields, and these draw blocks.
local classes: any = nil
local function load()
	if classes == nil then
		classes = {
			BlockRenderer = (require :: any)("../graphics/BlockRenderer"),
			CacheLayer = (require :: any)("../graphics/CacheLayer"),
			DebugCollisionRenderer = (require :: any)("../graphics/DebugCollisionRenderer"),
			EnvRenderers = (require :: any)("../graphics/EnvRenderers"),
			FogRenderer = (require :: any)("../graphics/FogRenderer"),
			Groups = (require :: any)("../gen/Groups"),
			LightRenderer = (require :: any)("../graphics/LightRenderer"),
			Liquid = (require :: any)("../type/Liquid"),
			MapPreviewLoader = (require :: any)("../maps/MapPreviewLoader"),
			MinimapRenderer = (require :: any)("../graphics/MinimapRenderer"),
			OverlayRenderer = (require :: any)("../graphics/OverlayRenderer"),
			Pixelator = (require :: any)("../graphics/Pixelator"),
			PlanetRenderer = (require :: any)("../graphics/g3d/PlanetRenderer"),
		}
	end
end

local Renderer = {}
Renderer.__index = Renderer

export type Renderer = any

-- These are global variables, for headless access. Cached.
-- The port's: what draws the entities in place of Groups.draw:draw(). A client sets it (src/view/Pictures).
Renderer.drawGroup = nil :: ((group: any, draw: (any) -> ()) -> ())?
Renderer.laserOpacity = 0.5
Renderer.unitLaserOpacity = 1
Renderer.bridgeOpacity = f32(0.75)

local EnvRenderer = {}
EnvRenderer.__index = EnvRenderer
Renderer.EnvRenderer = EnvRenderer

-- env: the environment bitmask, which must match env exactly when and-ed. renderer: the rendering callback.
function EnvRenderer.new(env: number, renderer: () -> ()): any
	return setmetatable({ env = env, renderer = renderer }, EnvRenderer)
end

-- For each marker of the objectives that run.
local function eachMarker(run: (any) -> ())
	Vars.state.rules.objectives:eachRunning(function(obj: any)
		for _, marker in obj.markers do
			run(marker)
		end
	end)
end

-- What draw() hands to the batch, to be run at its layer. Each looks a renderer up as it runs, so one can be set later.
local function passes(self: Renderer): { [string]: () -> () }
	local all = {}
	function all.drawBackground()
		self:drawBackground()
	end
	function all.drawFloor()
		self.blocks.floor:drawFloor()
	end
	function all.drawShadows()
		self.blocks:drawShadows()
	end
	function all.drawWalls()
		self.blocks.floor:beginDraw()
		self.blocks.floor:drawLayer(classes.CacheLayer.walls)
	end
	function all.beginBlockbuild()
		Draw.shader(Shaders.blockbuild, true)
	end
	function all.endShader()
		Draw.shader(nil)
	end
	local function drawMarker(marker: any)
		if marker.world ~= -1 then
			marker:draw(if marker.autoscale then self.markerScale else 1)
		end
	end
	function all.drawMarkers()
		eachMarker(drawMarker)
		for _, marker in Vars.state.markers.worldMarkers do
			marker:draw(if marker.autoscale then self.markerScale else 1)
		end
	end
	local function lightMarker(marker: any)
		if marker.light ~= -1 then
			marker:drawLight(if marker.autoscale then self.markerScale else 1)
		end
	end
	function all.lightMarkers()
		eachMarker(lightMarker)
		for _, marker in Vars.state.markers.lightMarkers do
			marker:drawLight(if marker.autoscale then self.markerScale else 1)
		end
		Draw.reset()
	end
	function all.drawLights()
		self.lights:draw()
	end
	function all.drawDarkness()
		self.blocks:drawDarkness()
	end
	function all.capture()
		self.bloom:capture()
	end
	function all.render()
		self.bloom:render()
	end
	function all.drawBottom()
		self.overlays:drawBottom()
	end
	function all.beginEffect()
		self.effectBuffer:begin(Color.clear)
	end
	function all.endShield()
		self.effectBuffer:end_()
		self.effectBuffer:blit(Shaders.shield)
	end
	function all.endBuildBeam()
		self.effectBuffer:end_()
		self.effectBuffer:blit(Shaders.buildBeam)
	end
	function all.drawTop()
		self.overlays:drawTop()
	end
	function all.drawFog()
		self.fog:drawFog()
	end
	function all.drawLaunch()
		if self.launchAnimator == nil or self.landTime <= 0 then
			return
		end
		self.launchAnimator:drawLaunch()
	end
	return all
end

local function drawEntity(d: any)
	local batch = Core.batch
	if batch:own(d) then
		d:draw()
		batch:own(nil)
	end
end

function Renderer.construct(self: Renderer)
	load()
	self.blocks = classes.BlockRenderer.new()
	self.fog = classes.FogRenderer.new()
	self.minimap = classes.MinimapRenderer.new()
	self.overlays = classes.OverlayRenderer.new()
	self.lights = classes.LightRenderer.new()
	self.pixelator = classes.Pixelator.new()
	self.planets = nil

	self.bloom = nil
	self.backgroundBuffer = nil
	self.effectBuffer = FrameBuffer.new()
	self.animateShields = false
	self.animateWater = false
	self.drawWeather = true
	self.drawStatus = false
	self.enableEffects = false
	self.drawDisplays = true
	self.drawLight = true
	self.pixelate = false
	self.showPings = true
	self.showOtherBuildPlans = true
	self.weatherAlpha = 0
	-- minZoom = zooming out, maxZoom = zooming in, used by cutscenes
	self.minZoom = 1.5
	self.maxZoom = 6
	-- the same, used by actual gameplay zoom and regulated by settings
	self.minZoomInGame = 0.5
	self.maxZoomInGame = 6
	self.envRenderers = Seq.new()
	self.customBackgrounds = ObjectMap.new()
	self.bubbles, self.splashes = {}, {}
	self.fluidFrames = nil

	-- currently landing core, null if there are no cores or it has finished landing.
	self.launchAnimator = nil
	self.clearColor = Color.new(0, 0, 0, 1)
	-- target camera scale that is lerp-ed to
	self.targetscale = Scl.scl(4)
	-- current actual camera scale
	self.camerascale = self.targetscale
	-- starts at coreLandDuration, ends at 0. if positive, core is landing.
	self.landTime = 0
	-- intensity for screen shake
	self.shakeIntensity = 0
	-- reduction rate of screen shake
	self.shakeReduction = 0
	-- current duration of screen shake
	self.shakeTime = 0
	-- for landTime > 0: if true, core is currently *launching*, otherwise landing.
	self.launching = false
	-- Not upstream's, and a host's to set: what draws the map from far up (src/view/Overview).
	self.overview = nil :: (() -> ())?
	self.camShakeOffset = Vec2.new()
	-- How big a marker that scales itself is drawn this frame.
	self.markerScale = 1
	self.passes = passes(self)

	Core.camera = Camera.new()
	Shaders.init()

	Events.on(EventType.ResetEvent, function(_: any)
		self.shakeTime, self.shakeIntensity, self.shakeReduction = 0, 0, 0
		self.camShakeOffset:setZero()
	end)
end

function Renderer.new(): Renderer
	local self = setmetatable({}, Renderer)
	Renderer.construct(self)
	return self
end

function Renderer.shake(self: Renderer, intensity: number, duration: number)
	self.shakeIntensity = Num.max(self.shakeIntensity, Mathf.clamp(intensity, 0, 100))
	self.shakeTime = Num.max(self.shakeTime, duration)
	self.shakeReduction = f32(self.shakeIntensity / self.shakeTime)
end

function Renderer.addEnvRenderer(self: Renderer, mask: number, render: () -> ())
	self.envRenderers:add(EnvRenderer.new(mask, render))
end

function Renderer.addCustomBackground(self: Renderer, name: string, render: () -> ())
	self.customBackgrounds:put(name, render)
end

function Renderer.init(self: Renderer)
	self.planets = classes.PlanetRenderer.new()

	if Core.settings:getBool("bloom", true) then
		self:setupBloom()
	end

	classes.EnvRenderers.init()
	for i = 1, 16 do
		self.bubbles[i] = Core.atlas:find(`bubble-{i - 1}`)
	end
	for i = 1, 12 do
		self.splashes[i] = Core.atlas:find(`splash-{i - 1}`)
	end

	self:loadFluidFrames()

	Events.on(EventType.ClientLoadEvent, function(_: any)
		self:loadFluidFrames()
	end)

	Core.assets:load("sprites/clouds.png", Texture).loaded = function(t: any)
		t:setWrap(Texture.TextureWrap["repeat"])
		t:setFilter(Texture.TextureFilter.linear)
	end

	Events.on(EventType.WorldLoadEvent, function(_: any)
		-- reset background buffer on every world load, so it can be re-cached first render
		if self.backgroundBuffer ~= nil then
			self.backgroundBuffer:dispose()
			self.backgroundBuffer = nil
		end
	end)
end

function Renderer.loadFluidFrames(self: Renderer)
	self.fluidFrames = {}

	for i, name in { "liquid", "gas" } do
		local frames = {}
		for j = 1, classes.Liquid.animationFrames do
			frames[j] = Core.atlas:find(`fluid-{name}-{j - 1}`)
		end
		self.fluidFrames[i] = frames
	end
end

function Renderer.getFluidFrames(self: Renderer): { { any } }
	if self.fluidFrames == nil or self.fluidFrames[1][1].texture:isDisposed() then
		self:loadFluidFrames()
	end
	return self.fluidFrames
end

function Renderer.update(self: Renderer)
	local kept, state, camera, graphics = Core.settings, Vars.state, Core.camera, Core.graphics
	PerfCounter.render:begin()
	Color.white:set(1, 1, 1, 1)

	local baseTarget = self.targetscale
	local input = Vars.control.input

	if input.logicCutscene then
		baseTarget = Mathf.lerp(self.minZoom, self.maxZoom, input.logicCutsceneZoom)
	end

	local dest = Mathf.clamp(baseTarget, self:minScale(), self:maxScale())
	self.camerascale = Mathf.lerpDelta(self.camerascale, dest, f32(0.1))
	if Mathf.equal(self.camerascale, dest, f32(0.001)) then
		self.camerascale = dest
	end
	Renderer.unitLaserOpacity = f32(kept:getInt("unitlaseropacity") / 100)
	Renderer.laserOpacity = f32(kept:getInt("lasersopacity") / 100)
	Renderer.bridgeOpacity = f32(kept:getInt("bridgeopacity") / 100)
	self.animateWater = kept:getBool("animatedwater")
	self.animateShields = self.animateWater
	self.drawStatus = kept:getBool("blockstatus")
	self.enableEffects = kept:getBool("effects")
	self.drawDisplays = not kept:getBool("hidedisplays")
	self.maxZoomInGame = f32(kept:getFloat("maxzoomingamemultiplier", 1) * self.maxZoom)
	self.minZoomInGame = f32(self.minZoom / kept:getFloat("minzoomingamemultiplier", 1))
	self.drawLight = kept:getBool("drawlight", true)
	self.showPings = kept:getBool("showpings", true)
	self.showOtherBuildPlans = kept:getBool("showotherbuildplans", true)
	self.pixelate = kept:getBool("pixelate")

	-- don't bother drawing landing animation if core is null
	if self.launchAnimator == nil then
		self.landTime = 0
	end
	if self.landTime > 0 then
		if not state:isPaused() then
			self.launchAnimator:updateLaunch()
		end

		self.weatherAlpha = 0
		self.camerascale = self.launchAnimator:zoomLaunch()

		if not state:isPaused() then
			self.landTime = f32(self.landTime - Time.delta)
		end
	else
		self.weatherAlpha = Mathf.lerpDelta(self.weatherAlpha, 1, f32(0.08))
	end

	if self.launchAnimator ~= nil and self.landTime <= 0 then
		self.launchAnimator:endLaunch()
		self.launchAnimator = nil
	end

	camera.width = f32(graphics:getWidth() / self.camerascale)
	camera.height = f32(graphics:getHeight() / self.camerascale)

	Lod.update()

	if state:isMenu() then
		self.landTime = 0
		graphics:clear(Color.black)
	else
		self.minimap:update()
		Threads.slice()

		if self.shakeTime > 0 then
			local intensity = f32(f32(self.shakeIntensity * f32(kept:getInt("screenshake", 4) / 4)) * 0.75)
			self.camShakeOffset:setToRandomDirection():scl(Mathf.random(intensity))
			camera.position:add(self.camShakeOffset)
			self.shakeIntensity = f32(self.shakeIntensity - f32(self.shakeReduction * Time.delta))
			self.shakeTime = f32(self.shakeTime - Time.delta)
			self.shakeIntensity = Mathf.clamp(self.shakeIntensity, 0, 100)
		else
			self.camShakeOffset:setZero()
			self.shakeIntensity = 0
		end

		if self.pixelate then
			self.pixelator:drawPixelate()
		else
			self:draw()
		end

		camera.position:sub(self.camShakeOffset)
	end

	PerfCounter.render:end_()
end

function Renderer.updateAllDarkness(self: Renderer)
	self.blocks:updateDarkness()
	self.minimap:updateAll()
end

-- @return whether a launch/land cutscene is playing.
function Renderer.isCutscene(self: Renderer): boolean
	return self.landTime > 0
end

function Renderer.landScale(self: Renderer): number
	return if self.landTime > 0 then self.camerascale else 1
end

function Renderer.dispose(_self: Renderer)
	Events.fire(EventType.DisposeEvent.new())
end

function Renderer.resume(self: Renderer)
	if Core.settings:getBool("bloom") and self.bloom ~= nil then
		self.bloom:resume()
	end
end

function Renderer.setupBloom(self: Renderer)
	local ok, e = pcall(function()
		if self.bloom ~= nil then
			self.bloom:dispose()
			self.bloom = nil
		end
		-- Bloom(useBlending): a quarter of the screen, and no depth.
		local graphics = Core.graphics
		self.bloom = Bloom.new(graphics:getWidth() // 4, graphics:getHeight() // 4, false, true)
	end)
	if not ok then
		Core.settings:put("bloom", false)
		Vars.ui:showErrorMessage("@error.bloom")
		Log.errThrowable(Throwable.of(e))
	end
end

function Renderer.toggleBloom(self: Renderer, enabled: boolean)
	if enabled then
		if self.bloom == nil then
			self:setupBloom()
		end
	else
		if self.bloom ~= nil then
			self.bloom:dispose()
			self.bloom = nil
		end
	end
end

function Renderer.draw(self: Renderer)
	local camera, graphics, state, all = Core.camera, Core.graphics, Vars.state, self.passes
	Events.fire(Trigger.preDraw)
	classes.MapPreviewLoader.checkPreviews()

	camera:update()

	if camera.position.x ~= camera.position.x or camera.position.y ~= camera.position.y then
		camera.position:set(Vars.player)
	end

	graphics:clear(self.clearColor)
	Draw.reset()

	if self.animateWater or self.animateShields then
		self.effectBuffer:resize(graphics:getWidth(), graphics:getHeight())
	end

	Draw.proj(camera)

	self.blocks:checkChanges()
	Threads.slice()
	self.blocks:processBlocks()
	Threads.slice()

	Draw.sort(true)

	Events.fire(Trigger.draw)
	classes.MapPreviewLoader.checkPreviews()

	if Vars.renderer.pixelate then
		self.pixelator:register()
	end

	Draw.draw(Layer.background, all.drawBackground)
	if self.overview ~= nil then
		-- Not upstream's: from far up, a picture of the map (src/view/Overview).
		Draw.draw(Layer.background + 1, self.overview)
	end
	Draw.draw(Layer.floor, all.drawFloor)
	Draw.draw(Layer.block - 1, all.drawShadows)
	Draw.draw(f32(Layer.block - f32(0.09)), all.drawWalls)

	Draw.drawRange(Layer.blockBuilding, all.beginBlockbuild, all.endShader)

	-- render all matching environments
	for _, env in self.envRenderers do
		if bit32.band(env.env, state.rules.env) == env.env then
			env.renderer()
		end
	end

	-- draw objective markers
	self.markerScale = f32(4 / Vars.renderer:getDisplayScale())
	all.drawMarkers()
	Draw.reset()

	self.lights:add(all.lightMarkers)

	if state.rules.lighting and self.drawLight then
		Draw.draw(Layer.light, all.drawLights)
	end

	if Vars.enableDarkness then
		Draw.draw(Layer.darkness, all.drawDarkness)
	end

	if self.bloom ~= nil then
		self.bloom:resize(graphics:getWidth(), graphics:getHeight())
		self.bloom:setBloomIntensity(f32(f32(Core.settings:getInt("bloomintensity", 6) / 4) + 1))
		self.bloom.blurPasses = Core.settings:getInt("bloomblur", 1)
		Draw.draw(f32(Layer.bullet - f32(0.02)), all.capture)
		Draw.draw(f32(Layer.effect + f32(0.02)), all.render)
	end

	Vars.control.input:drawCommanded()

	Draw.draw(Layer.plans, all.drawBottom)

	if self.animateShields and Shaders.shield ~= nil then
		-- TODO would be nice if there were a way to detect if any shields or build beams actually *exist* before
		-- beginning/ending buffers, otherwise you're just blitting and swapping shaders for nothing
		Draw.drawRange(Layer.shields, 1, all.beginEffect, all.endShield)
		Draw.drawRange(Layer.buildBeam, 1, all.beginEffect, all.endBuildBeam)
	end

	Draw.reset()

	Draw.draw(Layer.overlayUI, all.drawTop)
	if state.rules.fog then
		Draw.draw(Layer.fogOfWar, all.drawFog)
	end
	Draw.draw(Layer.space, all.drawLaunch)
	if self.launchAnimator ~= nil then
		Draw.z(Layer.space)
		self.launchAnimator:drawLaunchGlobalZ()
		Draw.reset()
	end

	Events.fire(Trigger.drawOver)
	Threads.slice()
	self.blocks:drawBlocks()

	if Renderer.drawGroup ~= nil then
		Renderer.drawGroup(classes.Groups.draw, drawEntity)
	else
		classes.Groups.draw:draw(drawEntity)
	end

	if Core.settings:getBool("drawhitboxes") then
		classes.DebugCollisionRenderer.draw()
	end

	Draw.reset()
	Threads.slice()
	Draw.flush()
	Draw.sort(false)

	Events.fire(Trigger.postDraw)
end

function Renderer.drawBackground(self: Renderer)
	local assets, camera, rules = Core.assets, Core.camera, Vars.state.rules
	local planet = rules.planetBackground
	-- draw background only if there is no planet background with a skybox
	if rules.backgroundTexture ~= nil and (planet == nil or not planet.drawSkybox) then
		if not assets:isLoaded(rules.backgroundTexture, Texture) then
			local resolver: any = assets:getFileHandleResolver()
			local file = if type(resolver) == "function"
				then resolver(rules.backgroundTexture)
				else resolver:resolve(rules.backgroundTexture)

			-- don't draw invalid/non-existent backgrounds.
			if not file:exists() or not file:extEquals("png") then
				return
			end

			local parameter = TextureLoader.TextureParameter.new()
			parameter.wrapU, parameter.wrapV = Texture.TextureWrap.mirroredRepeat, Texture.TextureWrap.mirroredRepeat
			parameter.magFilter, parameter.minFilter = Texture.TextureFilter.linear, Texture.TextureFilter.linear
			assets:finishLoadingAsset(assets:load(rules.backgroundTexture, Texture, parameter))
		end

		local region = TextureRegion.new(assets:get(rules.backgroundTexture, Texture))
		region.u = 0
		region.v = 0

		local ratio = f32(camera.width / camera.height)
		local size = rules.backgroundScl

		region.u2 = size
		region.v2 = f32(size / ratio)

		local sx, sy = 0, 0

		if not Mathf.zero(rules.backgroundSpeed) then
			sx = f32(camera.position.x / rules.backgroundSpeed)
			sy = f32(camera.position.y / rules.backgroundSpeed)
		end

		region:scroll(f32(sx + rules.backgroundOffsetX), f32(-sy + rules.backgroundOffsetY))

		Draw.rect(region, camera.position.x, camera.position.y, camera.width, camera.height)
	end

	if planet ~= nil then
		local size = math.max(Core.graphics:getWidth(), Core.graphics:getHeight())

		local resized = false
		if self.backgroundBuffer == nil then
			resized = true
			self.backgroundBuffer = FrameBuffer.new(size, size)
		end

		if resized or self.backgroundBuffer:resizeCheck(size, size) then
			self.backgroundBuffer:begin(Color.clear)

			-- override some values
			planet.viewW = size
			planet.viewH = size
			planet.alwaysDrawAtmosphere = true
			planet.drawUi = false

			self.planets:render(planet)

			self.backgroundBuffer:end_()
		end

		local drawSize = Num.max(camera.width, camera.height)
		local picture = Draw.wrap(self.backgroundBuffer:getTexture())
		Draw.rect(picture, camera.position.x, camera.position.y, drawSize, -drawSize)
	end

	local callback = rules.customBackgroundCallback
	if callback ~= nil and self.customBackgrounds:containsKey(callback) then
		self.customBackgrounds:get(callback)()
	end
end

function Renderer.scaleCamera(self: Renderer, amount: number)
	self.targetscale = f32(self.targetscale * f32(f32(amount / 4) + 1))
	self:clampScale()
end

function Renderer.clampScale(self: Renderer)
	self.targetscale = Mathf.clamp(self.targetscale, self:minScale(), self:maxScale())
end

function Renderer.getDisplayScale(self: Renderer): number
	return self.camerascale
end

function Renderer.minScale(self: Renderer): number
	return Scl.scl(if Vars.control.input.logicCutscene then self.minZoom else self.minZoomInGame)
end

function Renderer.maxScale(self: Renderer): number
	return Mathf.round(Scl.scl(if Vars.control.input.logicCutscene then self.maxZoom else self.maxZoomInGame))
end

function Renderer.getScale(self: Renderer): number
	return self.targetscale
end

function Renderer.setScale(self: Renderer, scl: number)
	self.targetscale = scl
	self:clampScale()
end

function Renderer.isLaunching(self: Renderer): boolean
	return self.launching
end

function Renderer.getLandTime(self: Renderer): number
	return self.landTime
end

function Renderer.getLandTimeIn(self: Renderer): number
	if self.launchAnimator == nil then
		return 0
	end
	local fin = f32(self.landTime / self.launchAnimator:launchDuration())
	if not self.launching then
		fin = f32(1 - fin)
	end
	return fin
end

function Renderer.showLanding(self: Renderer, landCore: any)
	self.launchAnimator = landCore
	self.launching = false
	self.landTime = landCore:launchDuration()

	landCore:beginLaunch(false)
	self.camerascale = landCore:zoomLaunch()
end

function Renderer.showLaunch(self: Renderer, landCore: any)
	local input = Vars.control.input
	input.config:hideConfig()
	input.planConfig:hide()
	input.inv:hide()

	self.launchAnimator = landCore
	self.launching = true
	self.landTime = landCore:launchDuration()

	landCore:beginLaunch(true)
end

function Renderer.takeMapScreenshot(self: Renderer)
	local camera = Core.camera
	local w, h = Vars.world:width() * Vars.tilesize, Vars.world:height() * Vars.tilesize
	local memory = w * h * 4 // 1024 // 1024

	if Vars.checkScreenshotMemory and memory >= (if Vars.mobile then 65 else 120) then
		Vars.ui:showInfo("@screenshot.invalid")
		return
	end

	local ok, e = pcall(function()
		Lod.disable = true
		local buffer = FrameBuffer.new(w, h)

		self.drawWeather = false
		local vpW, vpH, px, py = camera.width, camera.height, camera.position.x, camera.position.y
		Vars.disableUI = true
		camera.width = w
		camera.height = h
		camera.position.x = f32(w / 2 + Vars.tilesize / 2)
		camera.position.y = f32(h / 2 + Vars.tilesize / 2)
		buffer:begin(Color.clear)
		self:draw()
		Draw.flush()
		local lines = ScreenUtils.getFrameBufferPixels(0, 0, w, h, true)
		buffer:end_()
		Vars.disableUI = false
		camera.width = vpW
		camera.height = vpH
		camera.position:set(px, py)
		self.drawWeather = true
		buffer:dispose()

		Core.executor:submit(function()
			for i = 0, w * h * 4 - 1, 4 do
				writeu8(lines, i + 3, 255)
			end
			local fullPixmap = Pixmap.new(w, h)
			fullPixmap.pixels = lines
			local file = Vars.screenshotDirectory:child(`screenshot-{Time.millis()}.png`)
			PixmapIO.writePng(file, fullPixmap)
			fullPixmap:dispose()
			Core.app:post(function()
				Vars.ui:showInfoFade(Core.bundle:format("screenshot", { file:toString() }))
			end)
			return nil
		end)
	end)
	Lod.disable = false
	if not ok then
		Log.errThrowable(Throwable.of(e))
		Vars.ui:showException("@screenshot.error", Throwable.of(e))
	end
end

return Renderer
