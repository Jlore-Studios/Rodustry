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
-- The planets' (planet, clouds, planetGrid and atmosphere) are drawn with meshes, which take a copy of a shader's
-- uniforms (arc/graphics/gl/Shader). Their apply() sets those as upstream's does.
--
-- The translation:
--   - They are made as the module loads, since they need no Gl; init() makes them anew. Upstream's are null on a server.
--   - shockwave is left out: upstream has it disabled.
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Mat3D = require("../arc/math/geom/Mat3D")
local Num = require("../java/Num")
local Shader = require("../arc/graphics/gl/Shader")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vec3 = require("../arc/math/geom/Vec3")

local f32 = Num.f32

local Shaders = {} :: { [string]: any }

-- A shader named for its fragment program. Its other fields are its parameters.
local shader = Shader.new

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

-- The camera the planets are drawn with. Vars holds the renderer: it is required on first use (CLAUDE.md, rule 3).
local vars: any
local function planetCamera(): any
	if vars == nil then
		vars = (require :: any)("../Vars")
	end
	return vars.renderer.planets.cam
end

local function setAmbientColor(self: any)
	self:setUniformf("u_ambientColor", self.ambientColor.r, self.ambientColor.g, self.ambientColor.b)
end

local function applyPlanet(self: any)
	local cam = planetCamera()
	self.camDir:set(cam.direction):rotate(Vec3.Y, self.planet:getRotation())

	self:setUniformf("u_lightdir", self.lightDir)
	setAmbientColor(self)
	self:setUniformf("u_camdir", self.camDir)
	self:setUniformf("u_campos", cam.position)
	self:setUniformf("u_emissive", if self.emissive then 1 else 0)
end

local function applyClouds(self: any)
	self.camDir:set(planetCamera().direction):rotate(Vec3.Y, self.planet:getRotation())

	self:setUniformf("u_alpha", self.alpha)
	self:setUniformf("u_emissive", 0)
	self:setUniformf("u_lightdir", self.lightDir)
	setAmbientColor(self)
end

local function applyPlanetGrid(self: any)
	self:setUniformf("u_mouse", self.mouse)
end

local function applyAtmosphere(self: any)
	local camera, planet = self.camera, self.planet
	self:setUniformf("u_resolution", Core.graphics:getWidth(), Core.graphics:getHeight())

	self:setUniformf("u_time", f32(Time.globalTime / 10))
	self:setUniformf("u_campos", camera.position)
	self:setUniformf("u_rcampos", Tmp.v31:set(camera.position):sub(planet.position))
	self:setUniformf("u_light", planet:getLightNormal())
	self:setUniformf("u_color", planet.atmosphereColor.r, planet.atmosphereColor.g, planet.atmosphereColor.b)
	self:setUniformf("u_innerRadius", f32(planet.radius + planet.atmosphereRadIn))
	self:setUniformf("u_outerRadius", f32(planet.radius + planet.atmosphereRadOut))

	self:setUniformMatrix4("u_model", planet:getTransform(self.mat).val)
	self:setUniformMatrix4("u_projection", camera.combined.val)
	self:setUniformMatrix4("u_invproj", camera.invProjectionView.val)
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
		apply = applyPlanet,
	})
	Shaders.clouds = shader("clouds", {
		lightDir = lightDir(),
		ambientColor = Color.white:cpy(),
		camDir = Vec3.new(),
		alpha = 1,
		planet = nil,
		apply = applyClouds,
	})
	Shaders.planetGrid = shader("planetgrid", { mouse = Vec3.new(), apply = applyPlanetGrid })
	Shaders.atmosphere = shader("atmosphere", {
		camera = nil,
		planet = nil,
		mat = (Mat3D :: any).new(),
		apply = applyAtmosphere,
	})
	Shaders.unlit = shader("unlit")
	Shaders.unlitWhite = shader("unlitwhite")
	Shaders.screenspace = shader("screenspace")
end

Shaders.init()

return Shaders
