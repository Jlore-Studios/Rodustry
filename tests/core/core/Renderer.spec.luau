--!strict
-- Rodustry: original file (GPL-3.0).
-- The renderer's plain state (src/core/core/Renderer.luau) against Java's: the camera's scale and shake, a core's landing
-- and launch, and what it reads of the settings, step by step, from data/upstream/vectors/liquids-control.json
-- (tools/extract/VectorsLiquidsControl.java says what each step is).
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Color = require("../../../src/core/arc/graphics/Color") :: any
local Core = require("../../../src/core/arc/Core")
local EventType = require("../../../src/core/game/EventType") :: any
local Events = require("../../../src/core/arc/Events") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local Lod = require("../../../src/core/graphics/Lod")
local Mathf = require("../../../src/core/arc/math/Mathf") :: any
local Num = require("../../../src/core/java/Num")
local Renderer = require("../../../src/core/core/Renderer") :: any
local Settings = require("../../../src/core/arc/Settings") :: any
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")

local NULL = "null"
local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-control.json"), { null = NULL }).renderer
local float, bits = Num.intBitsToFloat, Num.floatToRawIntBits

local said: { any } = {}
local function say(...: any)
	table.insert(said, { ... })
end

local function hider(what: string): any
	return function()
		say(what)
	end
end

-- A renderer that notes when it draws, in a game whose input and screen are stand-ins.
local function renderer(): any
	Vars.init()
	Core.settings = Settings.new()
	Core.graphics = {
		width = 800,
		height = 600,
		getWidth = function(self: any): number
			return self.width
		end,
		getHeight = function(self: any): number
			return self.height
		end,
		clear = function(_: any, color: any)
			say("clear", color:rgba())
		end,
	}
	Vars.control = {
		input = {
			logicCutscene = false,
			logicCutsceneZoom = 0,
			config = { hideConfig = hider("hide config") },
			planConfig = { hide = hider("hide plan") },
			inv = { hide = hider("hide inventory") },
		},
	}
	local made = Renderer.new()
	made.minimap = { update = hider("minimap"), updateAll = hider("minimap all") }
	made.pixelator = { drawPixelate = hider("pixelate") }
	made.draw = function()
		say("draw", bits(Core.camera.position.x), bits(Core.camera.position.y))
	end
	Vars.renderer = made
	return made
end

local function lander(arg: any): any
	return {
		beginLaunch = function(_: any, launching: boolean)
			say("begin", launching)
		end,
		endLaunch = hider("end"),
		updateLaunch = hider("update"),
		launchDuration = function(): number
			return float(arg[1])
		end,
		zoomLaunch = function(): number
			return float(arg[2])
		end,
	}
end

local states = { GameState.State.paused, GameState.State.playing, GameState.State.menu }

local does: { [string]: (r: any, arg: any) -> () } = {
	shake = function(r, arg)
		r:shake(float(arg[1]), float(arg[2]))
	end,
	scale = function(r, arg)
		r:scaleCamera(float(arg))
	end,
	set = function(r, arg)
		r:setScale(float(arg))
	end,
	landing = function(r, arg)
		r:showLanding(lander(arg))
	end,
	launch = function(r, arg)
		r:showLaunch(lander(arg))
	end,
	cutscene = function(_, arg)
		Vars.control.input.logicCutscene = arg[1]
		Vars.control.input.logicCutsceneZoom = float(arg[2])
	end,
	setting = function(_, arg)
		Core.settings:put(arg[2], if arg[1] == 2 then float(arg[3]) else arg[3])
	end,
	state = function(_, arg)
		Vars.state.state = states[arg + 1]
	end,
	delta = function(_, arg)
		Time.delta = float(arg)
	end,
	screen = function(_, arg)
		Core.graphics.width, Core.graphics.height = arg[1], arg[2]
	end,
	camera = function(_, arg)
		Core.camera.position:set(float(arg[1]), float(arg[2]))
	end,
	update = function(r, arg)
		Mathf.rand:setSeed(arg)
		r:update()
	end,
}

