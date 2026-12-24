--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/planet/ErekirPlanetGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: module form.

-- Erekir's sectors: regolith and rhyolite, arkycite and slag, crystals, vents and one enemy spawn.
--
-- The translation:
--   - Loops that Java leaves with a labelled continue are functions that return (roomForVent, clearForVent).
--   - Java's statics (arkThresh and the rest) are fields of the module.
local Astar = require("../../ai/Astar")
local Attribute = require("../../world/meta/Attribute")
local Blocks = require("../../content/Blocks")
local Geometry = require("../../arc/math/geom/Geometry")
local Loadouts = require("../../content/Loadouts")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PlanetGenerator = require("../generators/PlanetGenerator")
local Ridged = require("../../arc/util/noise/Ridged")
local Schematics: any = require("../../game/Schematics")
local Simplex = require("../../arc/util/noise/Simplex")
local SteamVent = require("../../world/blocks/environment/SteamVent")
local TallBlock = require("../../world/blocks/environment/TallBlock")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32, toInt = Num.f32, Num.toInt

local ErekirPlanetGenerator = setmetatable({}, PlanetGenerator) :: any
ErekirPlanetGenerator.__index = ErekirPlanetGenerator

export type ErekirPlanetGenerator = any

-- TODO inline/remove
ErekirPlanetGenerator.arkThresh, ErekirPlanetGenerator.arkScl = f32(0.28), f32(0.83)
ErekirPlanetGenerator.arkSeed, ErekirPlanetGenerator.arkOct = 7, 2
ErekirPlanetGenerator.liqThresh, ErekirPlanetGenerator.liqScl = f32(0.64), 87
ErekirPlanetGenerator.redThresh, ErekirPlanetGenerator.noArkThresh = f32(3.1), f32(0.3)
ErekirPlanetGenerator.crystalSeed, ErekirPlanetGenerator.crystalOct = 8, 2
ErekirPlanetGenerator.crystalScl, ErekirPlanetGenerator.crystalMag = f32(0.9), f32(0.3)
ErekirPlanetGenerator.airThresh, ErekirPlanetGenerator.airScl = f32(0.13), 14

function ErekirPlanetGenerator.construct(self: any)
	PlanetGenerator.construct(self)
	self.heightScl, self.octaves, self.persistence = f32(0.9), 8, f32(0.7)
	self.heightPow, self.heightMult = 3, f32(1.6)

	self.terrainField = {
		Blocks.regolith,
		Blocks.regolith,
		Blocks.regolith,
		Blocks.regolith,
		Blocks.yellowStone,
		Blocks.rhyolite,
		Blocks.rhyolite,
		Blocks.carbonStone,
	}

	self.baseSeed = 2
	self.defaultLoadout = Loadouts.basicBastion
end

function ErekirPlanetGenerator.new(): any
	local self = setmetatable({}, ErekirPlanetGenerator)
	ErekirPlanetGenerator.construct(self)
	return self
end

function ErekirPlanetGenerator.getHeight(self: any, position: any): number
	return f32(Mathf.pow(self:rawHeight(position), self.heightPow) * self.heightMult)
end

function ErekirPlanetGenerator.getColor(self: any, position: any, out: any)
	local block = self:getBlock(position)

	-- more obvious color
	if block == Blocks.crystallineStone then
		block = Blocks.crystalFloor
	end

	out:set(block.mapColor):aFloat(f32(1 - block.albedo))
end

function ErekirPlanetGenerator.getSizeScl(_self: any): number
	return f32(f32(f32(2000 * f32(1.07)) * 6) / 5)
end

function ErekirPlanetGenerator.rawHeight(self: any, position: any): number
	return Simplex.noise3d(
		self.seed,
		self.octaves,
		self.persistence,
		f32(1 / self.heightScl),
		f32(10 + position.x),
		f32(10 + position.y),
		f32(10 + position.z)
	)
end

function ErekirPlanetGenerator.rawTemp(self: any, position: any): number
	return f32(
		f32(position:dst(0, 0, 1) * f32(2.2))
			- f32(
				Simplex.noise3d(
					self.seed,
					8,
					f32(0.54),
					f32(1.4),
					f32(10 + position.x),
					f32(10 + position.y),
					f32(10 + position.z)
				) * f32(2.9)
			)
	)
