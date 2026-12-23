--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/planet/AsteroidGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: its own rand and seed are named apart from its superclasses'.

-- A field of asteroids in empty space, for the planets that are asteroids.
--
-- The translation: Java's class declares a rand and a seed of its own, which hide the ones its superclasses use. A Luau
-- object has one of each name, so this class's are asteroidRand and asteroidSeed. What the superclasses' passes draw
-- (decoration) comes from their rand still, as in Java.
local BlankPlanetGenerator = require("../generators/BlankPlanetGenerator")
local Blocks = require("../../content/Blocks")
local Geometry = require("../../arc/math/geom/Geometry")
local Loadouts = require("../../content/Loadouts")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PlanetParams = require("../../graphics/g3d/PlanetParams")
local Rand = require("../../arc/math/Rand")
local Ridged = require("../../arc/util/noise/Ridged")
local Schematics: any = require("../../game/Schematics")
local Simplex = require("../../arc/util/noise/Simplex")
local Vars = require("../../Vars")
local Vec3 = require("../../arc/math/geom/Vec3")
local Waves: any = require("../../game/Waves")

local f32, toInt = Num.f32, Num.toInt

local AsteroidGenerator = setmetatable({}, BlankPlanetGenerator)
AsteroidGenerator.__index = AsteroidGenerator

export type AsteroidGenerator = any

function AsteroidGenerator.construct(self: any)
	BlankPlanetGenerator.construct(self)
	self.min, self.max, self.octaves, self.foct = 20, 30, 2, 3
	self.radMin, self.radMax = 12, 60
	self.persistence, self.scale, self.mag, self.thresh = f32(0.4), 30, f32(0.46), 1
	self.fmag, self.fscl, self.fper = 0.5, 50, f32(0.6)
	self.stoneChance, self.iceChance, self.carbonChance, self.berylChance, self.ferricChance = 0, 0, 0, 0, 1

	self.thoriumScl, self.copperScale, self.leadScale, self.graphiteScale, self.berylliumScale = 1, 1, 1, 1, 1

	self.asteroidRand = nil
	self.asteroidSeed = 0

	self.defaultLoadout = Loadouts.basicNucleus
end

function AsteroidGenerator.new(): any
	local self = setmetatable({}, AsteroidGenerator)
	AsteroidGenerator.construct(self)
	return self
end

function AsteroidGenerator.asteroid(self: any, ax: number, ay: number, radius: number)
	local rand, tiles = self.asteroidRand, self.tiles
	local floor = (if rand:chance(self.iceChance)
		then Blocks.ice
		elseif rand:chance(self.carbonChance) then Blocks.carbonStone
		elseif rand:chance(self.berylChance) then Blocks.beryllicStone
		elseif rand:chance(self.ferricChance) then Blocks.ferricStone
		else Blocks.stone):asFloor()

	local seed, octaves, persistence, mag, thresh =
		self.asteroidSeed, self.octaves, self.persistence, self.mag, self.thresh
	local scl = f32(1 / self.scale)
	for x = ax - radius, ax + radius do
		for y = ay - radius, ay + radius do
			if
				tiles:inInt(x, y)
				and f32(
						f32(Mathf.dst(x, y, ax, ay) / radius)
							+ f32(Simplex.noise2d(seed, octaves, persistence, scl, x, y) * mag)
					)
					< thresh
			then
				tiles:getn(x, y):setFloor(floor)
			end
		end
	end
end