return keep({ Core, Vars, Renderer, Lod }, {
	["its scale, its shake and its landings go as Java's do"] = function()
		local r = renderer()
		for i, step in java do
			local op = step[1]
			said = {}
			does[op](r, step[2])
			local at = `step {i}, {op}`
			local camera = Core.camera
			local landing = r:getLandTime() > 0
			assert.equal(said, step[3], `{at}: said`)
			assert.equal(
				{
					bits(r:getScale()),
					bits(r:getDisplayScale()),
					bits(r:minScale()),
					bits(r:maxScale()),
					bits(r:landScale()),
					bits(r:getLandTime()),
					if landing or op == "update" then bits(r:getLandTimeIn()) else 0,
					r:isLaunching(),
					r:isCutscene(),
					bits(r.weatherAlpha),
					{ bits(r.shakeIntensity), bits(r.shakeTime), bits(r.shakeReduction) },
					{ bits(camera.position.x), bits(camera.position.y), bits(camera.width), bits(camera.height) },
					{ bits(Renderer.unitLaserOpacity), bits(Renderer.laserOpacity), bits(Renderer.bridgeOpacity) },
					{
						r.animateWater,
						r.animateShields,
						r.drawStatus,
						r.enableEffects,
						r.drawDisplays,
						r.drawLight,
						r.showPings,
						r.showOtherBuildPlans,
						r.pixelate,
					},
					bits(Lod.alpha1),
					bits(Lod.alpha2),
				} :: { any },
				table.move(step, 4, #step, 1, {}),
				at
			)
		end
	end,

	["it starts as Java's does, and forgets its shake as the game is reset"] = function()
		local r = renderer()
		assert.equal({ r.minZoom, r.maxZoom, r.minZoomInGame, r.maxZoomInGame, r:getScale(), r:getDisplayScale() }, {
			1.5,
			6,
			0.5,
			6,
			4,
			4,
		})
		assert.equal({ r.drawWeather, r.drawDisplays, r.drawLight, r.showPings, r.showOtherBuildPlans }, {
			true,
			true,
			true,
			true,
			true,
		})
		assert.equal({ r.animateShields, r.animateWater, r.drawStatus, r.enableEffects, r.pixelate }, {
			false,
			false,
			false,
			false,
			false,
		})
		assert.equal({ Renderer.laserOpacity, Renderer.unitLaserOpacity, Renderer.bridgeOpacity }, { 0.5, 1, 0.75 })
		assert.equal(r:getLandTime(), 0)
		local clear = r.clearColor
		assert.equal({ clear.r, clear.g, clear.b, clear.a }, { 0, 0, 0, 1 })
		r:shake(5, 10)
		r.camShakeOffset:set(3, 4)
		assert.equal({ r.shakeIntensity, r.shakeTime, r.shakeReduction }, { 5, 10, 0.5 })
		Events.fire(EventType.ResetEvent.new())
		assert.equal({ r.shakeIntensity, r.shakeTime, r.shakeReduction }, { 0, 0, 0 })
		assert.equal({ r.camShakeOffset.x, r.camShakeOffset.y }, { 0, 0 })
	end,

	["a shake whose time is over has no strength left"] = function()
		local r = renderer()
		Vars.state.state = GameState.State.playing
		r.shakeIntensity = 5
		r:update()
		assert.equal(r.shakeIntensity, 0)
	end,

	["each frame starts with white as white"] = function()
		local r = renderer()
		local white = Color.white
		white:set(0.1, 0.2, 0.3, 0.4)
		r:update()
		local now = { white.r, white.g, white.b, white.a }
		white:set(1, 1, 1, 1)
		assert.equal(now, { 1, 1, 1, 1 })
	end,

	["it keeps what is added to it, and passes on what its parts do"] = function()
		local r = renderer()
		local function draw() end
		r:addEnvRenderer(5, draw)
		r:addCustomBackground("space", draw)
		assert.equal(r.envRenderers.size, 1)
		assert.equal(r.envRenderers:first().env, 5)
		assert.equal(r.envRenderers:first().renderer == draw, true)
		assert.equal(r.customBackgrounds:get("space") == draw, true)

		said = {}
		r.blocks = { updateDarkness = hider("darkness") }
		r:updateAllDarkness()
		r.bloom = { resume = hider("bloom resume"), dispose = hider("bloom dispose") }
		r:resume()
		Core.settings:put("bloom", true)
		r:resume()
		r:toggleBloom(true)
		r:toggleBloom(false)
		assert.equal(r.bloom, nil)
		r:toggleBloom(false)
		r:resume()
		Events.on(EventType.DisposeEvent, hider("dispose event"))
		r:dispose()
		assert.equal(said, {
			{ "darkness" },
			{ "minimap all" },
			{ "bloom resume" },
			{ "bloom dispose" },
			{ "dispose event" },
		})
	end,

	["what draws errors as not yet ported"] = function()
		local r = renderer()
		r.draw = nil
		for name, run in
			{
				rendering = function()
					r:init()
				end,
				screenshots = function()
					r:takeMapScreenshot()
				end,
				Bloom = function()
					r:toggleBloom(true)
				end,
				MinimapRenderer = function()
					Vars.state.state = GameState.State.playing
					r.minimap = nil
					r:update()
				end,
			} :: { [string]: () -> () }
		do
			assert.errors(run, `not yet ported ({name})`)
		end
		r.minimap = { update = function() end }
		assert.errors(function()
			r:update()
		end, "not yet ported (rendering)")
		Core.settings:put("pixelate", true)
		r.pixelator = nil
		assert.errors(function()
			r:update()
		end, "not yet ported (Pixelator)")
	end,
})
