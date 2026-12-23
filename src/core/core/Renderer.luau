--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/Renderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the camera's scale and shake, a core's landing and launch, and the settings drawing reads.

-- Draws the game.
--
-- The translation:
-- - The statics (laserOpacity, unitLaserOpacity, bridgeOpacity) are this module's fields, which blocks read.
-- - A Renderer listens for ResetEvent for good, as Java's does: make one a game. It makes Core.camera.
-- - update() times nothing with PerfCounter and asks for no OpenGL errors: there is no OpenGL here.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": what draws. That is draw(), init(),
-- takeMapScreenshot() and bloom, and update()'s minimap and drawPixelate(). The renderers a Renderer has (blocks, fog,
-- minimap, overlays, lights, pixelator, planets) are nil until a host sets them. With a minimap and a draw() of its own a
-- host's Renderer can update.
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Camera = require("../arc/graphics/Camera")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Lod = require("../graphics/Lod")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32

local Renderer = {}
Renderer.__index = Renderer

export type Renderer = any

-- These are global variables, for headless access. Cached.
Renderer.laserOpacity = 0.5
Renderer.unitLaserOpacity = 1
Renderer.bridgeOpacity = f32(0.75)

local function notPorted(what: string): never
	error(`Renderer: not yet ported ({what})`, 3)
end

local EnvRenderer = {}
EnvRenderer.__index = EnvRenderer
Renderer.EnvRenderer = EnvRenderer

-- env: the environment bitmask, which must match env exactly when and-ed. renderer: the rendering callback.
function EnvRenderer.new(env: number, renderer: () -> ()): any
	return setmetatable({ env = env, renderer = renderer }, EnvRenderer)
end

function Renderer.construct(self: Renderer)
	self.blocks, self.fog, self.minimap, self.overlays, self.lights = nil, nil, nil, nil, nil
	self.pixelator, self.planets = nil, nil

	self.bloom = nil
	self.backgroundBuffer = nil
	self.effectBuffer = nil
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
	self.camShakeOffset = Vec2.new()

	Core.camera = Camera.new()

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

function Renderer.init(_self: Renderer)
	notPorted("rendering")
end

function Renderer.update(self: Renderer)
	local settings, state, camera, graphics = Core.settings, Vars.state, Core.camera, Core.graphics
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
	Renderer.unitLaserOpacity = f32(settings:getInt("unitlaseropacity") / 100)
	Renderer.laserOpacity = f32(settings:getInt("lasersopacity") / 100)
	Renderer.bridgeOpacity = f32(settings:getInt("bridgeopacity") / 100)
	self.animateWater = settings:getBool("animatedwater")
	self.animateShields = self.animateWater
	self.drawStatus = settings:getBool("blockstatus")
	self.enableEffects = settings:getBool("effects")
	self.drawDisplays = not settings:getBool("hidedisplays")
	self.maxZoomInGame = f32(settings:getFloat("maxzoomingamemultiplier", 1) * self.maxZoom)
	self.minZoomInGame = f32(self.minZoom / settings:getFloat("minzoomingamemultiplier", 1))
	self.drawLight = settings:getBool("drawlight", true)
	self.showPings = settings:getBool("showpings", true)
	self.showOtherBuildPlans = settings:getBool("showotherbuildplans", true)
	self.pixelate = settings:getBool("pixelate")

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
		if self.minimap == nil then
			notPorted("MinimapRenderer")
		end
		self.minimap:update()

		if self.shakeTime > 0 then
			local intensity = f32(f32(self.shakeIntensity * f32(settings:getInt("screenshake", 4) / 4)) * 0.75)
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
			if self.pixelator == nil then
				notPorted("Pixelator")
			end
			self.pixelator:drawPixelate()
		else
			self:draw()
		end

		camera.position:sub(self.camShakeOffset)
	end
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

function Renderer.toggleBloom(self: Renderer, enabled: boolean)
	if enabled then
		if self.bloom == nil then
			notPorted("Bloom")
		end
	else
		if self.bloom ~= nil then
			self.bloom:dispose()
			self.bloom = nil
		end
	end
end

function Renderer.draw(_self: Renderer)
	notPorted("rendering")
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

function Renderer.takeMapScreenshot(_self: Renderer)
	notPorted("screenshots")
end

return Renderer
