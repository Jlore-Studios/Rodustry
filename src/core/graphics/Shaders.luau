--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Shaders.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a shader is its name and parameters, which the host draws by; no GLSL.

-- The shaders the game draws with, by name: what the drawing code sets on them, for the host to draw by. The programs
-- themselves, their uniforms and their noise textures are Gl's.
--
-- A draw list keeps a shader by the draw that used it (DrawList.shader). The ones whose parameters change from draw to
-- draw (blockbuild, build, armor and light) give it a copy: capture() is what apply() is upstream, which hands the
-- parameters to Gl as the draw goes out.
--
-- The translation:
--   - They are made as the module loads, since they need no Gl; init() makes them anew. Upstream's are null on a server.
--   - shockwave is left out: upstream has it disabled.
local Color = require("../arc/graphics/Color")
local Num = require("../java/Num")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local Vec3 = require("../arc/math/geom/Vec3")

local f32 = Num.f32

local Shaders = {} :: { [string]: any }

-- A shader named for its fragment program. Its other fields are its parameters.
local Shader = {}
Shader.__index = Shader

local function shader(name: string, parameters: { [string]: any }?): any
	local self: any = parameters or {}
	self.name = name
	return setmetatable(self, Shader)
end

local Captured = setmetatable({}, Shader)
Captured.__index = Captured

-- A shader a draw list keeps a copy of: what its parameters are now.
function Captured.capture(self: any): any
	local copy = {}
	for key, value in self do
		copy[key] = if getmetatable(value :: any) == Color then (value :: any):cpy() else value
	end
	return setmetatable(copy, Shader)
end

local function captured(name: string, parameters: { [string]: any }): any
	return setmetatable(shader(name, parameters) :: any, Captured)
end

-- A liquid's or space's surface, over the effect buffer. noise is the texture it moves over it (textureName()).
local function surface(name: string, noise: string): any
	return shader(name, { noise = noise })
end

local function lightDir(): any
	return Vec3.new(1, 1, 1):nor()
end

function Shaders.init()
	Shaders.mesh = shader("mesh")
	-- alpha changes the opacity of *everything*, while the provided batch color only changes the outline
	Shaders.blockbuild = captured("blockbuild", { progress = 0, alpha = 1, region = TextureRegion.new(), time = 0 })
	Shaders.shield = shader("shield")
	Shaders.fog = shader("fog")
	Shaders.buildBeam = shader("buildbeam")
	Shaders.build = captured("unitbuild", { progress = 0, time = 0, color = Color.new(), region = nil })
	Shaders.armor = captured("unitarmor", { progress = 0, time = 0, region = nil })
	Shaders.darkness = shader("darkness")
	Shaders.light = captured("light", { ambient = Color.new(f32(0.01), f32(0.01), f32(0.04), f32(0.99)) })
	Shaders.water = surface("water", "noise")
	Shaders.arkycite = surface("arkycite", "noise")
	Shaders.mud = surface("mud", "noise")
	Shaders.tar = surface("tar", "noise")
	Shaders.slag = surface("slag", "noise")
	Shaders.cryofluid = surface("cryofluid", "noise")
	Shaders.space = surface("space", "space")
	Shaders.caustics = surface("caustics", "caustics")
	Shaders.planet = shader("planet", {
		lightDir = lightDir(),
		ambientColor = Color.white:cpy(),
		camDir = Vec3.new(),
		camPos = Vec3.new(),
		emissive = false,
		planet = nil,
	})
	Shaders.clouds = shader("clouds", {
		lightDir = lightDir(),
		ambientColor = Color.white:cpy(),
		camDir = Vec3.new(),
		alpha = 1,
		planet = nil,
	})
	Shaders.planetGrid = shader("planetgrid", { mouse = Vec3.new() })
	Shaders.atmosphere = shader("atmosphere", { camera = nil, planet = nil })
	Shaders.unlit = shader("unlit")
	Shaders.unlitWhite = shader("unlitwhite")
	Shaders.screenspace = shader("screenspace")
end

Shaders.init()

return Shaders