end

function ErekirPlanetGenerator.getBlock(self: any, position: any): any
	local px, py, pz = position.x, position.y, position.z
	local seed = self.seed
	local statics = ErekirPlanetGenerator

	local ice = self:rawTemp(position)
	local height = self:rawHeight(position)

	height = f32(height * f32(1.2))
	height = Mathf.clamp(height)

	local terrain = self.terrainField
	local result = terrain[Mathf.clampInt(toInt(f32(height * #terrain)), 0, #terrain - 1) + 1]

	if
		ice
		< 0.3
			+ f32(
				math.abs(
					Ridged.noise3d(
						seed + statics.crystalSeed,
						f32(px + 4),
						f32(py + 8),
						f32(pz + 1),
						statics.crystalOct,
						statics.crystalScl
					)
				) * statics.crystalMag
			)
	then
		return Blocks.crystallineStone
	end

	if ice < 0.6 then
		if result == Blocks.rhyolite or result == Blocks.yellowStone or result == Blocks.regolith then
			-- TODO bio(?) luminescent stuff? ice?
			return Blocks.carbonStone -- TODO perhaps something else.
		end
	end

	-- TODO tweak this to make it more natural
	-- TODO edge distortion?
	if
		ice < f32(statics.redThresh - statics.noArkThresh)
		and Ridged.noise3d(
				seed + statics.arkSeed,
				f32(px + 2),
				f32(py + 8),
				f32(pz + 1),
				statics.arkOct,
				statics.arkScl
			)
			> statics.arkThresh
	then
		-- TODO arkyic in middle
		result = Blocks.beryllicStone
	end

	if ice > statics.redThresh then
		result = Blocks.redStone
	elseif ice > f32(statics.redThresh - f32(0.4)) then
		-- TODO this may increase the amount of regolith, but it's too obvious a transition.
		result = Blocks.regolith
	end

	return result
end

function ErekirPlanetGenerator.genTile(self: any, position: any, tile: any)
	tile.floor = self:getBlock(position)

	if tile.floor == Blocks.rhyolite and self.rand:chance(0.01) then
		tile.floor = Blocks.rhyoliteCrater
	end

	tile.block = tile.floor:asFloor().wall

	local statics = ErekirPlanetGenerator
	if Ridged.noise3d(self.seed + 1, position.x, position.y, position.z, 2, statics.airScl) > statics.airThresh then
		tile.block = Blocks.air
	end

	-- TODO only certain places should have carbon stone...
	if Ridged.noise3d(self.seed + 2, position.x, f32(position.y + 4), position.z, 3, 6) > 0.6 then
		tile.floor = Blocks.carbonStone
	end
end

-- Whether a vent fits around a tile of rhyolite: no other floor and nothing solid within two tiles.
local function roomForVent(tiles: any, tile: any): boolean
	local radius = 2
	for x = -radius, radius do
		for y = -radius, radius do
			local other = tiles:get(x + tile.x, y + tile.y)
			if
				other == nil
				or (other:floor() ~= Blocks.rhyolite and other:floor() ~= Blocks.roughRhyolite)
				or other:block().solid
			then
				return false
			end
		end
	end
	return true
end

-- Whether an additional vent fits: no solids, other vents, arkycite or slag around the tile.
local function clearForVent(tiles: any, tile: any): boolean
	local radius = 1
	for x = -radius, radius do
		for y = -radius, radius do
			local other = tiles:get(x + tile.x, y + tile.y)
			-- skip solids / other vents / arkycite / slag
			if
				other == nil
				or other:block().solid
				or other:floor().attributes:get(Attribute.steam) ~= 0
				or other:floor() == Blocks.slag
				or other:floor() == Blocks.arkyciteFloor
			then
				return false
			end
		end
	end
	return true
end

local function placeVent(tiles: any, tile: any, vent: any)
	for _, pos in SteamVent.offsets do
		local other = tiles:get(pos.x + tile.x + 1, pos.y + tile.y + 1)
		other:setFloor(vent:asFloor())
	end
end

-- One of the additional vents, and a circle of its floor around it.
function ErekirPlanetGenerator.additionalVent(self: any, tile: any)
	local tiles, rand = self.tiles, self.rand
	local floor, secondFloor, vent = Blocks.rhyolite, Blocks.rhyoliteCrater, Blocks.rhyoliteVent

	local xDir = 1
	-- set target material depending on what's encountered
	local on = tile:floor()
	if on == Blocks.beryllicStone or on == Blocks.arkyicStone then
		floor = Blocks.arkyicStone
		secondFloor = Blocks.arkyicStone
		vent = Blocks.arkyicVent
	elseif on == Blocks.yellowStone or on == Blocks.yellowStonePlates or on == Blocks.regolith then
		floor = Blocks.yellowStone
		secondFloor = Blocks.yellowStonePlates
		vent = Blocks.yellowStoneVent
	elseif on == Blocks.redStone or on == Blocks.denseRedStone then
		floor = Blocks.denseRedStone
		secondFloor = Blocks.redStone
		vent = Blocks.redStoneVent
		xDir = -1
	elseif on == Blocks.carbonStone then
		floor = Blocks.carbonStone
		secondFloor = Blocks.carbonStone
		vent = Blocks.carbonVent
	end

	placeVent(tiles, tile, vent)

	-- "circle" for blending
	-- TODO should it replace akrycite? slag?
	local crad = rand:randomInt(6, 14)
	local crad2 = crad * crad
	local mag = f32(crad2 * f32(1.1))
	for cx = -crad, crad do
		for cy = -crad, crad do
			local rx, ry = cx + tile.x, cy + tile.y
			-- skew circle Y
			local rcy = f32(cy + f32(cx * f32(0.9)))
			if
				f32(cx * cx + f32(rcy * rcy))
				<= f32(crad2 - self:noise(rx, f32(ry + f32(f32(rx * 2) * xDir)), 2, f32(0.7), 8, mag))
			then
				local dest = tiles:get(rx, ry)
				if
					dest ~= nil
					and dest:floor().attributes:get(Attribute.steam) == 0
					and dest:floor() ~= Blocks.roughRhyolite
					and dest:floor() ~= Blocks.arkyciteFloor
					and dest:floor() ~= Blocks.slag
				then
					dest:setFloor(if rand:chance(0.08) then secondFloor:asFloor() else floor:asFloor())

					if dest:block():isStatic() then
						dest:setBlock(floor:asFloor().wall)
					end
				end
			end
		end
	end
end

function ErekirPlanetGenerator.generate_(self: any)
	local tiles, rand, width, height = self.tiles, self.rand, self.width, self.height
	local world, sector = Vars.world, self.sector
	local statics = ErekirPlanetGenerator
	local temp = self:rawTemp(sector.tile.v)

	if temp > 0.7 then
		self:pass(function(x: number, y: number)
			if self.floor ~= Blocks.redIce then
				local noise = self:noise(x + 782, y, 7, f32(0.8), 280, 1)
				if noise > f32(0.62) then
					if noise > f32(0.635) then
						self.floor = Blocks.slag
					else
						self.floor = Blocks.yellowStone
					end
					self.oreField = Blocks.air
				end

				-- TODO this needs to be tweaked
				if noise > f32(0.55) and self.floor == Blocks.beryllicStone then
					self.floor = Blocks.yellowStone
				end
			end
		end)
	end

	self:cells(4)

	-- regolith walls for more dense terrain
	self:pass(function(x: number, y: number)
		if self.floor == Blocks.regolith and self:noise(x, y, 3, f32(0.4), 13, 1) > f32(0.59) then
			self.block = Blocks.regolithWall
		end
	end)

	-- TODO: yellow regolith biome tweaks
	-- TODO ice biome

	local length = f32(width / f32(2.6))
	local halfWidth, halfHeight = width / 2, height / 2
	local trns = Tmp.v1:trns(rand:random(360), length)
	local spawnX, spawnY = toInt(f32(trns.x + halfWidth)), toInt(f32(trns.y + halfHeight))
	local endX, endY = toInt(f32(-trns.x + halfWidth)), toInt(f32(-trns.y + halfHeight))
	local maxd = Mathf.dst(halfWidth, halfHeight)

	self:erase(spawnX, spawnY, 15)
	self:brush(
		self:pathfind(spawnX, spawnY, endX, endY, function(tile: any): number
			return f32(f32((if tile:solid() then 300 else 0) + maxd) - f32(tile:dst(halfWidth, halfHeight) / 10))
		end, Astar.manhattan),
		9
	)
	self:erase(endX, endY, 15)

	-- arkycite
	self:pass(function(x: number, y: number)
		if self.floor ~= Blocks.beryllicStone then
			return
		end

		-- TODO bad
		if math.abs(f32(self:noise(x, y + 500, 5, f32(0.6), 40, 1) - 0.5)) < f32(0.09) then
			self.floor = Blocks.arkyicStone
		end

		if self:nearWall(x, y) then
			return
		end

		local noise = self:noise(x + 300, f32(f32(y - f32(x * f32(1.6))) + 100), 4, f32(0.8), statics.liqScl, 1)

		if noise > statics.liqThresh then
			self.floor = Blocks.arkyciteFloor
		end
	end)

	self:median(2, 0.6, Blocks.arkyciteFloor)

	self:blend(Blocks.arkyciteFloor, Blocks.arkyicStone, 4)

	-- TODO may overwrite floor blocks under walls and look bad
	self:blend(Blocks.slag, Blocks.yellowStonePlates, 4)

	self:distort(10, 12)
	self:distort(5, 7)

	-- does arkycite need smoothing?
	self:median(2, 0.6, Blocks.arkyciteFloor)

	-- smooth out slag to prevent random 1-tile patches
	self:median(3, 0.6, Blocks.slag)

	local edge = world:edgeDarkness()
	self:pass(function(x: number, y: number)
		-- rough rhyolite
		if self:noise(x, y + 600 + x, 5, f32(0.86), 60, 1) < f32(0.41) and self.floor == Blocks.rhyolite then
			self.floor = Blocks.roughRhyolite
		end

		if
			self.floor == Blocks.slag
			and Mathf.within(x, y, spawnX, spawnY, f32(30 + self:noise(x, y, 2, f32(0.8), 9, 15)))
		then
			self.floor = Blocks.yellowStonePlates
		end

		if (self.floor == Blocks.arkyciteFloor or self.floor == Blocks.arkyicStone) and self.block:isStatic() then
			self.block = Blocks.arkyicWall
		end

		local max = 0
		for _, p in Geometry.d8Field do
			-- TODO I think this is the cause of lag
			-- max = math.max(max, world:getDarkness(x + p.x, y + p.y))
			local nx, ny = x + p.x, y + p.y
			max = math.max(max, edge(nx, ny))
			local other = tiles:get(nx, ny)
			if other ~= nil and other.data > max and other:isDarkened() then
				max = other.data
			end
		end
		if max > 0 then
			self.block = self.floor:asFloor().wall
			if self.block == Blocks.air then
				self.block = Blocks.yellowStoneWall
			end
		end

		if self.floor == Blocks.yellowStonePlates and self:noise(x + 78 + y, y, 3, f32(0.8), 6, 1) > f32(0.44) then
			self.floor = Blocks.yellowStone
		end

		if self.floor == Blocks.redStone and self:noise(x + 78 - y, y, 4, f32(0.73), 19, 1) > f32(0.63) then
			self.floor = Blocks.denseRedStone
		end
	end)

	self:inverseFloodFill(tiles:getn(spawnX, spawnY))

	-- TODO veins, blend after inverse flood fill?
	self:blend(Blocks.redStoneWall, Blocks.denseRedStone, 4)

	-- make sure enemies have room
	self:erase(endX, endY, 6)

	-- TODO enemies get stuck on 1x1 passages.

	tiles:getn(endX, endY):setOverlay(Blocks.spawn)

	-- ores
	self:pass(function(x: number, y: number)
		if self.block ~= Blocks.air then
			if self:nearAir(x, y) then
				if self.block == Blocks.carbonWall and self:noise(x + 78, y, 4, f32(0.7), 33, 1) > f32(0.52) then
					self.block = Blocks.graphiticWall
				elseif self.block ~= Blocks.carbonWall and self:noise(x + 782, y, 4, f32(0.8), 38, 1) > f32(0.665) then
					self.oreField = Blocks.wallOreBeryllium
				end
			end
		elseif not self:nearWall(x, y) then
			if self:noise(x + 150, y + x * 2 + 100, 4, f32(0.8), 55, 1) > f32(0.76) then
				self.oreField = Blocks.oreTungsten
			end

			-- TODO design ore generation so it doesn't overlap
			if
				self:noise(x + 999, y + 600 - x, 4, f32(0.63), 45, 1) < f32(0.27)
				and self.floor == Blocks.crystallineStone
			then
				self.oreField = Blocks.oreCrystalThorium
			end
		end

		if
			self:noise(x + 999, y + 600 - x, 5, f32(0.8), 45, 1) < f32(0.44)
			and self.floor == Blocks.crystallineStone
		then
			self.floor = Blocks.crystalFloor
		end

		if
			self.block == Blocks.air
			and (self.floor == Blocks.crystallineStone or self.floor == Blocks.crystalFloor)
			and rand:chance(0.09)
			and self:nearWall(x, y)
			and not self:near(x, y, 4, Blocks.crystalCluster)
			and not self:near(x, y, 4, Blocks.vibrantCrystalCluster)
		then
			self.block = if self.floor == Blocks.crystalFloor
				then Blocks.vibrantCrystalCluster
				else Blocks.crystalCluster
			self.oreField = Blocks.air
		end

		if
			self.block == Blocks.arkyicWall
			and rand:chance(0.23)
			and self:nearAir(x, y)
			and not self:near(x, y, 3, Blocks.crystalOrbs)
		then
			self.block = Blocks.crystalOrbs
			self.oreField = Blocks.air
		end

		-- TODO test, different placement
		-- TODO this biome should have more blocks in general
		if
			self.block == Blocks.regolithWall
			and rand:chance(0.3)
			and self:nearAir(x, y)
			and not self:near(x, y, 3, Blocks.crystalBlocks)
		then
			self.block = Blocks.crystalBlocks
			self.oreField = Blocks.air
		end
	end)

	-- remove props near ores, they're too annoying
	local function tall(b: any): boolean
		-- instanceof TallBlock
		local class = getmetatable(b)
		while class ~= nil and class ~= TallBlock do
			class = getmetatable(class)
		end
		return class ~= nil
	end
	self:pass(function(x: number, y: number)
		if
			self.oreField:asFloor().wallOre
			or self.block.itemDrop ~= nil
			or (self.block == Blocks.air and self.oreField ~= Blocks.air)
		then
			self:removeWall(x, y, 3, tall)
		end
	end)

	self:trimDark()

	local minVents = rand:randomInt(6, 9)
	local ventCount = 0

	-- vents
	for _, tile in tiles do
		local floor = tile:floor()
		if (floor == Blocks.rhyolite or floor == Blocks.roughRhyolite) and rand:chance(0.002) then
			if roomForVent(tiles, tile) then
				ventCount += 1
				placeVent(tiles, tile, Blocks.rhyoliteVent)
			end
		end
	end

	local iterations = 0
	local maxIterations = 5

	-- try to add additional vents, but only several times to prevent infinite loops in bad maps
	while ventCount < minVents and iterations < maxIterations do
		iterations += 1
		for _, tile in tiles do
			if
				rand:chance(0.00018 * (1 + iterations))
				and not Mathf.within(tile.x, tile.y, spawnX, spawnY, 5)
				-- skip crystals, but only when directly on them
				and tile:floor() ~= Blocks.crystallineStone
				and tile:floor() ~= Blocks.crystalFloor
				and clearForVent(tiles, tile)
			then
				ventCount += 1
				self:additionalVent(tile)
			end
		end
	end

	for _, tile in tiles do
		if tile:overlay().needsSurface and not tile:floor():hasSurface() then
			tile:setOverlay(Blocks.air)
		end
	end

	self:decoration(f32(0.017))

	-- it is very hot
	local rules = Vars.state.rules
	rules.env = sector.planet.defaultEnv
	rules.placeRangeCheck = true

	-- TODO remove slag and arkycite around core.
	Schematics.placeLaunchLoadout(spawnX, spawnY)

	-- all sectors are wave sectors
	rules.waves = false
	rules.hideSpawns = false
end

return ErekirPlanetGenerator