function AsteroidGenerator.generate_(self: any)
	local tiles, width, height = self.tiles, self.width, self.height
	local seed = Vars.state.rules.sector.planet.id
	self.asteroidSeed = seed
	local sx, sy = width // 2, height // 2
	local rand = Rand.new(seed)
	self.asteroidRand = rand

	local background = Blocks.empty:asFloor()

	tiles:eachTile(function(t: any)
		t:setFloor(background)
	end)

	-- spawn asteroids
	self:asteroid(sx, sy, rand:randomInt(30, 50))

	local amount = rand:randomInt(self.min, self.max)
	for _ = 1, amount do
		local radius = rand:random(self.radMin, self.radMax)
		local ax = rand:random(radius, f32(width - radius))
		local ay = rand:random(radius, f32(height - radius))

		self:asteroid(toInt(ax), toInt(ay), toInt(radius))
	end

	-- tiny asteroids
	local smalls = rand:randomInt(self.min, self.max) * 3
	for _ = 1, smalls do
		local radius = rand:randomInt(1, 8)
		local ax = rand:random(radius, f32(width - radius))
		local ay = rand:random(radius, f32(height - radius))

		self:asteroid(toInt(ax), toInt(ay), toInt(radius))
	end

	-- random noise stone
	local foct, fper, fscl, fmag = self.foct, self.fper, f32(1 / self.fscl), self.fmag
	self:pass(function(x: number, y: number)
		if self.floor ~= background then
			if
				f32(Ridged.noise2d(seed, x, y, foct, fper, fscl) - f32(Ridged.noise2d(seed, x, y, 1, 1, 5) / f32(2.7)))
				> fmag
			then
				self.floor = Blocks.stone
			end
		end
	end)

	-- walls at insides
	local insideScl, insideThresh, centerScl = f32(1 / 60), f32(0.45), f32(1 / 30)
	local reach = f32(6 + f32(0.0001))
	self:pass(function(x: number, y: number)
		if
			self.floor == background
			or Ridged.noise2d(seed + 1, x, y, 4, f32(0.7), insideScl) > insideThresh
			or Mathf.within(x, y, sx, sy, f32(20 + f32(Ridged.noise2d(seed, x, y, 3, 0.5, centerScl) * 6)))
		then
			return
		end

		local radius = 6
		for dx = x - radius, x + radius do
			for dy = y - radius, y + radius do
				if
					Mathf.within(dx, dy, x, y, reach)
					and tiles:inInt(dx, dy)
					and tiles:getn(dx, dy):floor() == background
				then
					return
				end
			end
		end

		self.block = self.floor:asFloor().wall
	end)

	-- random craters
	self:pass(function(_x: number, _y: number)
		if self.floor == Blocks.ferricStone and rand:chance(0.02) then
			self.floor = Blocks.ferricCraters
		end
		if self.floor == Blocks.stone and rand:chance(0.02) then
			self.floor = Blocks.craters
		end
	end)

	self:decoration(f32(0.017))

	-- lead generates around stone walls
	self:oreAround(Blocks.oreLead, Blocks.stoneWall, 3, 70, f32(f32(0.6) * self.leadScale))

	-- copper only generates on ferric stone
	self:ore(Blocks.oreCopper, Blocks.ferricStone, 5, f32(f32(0.8) * self.copperScale))

	-- thorium only generates on beryllic stone and graphitic stone
	self:ore(Blocks.oreThorium, Blocks.beryllicStone, 4, f32(f32(0.9) * self.thoriumScl))
	self:ore(Blocks.oreThorium, Blocks.carbonStone, 4, f32(f32(0.9) * self.thoriumScl))

	self:wallOre(Blocks.carbonWall, Blocks.graphiticWall, 35, f32(f32(0.57) * self.graphiteScale))

	self:wallOre(Blocks.beryllicStoneWall, Blocks.wallOreBeryllium, 50, f32(f32(0.62) * self.berylliumScale))

	-- titanium
	self:pass(function(x: number, y: number)
		if self.floor ~= Blocks.stone then
			return
		end
		local i = 4

		if math.abs(f32(0.5 - self:noise(x, f32(y + i * 999 - f32(x * 1.5)), 2, 0.65, 60 + i * 2))) > f32(0.26) then
			self.oreField = Blocks.oreTitanium
		end
	end)

	local spawnSide = rand:randomInt(3)
	local sizeOffset = width // 2 - 1
	local edge = Geometry.d8edgeField[spawnSide + 1]
	tiles:getn(sizeOffset * edge.x + width // 2, sizeOffset * edge.y + height // 2):setOverlay(Blocks.spawn)

	Schematics.placeLaunchLoadout(sx, sy)

	local rules: any = Vars.state.rules
	local params = PlanetParams.new()
	params.planet = self.sector.planet
	params.zoom = 1
	params.camPos = Vec3.new(1.2388899, 1.6047299, 2.4758825)
	rules.planetBackground = params

	rules.dragMultiplier = f32(0.7) -- yes, space actually has 0 drag but true 0% drag is very annoying
	rules.borderDarkness = false
	rules.waves = true

	-- TODO maybe make this off by default everywhere
	rules.hideSpawns = false
	-- TODO better wavegen, do it by hand even
	rules.spawns = Waves.generate(0.5, rand, false, true, false)
end

function AsteroidGenerator.getSectorSize(_self: any, _sector: any): number
	return 500
end

return AsteroidGenerator
