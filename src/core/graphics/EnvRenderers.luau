--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/EnvRenderers.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Blending.apply is the draw list's blending; the camera's margin.

-- What an environment draws over the world: the light, the rays and the drifting particles of one under water, and the
-- haze of a scorching one. init() gives them to Vars.renderer (addEnvRenderer), which runs them where a sector's rules
-- have the environment.
--
-- A host's Core.assets loads two textures for them, "sprites/rays.png" and "sprites/distortAlpha.png". The second's
-- parameters are a table of upstream's TextureParameter's fields.
local Blending = require("../arc/graphics/Blending")
local Color = require("../arc/graphics/Color")
local Core: any = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Env = require("../world/meta/Env")
local Fill = require("../arc/graphics/g2d/Fill")
local Layer = require("./Layer")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rand = require("../arc/math/Rand")
local Shaders = require("./Shaders")
local Texture = require("../arc/graphics/Texture")
local Time = require("../arc/util/Time")
local Vars: any = require("../Vars")
local Weather = require("../type/Weather")

local f32, imod, toInt = Num.f32, Num.imod, Num.toInt

local EnvRenderers = {}

function EnvRenderers.init()
	local waterColor = Color.valueOf("353982")
	local rand = Rand.new()

	Core.assets:load("sprites/rays.png", Texture).loaded = function(t: any)
		t:setFilter(Texture.TextureFilter.linear)
	end

	local particleColor = Color.valueOf("a7c1fa")
	local windSpeed, windAngle = f32(0.03), 45
	local windx = f32(Mathf.cosDeg(windAngle) * windSpeed)
	local windy = f32(Mathf.sinDeg(windAngle) * windSpeed)

	Vars.renderer:addEnvRenderer(Env.underwater, function()
		Draw.draw(Layer.light + 1, function()
			local camera = Core.camera
			Draw.color(waterColor, f32(0.4))
			local beside = camera.margin * 2
			Fill.rect(camera.position.x, camera.position.y, camera.width + beside, camera.height + beside)
			Draw.reset()

			local before = Draw.getBlend()
			Draw.blend(Blending.additive)
			Draw.blit(Shaders.caustics)
			Draw.blend(before)
		end)

		Draw.z(Layer.light + 2)

		local rays = 50
		local timeScale = 2000
		rand:setSeed(0)

		Draw.blend(Blending.additive)

		local t = f32(Time.time / timeScale)
		local tex = Core.assets:get("sprites/rays.png", Texture)
		local unitWidth, unitHeight = Vars.world:unitWidth(), Vars.world:unitHeight()
		local camera = Core.camera

		for _ = 1, rays do
			local offset = rand:random(0, 1)
			local time_ = f32(t + offset)

			local pos = toInt(time_)
			local life = math.fmod(time_, 1)
			local opacity = f32(f32(rand:random(f32(0.2), f32(0.7)) * Mathf.slope(life)) * f32(0.7))
			local x = math.fmod(f32(rand:random(0, unitWidth) + imod(pos, 100) * 753), unitWidth)
			local y = math.fmod(f32(rand:random(0, unitHeight) + imod(pos, 120) * 453), unitHeight)
			local rot = rand:range(7)
			local sizeScale = f32(1 + rand:range(f32(0.3)))

			local top = f32(f32(y + tex.height / 2) + f32(f32(f32(tex.height * f32(1.9)) * sizeScale) / 2))
			local topDst = f32(f32(camera.position.y + camera.height / 2) - top)
			local invDst = f32(topDst / 1000)
			opacity = Num.min(opacity, -invDst)

			if opacity > 0.01 then
				Draw.alpha(opacity)
				Draw.rect(
					Draw.wrap(tex),
					x,
					y + tex.height / 2,
					f32(tex.width * 2 * sizeScale),
					f32(tex.height * 2 * sizeScale),
					rot
				)
				Draw.color()
			end
		end

		-- suspended particles
		Draw.draw(Layer.weather, function()
			-- minmax size, density, wind vectors, minmax alpha, sinscl, sinmag
			Weather.drawParticles(
				Core.atlas:find("particle"),
				particleColor,
				f32(1.4),
				4,
				10000,
				1,
				1,
				windx,
				windy,
				0.5,
				1,
				30,
				80,
				1,
				7,
				false
			)
		end)

		Draw.blend()
	end)

	Core.assets:load("sprites/distortAlpha.png", Texture, {
		magFilter = Texture.TextureFilter.linear,
		minFilter = Texture.TextureFilter.mipMapLinearLinear,
		wrapU = Texture.TextureWrap["repeat"],
		wrapV = Texture.TextureWrap["repeat"],
		genMipMaps = true,
	})

	Vars.renderer:addEnvRenderer(Env.scorching, function()
		local tex = Core.assets:get("sprites/distortAlpha.png", Texture)

		-- TODO layer looks better? should not be conditional
		Draw.z(if Vars.state.rules.fog then Layer.fogOfWar + 1 else Layer.weather - 1)
		Weather.drawNoiseLayers(
			tex,
			Color.scarlet,
			1000,
			f32(0.24),
			f32(0.4),
			1,
			1,
			0,
			4,
			f32(-1.3),
			f32(0.7),
			f32(0.8),
			f32(0.9)
		)
		Draw.reset()
	end)
end

return EnvRenderers
