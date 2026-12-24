--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/planet/SerpuloPlanetGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: module form.

-- Serpulo's sectors: rooms and the ways between them, rivers, ores, ruins and enemy bases; and the globe's colors.
--
-- The translation:
--   - getBlock takes visualOnly, which only the globe's colors set.
--   - Room, a class of generate's own that uses the generator around it, is a class with that generator as a field.
--   - Lambdas and blocks that Java leaves early (shorelines, the decoration's label) are functions.
local Angles = require("../../arc/math/Angles")
local Astar = require("../../ai/Astar")
local BaseGenerator = require("../generators/BaseGenerator")
local Blocks = require("../../content/Blocks")
local FloatSeq = require("../../arc/struct/FloatSeq")
local Core = require("../../arc/Core")
local Geometry = require("../../arc/math/geom/Geometry")
local Iconc = require("../../gen/Iconc")
local IntSeq = require("../../arc/struct/IntSeq")
local Interp = require("../../arc/math/Interp")
local Liquids = require("../../content/Liquids")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local ObjectSet = require("../../arc/struct/ObjectSet")
local PlanetGenerator = require("../generators/PlanetGenerator")
local Planets = require("../../content/Planets")
local Point2 = require("../../arc/math/geom/Point2")
local Rand = require("../../arc/math/Rand")
local Ridged = require("../../arc/util/noise/Ridged")
local Schematics: any = require("../../game/Schematics")
local Seq = require("../../arc/struct/Seq")
local Simplex = require("../../arc/util/noise/Simplex")
local Structs = require("../../arc/util/Structs")
local Team = require("../../game/Team")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")
local Vec3 = require("../../arc/math/geom/Vec3")
local Waves = require("../../game/Waves")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt
local sqrt3 = Mathf.sqrt3

local SerpuloPlanetGenerator = setmetatable({}, PlanetGenerator) :: any
SerpuloPlanetGenerator.__index = SerpuloPlanetGenerator

export type SerpuloPlanetGenerator = any

-- alternate, less direct generation
SerpuloPlanetGenerator.indirectPaths = false
-- random water patches
SerpuloPlanetGenerator.genLakes = false

SerpuloPlanetGenerator.metalDstScl = 0.25

function SerpuloPlanetGenerator.construct(self: any)
	PlanetGenerator.construct(self)
	self.basegen = BaseGenerator.new()
	self.heightYOffset = f32(42.7)
	self.scl = 5
	self.waterOffset = f32(0.04)
	self.heightScl = f32(1.01)

	local B = Blocks
	-- stylua: ignore
	self.arr = {
		{ B.water, B.darksandWater, B.darksand, B.darksand, B.darksand, B.darksand, B.sand, B.sand, B.sand, B.sand, B.darksandTaintedWater, B.stone, B.stone },
		{ B.water, B.darksandWater, B.darksand, B.darksand, B.sand, B.sand, B.sand, B.sand, B.sand, B.darksandTaintedWater, B.stone, B.stone, B.stone },
		{ B.water, B.darksandWater, B.darksand, B.sand, B.salt, B.sand, B.sand, B.sand, B.sand, B.darksandTaintedWater, B.stone, B.stone, B.stone },
		{ B.water, B.sandWater, B.sand, B.salt, B.salt, B.salt, B.sand, B.stone, B.stone, B.stone, B.snow, B.iceSnow, B.ice },
		{ B.deepwater, B.water, B.sandWater, B.sand, B.salt, B.sand, B.sand, B.basalt, B.snow, B.snow, B.snow, B.snow, B.ice },
		{ B.deepwater, B.water, B.sandWater, B.sand, B.sand, B.sand, B.moss, B.iceSnow, B.snow, B.snow, B.ice, B.snow, B.ice },
		{ B.deepwater, B.sandWater, B.sand, B.sand, B.moss, B.moss, B.snow, B.basalt, B.basalt, B.basalt, B.ice, B.snow, B.ice },
		{ B.deepTaintedWater, B.darksandTaintedWater, B.darksand, B.darksand, B.basalt, B.moss, B.basalt, B.hotrock, B.basalt, B.ice, B.snow, B.ice, B.ice },
		{ B.darksandWater, B.darksand, B.darksand, B.darksand, B.moss, B.sporeMoss, B.snow, B.basalt, B.basalt, B.ice, B.snow, B.ice, B.ice },
		{ B.darksandWater, B.darksand, B.darksand, B.sporeMoss, B.ice, B.ice, B.snow, B.snow, B.snow, B.snow, B.ice, B.ice, B.ice },
		{ B.deepTaintedWater, B.darksandTaintedWater, B.darksand, B.sporeMoss, B.sporeMoss, B.ice, B.ice, B.snow, B.snow, B.ice, B.ice, B.ice, B.ice },
		{ B.taintedWater, B.darksandTaintedWater, B.darksand, B.sporeMoss, B.moss, B.sporeMoss, B.iceSnow, B.snow, B.ice, B.ice, B.ice, B.ice, B.ice },
		{ B.darksandWater, B.darksand, B.snow, B.ice, B.iceSnow, B.snow, B.snow, B.snow, B.ice, B.ice, B.ice, B.ice, B.ice },
	}

	self.dec = ObjectMap.of(
		Blocks.sporeMoss,
		Blocks.sporeCluster,
		Blocks.moss,
		Blocks.sporeCluster,
		Blocks.taintedWater,
		Blocks.water,
		Blocks.darksandTaintedWater,
		Blocks.darksandWater
	)

	self.tars = ObjectMap.of(Blocks.sporeMoss, Blocks.shale, Blocks.moss, Blocks.shale)

	self.water = f32(2 / #self.arr[1])
	-- megabase position
	self.basePos = Vec3.new(f32(0.9341721), 0, f32(0.3568221))
end

function SerpuloPlanetGenerator.new(): any
	local self = setmetatable({}, SerpuloPlanetGenerator)
	SerpuloPlanetGenerator.construct(self)
	return self
end

function SerpuloPlanetGenerator.rawHeight(self: any, position: any): number
	local scl = self.scl
	local noise = Simplex.noise3d(
		self.seed,
		7,
		0.5,
		f32(1 / 3),
		f32(position.x * scl),
		f32(f32(position.y * scl) + self.heightYOffset),
		f32(position.z * scl)
	)
	return f32(f32(Mathf.pow(f32(noise * self.heightScl), f32(2.3)) + self.waterOffset) / f32(1 + self.waterOffset))
end

function SerpuloPlanetGenerator.onSectorCaptured(_self: any, sector: any)
	sector.planet:reloadMeshAsync()
end

function SerpuloPlanetGenerator.onSectorLost(_self: any, sector: any)
	sector.planet:reloadMeshAsync()
end

function SerpuloPlanetGenerator.beforeSaveWrite(_self: any, sector: any)
	sector.planet:reloadMeshAsync()
end

function SerpuloPlanetGenerator.isEmissive(_self: any): boolean
	return true
end

function SerpuloPlanetGenerator.allowNumberedLaunch(_self: any, s: any): boolean
	return s:hasBase()
		and not s:isAttacked()
		and (
			s.info.bestCoreType.size >= 4
			or s:isBeingPlayed()
				and Vars.state.rules.defaultTeam:cores():containsBoolf(function(b: any): boolean
					return b.block.size >= 4
				end)
		)
end

function SerpuloPlanetGenerator.allowLanding(self: any, sector: any): boolean
	return sector.planet.allowLaunchToNumbered
		and (
			sector:hasBase()
			or sector:near():containsBoolf(function(s: any): boolean
				return self:allowNumberedLaunch(s)
			end)
		)
end

function SerpuloPlanetGenerator.findLaunchCandidate(self: any, destination: any, selected: any?): any?
	if destination.preset == nil or not destination.preset.requireUnlock then
		if selected ~= nil and selected:isNear(destination) and self:allowNumberedLaunch(selected) then
			return selected
		else
			return destination:near():find(function(s: any): boolean
				return self:allowNumberedLaunch(s)
			end)
		end
	else
		return PlanetGenerator.findLaunchCandidate(self, destination, selected)
	end
end

function SerpuloPlanetGenerator.getLockedText(self: any, hovered: any, out: any)
	if
		(hovered.preset == nil or not hovered.preset.requireUnlock)
		and hovered:near():containsBoolf(function(s: any): boolean
			return s:hasBase()
		end)
	then
		if hovered:isShielded() then
			out:append("[red]")
				:append(utf8.char(Iconc.codes.defense))
				:append("[]")
				:append(Core.bundle:get("sector.shielded"))
		else
			out:append("[red]")
				:append(utf8.char(Iconc.codes.cancel))
				:append("[]")
				:append(Blocks.coreFoundation:emoji())
				:append(Core.bundle:get("sector.foundationrequired"))
		end
	else
		PlanetGenerator.getLockedText(self, hovered, out)
	end
end

function SerpuloPlanetGenerator.getHeight(self: any, position: any): number
	local height = self:rawHeight(position)
	return math.max(height, self.water)
end

function SerpuloPlanetGenerator.getColor(self: any, position: any, out: any)
	local block = self:getBlock(position, true)
	-- replace salt with sand color
	if block == Blocks.salt then
		block = Blocks.sand
	end
	out:set(block.mapColor):aFloat(f32(1 - block.albedo))
end

-- Not upstream's, which asks every sector for each color: those that have a glow, for the colors of a whole mesh. Where an enemy's is,
-- and how much wider it glows, in turns; then where a player's is, and its light.
function SerpuloPlanetGenerator.glows(_self: any): any
	local enemies: { any }, bases: { any } = {}, {}
	for _, sector in Planets.serpulo.sectors do
		if sector:hasEnemyBase() and not sector:isCaptured() then
			local offset = if sector.preset ~= nil
				then f32(f32(f32(sector.preset.difficulty / 10) * f32(0.03)) - f32(0.03))
				else 0
			table.insert(enemies, sector.tile.v)
			table.insert(enemies, offset)
		elseif sector:hasBase() then
			table.insert(bases, sector.tile.v)
			table.insert(bases, sector.info.lightCoverage)
		end
	end
	return { enemies = enemies, bases = bases }
end

-- glowing: what glows() gave, if it is for more than one color.
function SerpuloPlanetGenerator.getEmissiveColor(self: any, position: any, out: any, glowing: any?)
	local dst, captureDst, lightScl = 999, 999, 0
	local seed, basePos, metalDstScl = self.seed, self.basePos, SerpuloPlanetGenerator.metalDstScl

	local glows = glowing or self:glows()
	local enemies, bases = glows.enemies, glows.bases
	for i = 1, #enemies, 2 do
		dst = math.min(dst, f32(position:dst(enemies[i]) - enemies[i + 1]))
	end
	for i = 1, #bases, 2 do
		local cdst = position:dst(bases[i])
		if cdst < captureDst then
			captureDst = cdst
			lightScl = bases[i + 1]
		end
	end

	lightScl = math.min(f32(lightScl / 50000), f32(1.3))
	if lightScl < 1 then
		lightScl = Interp.pow5Out(lightScl)
	end

	local x, y, z = position.x, position.y, position.z
	local freq = f32(0.05)
	-- TODO: once the old megabase returns, change it to 0.55f
	local metal: boolean
	if position:dst(basePos) < f32(0.3) then
		local ring = if f32(basePos:dst(position) + 0) % freq < f32(freq / 2) then 1 else 0
		metal = dst * metalDstScl
				+ f32(Simplex.noise3d(seed + 1, 3, 0.4, 5.5, x, f32(y + 200), z) * f32(0.08))
				+ f32(ring * f32(0.07))
			< f32(0.08)
	else
		metal = dst * metalDstScl + f32(Simplex.noise3d(seed, 3, 0.4, 9, x, f32(y + 370), z) * f32(0.06)) < 0.045
	end
	if metal then
		out:set(Team.crux.color)
			:mul(f32(f32(0.8) + f32(Simplex.noise3d(seed, 1, 1, 9, x, f32(y + 99), z) * f32(0.4))))
			:lerp(Team.sharded.color, f32(f32(0.2) * Simplex.noise3d(seed, 1, 1, 9, x, f32(y + 999), z)))
	elseif
		captureDst * metalDstScl + f32(Simplex.noise3d(seed, 3, 0.4, 9, x, f32(y + 600), z) * f32(0.07))
		< 0.05 * lightScl
	then
		out:set(Team.sharded.color)
			:mul(f32(f32(0.7) + f32(Simplex.noise3d(seed, 1, 1, 9, x, f32(y + 99), z) * f32(0.4))))
			:lerp(Team.crux.color, f32(f32(0.3) * Simplex.noise3d(seed, 1, 1, 9, x, f32(y + 999), z)))
	end
end

function SerpuloPlanetGenerator.genTile(self: any, position: any, tile: any)
	tile.floor = self:getBlock(position, false)
	if tile.floor == Blocks.darkPanel6 then
		tile.floor = Blocks.darkPanel3
	end
	tile.block = tile.floor:asFloor().wall

	if Ridged.noise3d(self.seed + 1, position.x, position.y, position.z, 2, 22) > 0.31 then
		tile.block = Blocks.air
	end
end

function SerpuloPlanetGenerator.getBlock(self: any, position: any, visualOnly: boolean): any
	local seed, scl, arr, basePos = self.seed, self.scl, self.arr, self.basePos
	local height = self:rawHeight(position)
	local px, py, pz = f32(position.x * scl), f32(position.y * scl), f32(position.z * scl)

	local rad = scl
	local temp = Mathf.clamp(f32(math.abs(f32(py * 2)) / rad))
	local tnoise = Simplex.noise3d(seed, 7, 0.56, f32(1 / 3), px, f32(f32(py + 999) - f32(0.1)), pz)
	temp = Mathf.lerp(temp, tnoise, 0.5)
	height = f32(height * f32(1.2))
	height = Mathf.clamp(height)

	local tar = f32(
		f32(Simplex.noise3d(seed, 4, f32(0.55), 0.5, px, f32(py + 999), pz) * f32(0.3))
			+ f32(position:dst(0, 0, 1) * f32(0.2))
	)

	local columns = #arr[1]
	local row = arr[Mathf.clampInt(toInt(f32(temp * #arr)), 0, columns - 1) + 1]
	local res = row[Mathf.clampInt(toInt(f32(height * columns)), 0, columns - 1) + 1]
	if tar > 0.5 then
		return self.tars:get(res, res)
	else
		if visualOnly and position:within(basePos, f32(0.65)) then
			local dst = 999

			for _, sector in Planets.serpulo.sectors do
				if sector:hasEnemyBase() then
					dst = math.min(dst, position:dst(sector.tile.v))
				end
			end

			local freq, freq2 = f32(0.05), f32(0.07)
			local ring = if f32(basePos:dst(position) + 0) % freq < f32(freq / 2) then 1 else 0
			local noise = Simplex.noise3d(seed, 3, 0.4, 5.5, position.x, f32(position.y + 200), position.z)

			if f32(f32(f32(dst * f32(0.85)) + f32(noise * f32(0.015))) + f32(ring * f32(0.07))) < f32(0.15) then
				return if f32(basePos:dst(position) + f32(0.01)) % freq2 < f32(freq2 * f32(0.65))
					then Blocks.metalFloor
					else Blocks.darkPanel6
			end
		end
		return res
	end
end

function SerpuloPlanetGenerator.noiseAt(
	self: any,
	x: number,
	y: number,
	octaves: number,
	falloff: number,
	scl: number,
	mag: number
): number
	local vx, vy, vz = self.sector.rect:coordinates(x, y)
	return f32(Simplex.noise3d(self.seed, octaves, falloff, 1 / scl, f32(vx * 5), f32(vy * 5), f32(vz * 5)) * f32(mag))
end

-- Java's Room, local to generate().
local Room = {}
Room.__index = Room

function Room.new(gen: any, x: number, y: number, radius: number): any
	local self = setmetatable({ gen = gen, x = x, y = y, radius = radius, connected = ObjectSet.new() } :: any, Room)
	self.connected:add(self)
	return self
end

function Room.join(self: any, x1: number, y1: number, x2: number, y2: number)
	local gen = self.gen
	local rand = gen.rand
	local nscl = f32(rand:random(100, 140) * 6)
	local stroke = rand:randomInt(3, 9)
	local scl = f32(1 / nscl)
	gen:brush(
		gen:pathfind(x1, y1, x2, y2, function(tile: any): number
			return f32((if tile:solid() then 50 else 0) + f32(gen:noise(tile.x, tile.y, 2, f32(0.4), scl) * 500))
		end, Astar.manhattan),
		stroke
	)
end

-- Halfway to another room, moved a random way to avoid straight lines, and kept within the map's middle.
local function midpointTo(self: any, to: any, indirect: boolean): (number, number)
	local gen = self.gen
	local rand, width, height = gen.rand, gen.width, gen.height
	local x, y = self.x, self.y
	local midpoint = Tmp.v1:set(to.x, to.y):add(x, y):scl(0.5)
	rand:nextFloat()

	if indirect then
		local angle = f32(Angles.angle(to.x, to.y, x, y) + (if rand:chance(0.5) then 90 else -90))
		midpoint:add(Tmp.v2:set(1, 0):setAngle(angle):scl(f32(Tmp.v1:dst(x, y) * 2)))
	else
		-- add randomized offset to avoid straight lines
		midpoint:add(Tmp.v2:setToRandomDirection(rand):scl(Tmp.v1:dst(x, y)))
	end

	midpoint:sub(width / 2, height / 2):limit(f32(width / 2 / sqrt3)):add(width / 2, height / 2)

	return toInt(midpoint.x), toInt(midpoint.y)
end

function Room.connect(self: any, to: any)
	if not self.connected:add(to) or to == self then
		return
	end

	local mx, my = midpointTo(self, to, SerpuloPlanetGenerator.indirectPaths)

	self:join(self.x, self.y, mx, my)
	self:join(mx, my, to.x, to.y)
end

function Room.joinLiquid(self: any, x1: number, y1: number, x2: number, y2: number)
	local gen = self.gen
	local rand, tiles, width, height = gen.rand, gen.tiles, gen.width, gen.height
	local nscl = f32(rand:random(100, 140) * 6)
	local rad = rand:randomInt(7, 11)
	local avoid = 2 + rad
	local scl = f32(1 / nscl)
	local path = gen:pathfind(x1, y1, x2, y2, function(tile: any): number
		return f32(
			(if tile:solid() or not tile:floor().isLiquid then 70 else 0)
				+ f32(gen:noise(tile.x, tile.y, 2, f32(0.4), scl) * 500)
		)
	end, Astar.manhattan)
	path:each(function(t: any)
		-- don't place liquid paths near the core
		if Mathf.dst2(t.x, t.y, x2, y2) <= avoid * avoid then
			return
		end

		for x = -rad, rad do
			for y = -rad, rad do
				local wx, wy = t.x + x, t.y + y
				if Structs.inBounds(wx, wy, width, height) and Mathf.within(x, y, rad) then
					local other = tiles:getn(wx, wy)
					other:setBlock(Blocks.air)
					if Mathf.within(x, y, rad - 1) and not other:floor().isLiquid then
						local floor = other:floor()
						-- TODO does not respect tainted floors
						other:setFloor(
							if floor == Blocks.sand or floor == Blocks.salt
								then Blocks.sandWater
								else Blocks.darksandTaintedWater
						)
					end
				end
			end
		end
	end)
end

function Room.connectLiquid(self: any, to: any)
	if to == self then
		return
	end

	local mx, my = midpointTo(self, to, false)

	self:joinLiquid(self.x, self.y, mx, my)
	self:joinLiquid(mx, my, to.x, to.y)
end

-- Whether every tile within radius of (x, y) that's on the map passes.
local function allAround(tiles: any, x: number, y: number, radius: number, test: (any) -> boolean): boolean
	for cx = -radius, radius do
		for cy = -radius, radius do
			if cx * cx + cy * cy <= radius * radius then
				local tile = tiles:get(cx + x, cy + y)
				if tile ~= nil and not test(tile) then
					return false
				end
			end
		end
	end
	return true
end

local function openLiquid(tile: any): boolean
	return tile:floor().isLiquid and tile:block() == Blocks.air
end

local function deepLiquid(tile: any): boolean
	return not tile:floor().shallow and tile:floor().isLiquid
end

-- The ruins: base parts of nobody's, over scrap.
function SerpuloPlanetGenerator.generateRuins(self: any, playerSpawn: any, difficulty: number, ruinCount: number)
	local tiles, rand, width, height = self.tiles, self.rand, self.width, self.height
	local bases: any = (Vars :: any).bases
	local ints = IntSeq.new(idiv(width * height, 4))

	local padding = 25

	-- create list of potential positions
	for x = padding, width - padding - 1 do
		for y = padding, height - padding - 1 do
			local tile = tiles:getn(x, y)
			if not tile:solid() and (tile:drop() ~= nil or tile:floor().liquidDrop ~= nil) then
				ints:add(tile:pos())
			end
		end
	end

	ints:shuffle(rand)

	local placed = 0
	local diffRange = f32(0.4)
	-- try each position
	for i = 0, ints.size - 1 do
		if placed >= ruinCount then
			break
		end
		local val = ints:get(i)
		local x, y = Point2.x(val), Point2.y(val)

		-- do not overwrite player spawn
		if Mathf.within(x, y, playerSpawn.x, playerSpawn.y, 18) then
			continue
		end

		local range = f32(difficulty + rand:random(diffRange))

		local tile = tiles:getn(x, y)
		local part: any = nil
		if tile:overlay().itemDrop ~= nil then
			part = bases:forResource(tile:drop()):getFrac(range)
		elseif tile:floor().liquidDrop ~= nil and rand:chance(0.05) then
			part = bases:forResource(tile:floor().liquidDrop):getFrac(range)
		elseif rand:chance(0.05) then -- ore-less parts are less likely to occur.
			part = bases.parts:getFrac(range)
		end

		-- actually place the part
		if
			part ~= nil
			and BaseGenerator.tryPlace(part, x, y, Team.derelict, rand, function(cx: number, cy: number)
				local other = tiles:getn(cx, cy)
				if other:floor():hasSurface() then
					other:setOverlay(Blocks.oreScrap)
					for j = 1, 2 do
						for _, p in Geometry.d8Field do
							local t = tiles:get(cx + p.x * j, cy + p.y * j)
							if t ~= nil and t:floor():hasSurface() and rand:chance(if j == 1 then 0.4 else 0.2) then
								t:setOverlay(Blocks.oreScrap)
							end
						end
					end
				end
			end)
		then
			placed += 1

			local debrisRadius = idiv(math.max(part.schematic.width, part.schematic.height), 2) + 3
			Geometry.circle(x, y, tiles.width, tiles.height, debrisRadius, function(cx: number, cy: number)
				local dst = Mathf.dst(cx, cy, x, y)
				local removeChance = Mathf.lerp(f32(0.05), 0.5, f32(dst / debrisRadius))

				local other = tiles:getn(cx, cy)
				if other.build ~= nil and other:isCenter() then
					if other:team() == Team.derelict and rand:chance(removeChance) then
						other:remove()
					elseif rand:chance(0.5) then
						other.build.health = f32(other.build.health - rand:random(f32(other.build.health * f32(0.9))))
					end
				end
			end)
		end
	end
end

function SerpuloPlanetGenerator.generate_(self: any)
	local tiles, rand, width, height = self.tiles, self.rand, self.width, self.height
	local sector, seed = self.sector, self.seed
	local statics = SerpuloPlanetGenerator

	self:cells(4)
	self:distort(10, 12)

	local constraint = f32(1.3)
	local radius = f32(width / 2 / sqrt3)
	local rooms = rand:randomInt(2, 5)
	local roomseq = Seq.new()

	for _ = 1, rooms do
		local angle = rand:random(360)
		Tmp.v1:trns(angle, rand:random(f32(radius / constraint)))
		local rx = f32(width / 2 + Tmp.v1.x)
		local ry = f32(height / 2 + Tmp.v1.y)
		local maxrad = f32(radius - Tmp.v1:len())
		local rrad = math.min(rand:random(9, f32(maxrad / 2)), 30)
		roomseq:add(Room.new(self, toInt(rx), toInt(ry), toInt(rrad)))
	end

	-- check positions on the map to place the player spawn. this needs to be in the corner of the map
	local playerSpawn: any = nil
	local enemies = Seq.new()
	local enemySpawns = rand:randomInt(1, math.max(toInt(f32(sector.threat * 4)), 1))
	local offset = rand:nextInt(360)
	local length = f32(f32(width / f32(2.55)) - rand:randomInt(13, 23))
	local angleStep = 5
	local waterCheckRad = 5
	for i = 0, 359, angleStep do
		local angle = offset + i
		local cx = toInt(f32(width // 2 + Angles.trnsx(angle, length)))
		local cy = toInt(f32(height // 2 + Angles.trnsy(angle, length)))

		local waterTiles = 0

		-- check for water presence
		for rx = -waterCheckRad, waterCheckRad do
			for ry = -waterCheckRad, waterCheckRad do
				local tile = tiles:get(cx + rx, cy + ry)
				if tile == nil or tile:floor().liquidDrop ~= nil then
					waterTiles += 1
				end
			end
		end

		if waterTiles <= 4 or (i + angleStep >= 360) then
			playerSpawn = Room.new(self, cx, cy, rand:randomInt(8, 15))
			roomseq:add(playerSpawn)

			for _ = 1, enemySpawns do
				local enemyOffset = rand:range(60)
				Tmp.v1
					:set(cx - width // 2, cy - height // 2)
					:rotate(f32(180 + enemyOffset))
					:add(width // 2, height // 2)
				local espawn = Room.new(self, toInt(Tmp.v1.x), toInt(Tmp.v1.y), rand:randomInt(8, 16))
				roomseq:add(espawn)
				enemies:add(espawn)
			end

			break
		end
	end

	-- clear radius around each room
	for _, room in roomseq do
		self:erase(room.x, room.y, room.radius)
	end

	-- randomly connect rooms together
	local connections = rand:randomInt(math.max(rooms - 1, 1), rooms + 3)
	for _ = 1, connections do
		local from = roomseq:random(rand)
		from:connect(roomseq:random(rand))
	end

	for _, room in roomseq do
		playerSpawn:connect(room)
	end

	self:cells(1)

	local tlen = tiles.width * tiles.height
	local total, waters = 0, 0

	for i = 0, tlen - 1 do
		local tile = tiles:geti(i)
		if tile:block() == Blocks.air then
			total += 1
			if tile:floor().liquidDrop == Liquids.water then
				waters += 1
			end
		end
	end

	local naval = f32(waters / total) >= f32(0.19)

	-- create water pathway if the map is flooded
	if naval then
		for _, room in enemies do
			room:connectLiquid(playerSpawn)
		end
	end

	self:distort(10, 6)

	-- rivers
	self:pass(function(x: number, y: number)
		if self.block.solid then
			return
		end

		local v = sector.rect:project(x, y)

		local rr = f32(Simplex.noise2d(sector.id, 2, f32(0.6), f32(1 / 7), x, y) * f32(0.1))
		-- Upstream takes away rawHeight(v) * 0, which is 0: noise3d is never below 0, so the height is a number.
		local value = f32(Ridged.noise3d(2, v.x, v.y, v.z, 1, f32(1 / 55)) + rr)
		local rrscl = f32(f32(rr * 44) - 2)

		if value > f32(0.17) and not Mathf.within(x, y, playerSpawn.x, playerSpawn.y, f32(12 + rrscl)) then
			local deep = value > f32(f32(0.17) + f32(0.1))
				and not Mathf.within(x, y, playerSpawn.x, playerSpawn.y, f32(15 + rrscl))
			local floor = self.floor
			local spore = floor ~= Blocks.sand and floor ~= Blocks.salt
			-- do not place rivers on ice, they're frozen
			-- ignore pre-existing liquids
			if
				not (floor == Blocks.ice or floor == Blocks.iceSnow or floor == Blocks.snow or floor:asFloor().isLiquid)
			then
				self.floor = if spore
					then (if deep then Blocks.taintedWater else Blocks.darksandTaintedWater)
					elseif deep then Blocks.water
					elseif floor == Blocks.sand or floor == Blocks.salt then Blocks.sandWater
					else Blocks.darksandWater
			end
		end
	end)

	-- shoreline setup
	self:pass(function(x: number, y: number)
		if self.floor:asFloor().isLiquid and self.floor:asFloor().shallow then
			-- found something solid: skip replacing anything
			if not allAround(tiles, x, y, 3, openLiquid) then
				return
			end

			self.floor = if self.floor == Blocks.darksandTaintedWater then Blocks.taintedWater else Blocks.water
		end
	end)

	if naval then
		-- TODO code is very similar, but annoying to extract into a separate function
		self:pass(function(x: number, y: number)
			local floor = self.floor:asFloor()
			if floor.isLiquid and not floor:isDeep() and not floor.shallow then
				-- found something shallow: skip replacing anything
				if not allAround(tiles, x, y, 2, deepLiquid) then
					return
				end

				self.floor = if self.floor == Blocks.water then Blocks.deepwater else Blocks.taintedWater
			end
		end)
	end

	local ores = Seq.with(Blocks.oreCopper, Blocks.oreLead)
	local sv = sector.tile.v
	local poles = math.abs(sv.y)
	local nmag = 0.5
	local scl = 1
	local addscl = f32(1.3)

	if f32(f32(Simplex.noise3d(seed, 2, 0.5, scl, sv.x, sv.y, sv.z) * nmag) + poles) > f32(0.25 * addscl) then
		ores:add(Blocks.oreCoal)
	end

	if f32(f32(Simplex.noise3d(seed, 2, 0.5, scl, f32(sv.x + 1), sv.y, sv.z) * nmag) + poles) > f32(0.5 * addscl) then
		ores:add(Blocks.oreTitanium)
	end

	-- 218 doesn't have thorium generation due to proximity (TODO remove the special case and replace with hidden
	-- preset)
	if
		f32(f32(Simplex.noise3d(seed, 2, 0.5, scl, f32(sv.x + 2), sv.y, sv.z) * nmag) + poles)
			> f32(f32(0.7) * addscl)
		and sector.id ~= 218
	then
		ores:add(Blocks.oreThorium)
	end

	if rand:chance(0.25) then
		ores:add(Blocks.oreScrap)
	end

	local frequencies = FloatSeq.new()
	for i = 0, ores.size - 1 do
		frequencies:add(f32(f32(rand:random(f32(-0.1), f32(0.01)) - f32(i * f32(0.01))) + f32(poles * f32(0.04))))
	end

	self:pass(function(x: number, y: number)
		if not self.floor:asFloor():hasSurface() then
			return
		end

		local offsetX, offsetY = x - 4, y + 23
		for i = ores.size - 1, 0, -1 do
			local entry = ores:get(i)
			local freq = frequencies:get(i)
			if
				math.abs(f32(0.5 - self:noise(offsetX, offsetY + i * 999, 2, 0.7, 40 + i * 2)))
					> f32(0.22) + i * 0.01
				and math.abs(f32(0.5 - self:noise(offsetX, offsetY - i * 999, 1, 1, 30 + i * 4)))
					> f32(f32(0.37) + freq)
			then
				self.oreField = entry
				break
			end
		end

		if self.oreField == Blocks.oreScrap and rand:chance(0.33) then
			self.floor = Blocks.metalFloorDamaged
		end
	end)

	self:trimDark()

	self:median(2)

	self:inverseFloodFill(tiles:getn(playerSpawn.x, playerSpawn.y))

	self:tech()

	local dec = self.dec
	-- random stuff
	local function decorate(x: number, y: number)
		for _, p in Geometry.d4Field do
			local near = tiles:get(x + p.x, y + p.y)
			if near ~= nil and near:block() ~= Blocks.air then
				return
			end
		end

		if rand:chance(0.01) and self.floor:asFloor():hasSurface() and self.block == Blocks.air then
			self.block = dec:get(self.floor, self.floor:asFloor().decoration)
		end
	end

	self:pass(function(x: number, y: number)
		-- random moss
		if self.floor == Blocks.sporeMoss then
			if math.abs(f32(0.5 - self:noise(x - 90, y, 4, 0.8, 65))) > 0.02 then
				self.floor = Blocks.moss
			end
		end

		-- tar
		if self.floor == Blocks.darksand then
			if
				math.abs(f32(0.5 - self:noise(x - 40, y, 2, 0.7, 80))) > 0.25
				and math.abs(f32(0.5 - self:noise(x, y + sector.id * 10, 1, 1, 60))) > f32(0.41)
				and not roomseq:containsBoolf(function(r: any): boolean
					return Mathf.within(x, y, r.x, r.y, 30)
				end)
			then
				self.floor = Blocks.tar
			end
		end

		-- hotrock tweaks
		if self.floor == Blocks.hotrock then
			if math.abs(f32(0.5 - self:noise(x - 90, y, 4, 0.8, 80))) > 0.035 then
				self.floor = Blocks.basalt
			else
				self.oreField = Blocks.air
				local all = true
				for _, p in Geometry.d4Field do
					local other = tiles:get(x + p.x, y + p.y)
					if other == nil or (other:floor() ~= Blocks.hotrock and other:floor() ~= Blocks.magmarock) then
						all = false
					end
				end
				if all then
					self.floor = Blocks.magmarock
				end
			end
		elseif
			statics.genLakes
			and self.floor ~= Blocks.basalt
			and self.floor ~= Blocks.ice
			and self.floor:asFloor():hasSurface()
		then
			local noise = self:noise(x + 782, y, 5, 0.75, 260, 1)
			if
				noise > f32(0.67)
				and not roomseq:containsBoolf(function(e: any): boolean
					return Mathf.within(x, y, e.x, e.y, 14)
				end)
			then
				if noise > f32(0.72) then
					self.floor = if noise > f32(0.78)
						then Blocks.taintedWater
						elseif self.floor == Blocks.sand then Blocks.sandWater
						else Blocks.darksandTaintedWater
				else
					self.floor = if self.floor == Blocks.sand then self.floor else Blocks.darksand
				end
			end
		end

		if rand:chance(0.0075) then
			-- random spore trees
			local any = false
			local all = true
			for _, p in Geometry.d4Field do
				local other = tiles:get(x + p.x, y + p.y)
				if other ~= nil and other:block() == Blocks.air then
					any = true
				else
					all = false
				end
			end
			if
				any
				and (
					(self.block == Blocks.snowWall or self.block == Blocks.iceWall)
					or (all and self.block == Blocks.air and self.floor == Blocks.snow and rand:chance(0.03))
				)
			then
				self.block = if rand:chance(0.5) then Blocks.whiteTree else Blocks.whiteTreeDead
			end
		end

		decorate(x, y)
	end)

	local difficulty = sector.threat
	local ruinCount = rand:randomInt(-2, 4)

	if ruinCount > 0 then
		self:generateRuins(playerSpawn, difficulty, ruinCount)
	end

	-- remove invalid ores
	for _, tile in tiles do
		if tile:overlay().needsSurface and not tile:floor():hasSurface() then
			tile:setOverlay(Blocks.air)
		end
	end

	Schematics.placeLaunchLoadout(playerSpawn.x, playerSpawn.y)

	for _, espawn in enemies do
		tiles:getn(espawn.x, espawn.y):setOverlay(Blocks.spawn)
	end

	local rules = Vars.state.rules
	if sector:hasEnemyBase() then
		self.basegen:generate(
			tiles,
			enemies:map(function(r: any): any
				return tiles:getn(r.x, r.y)
			end),
			tiles:get(playerSpawn.x, playerSpawn.y),
			rules.waveTeam,
			sector,
			difficulty
		)

		rules.attackMode = true
		sector.info.attack = true
	else
		local winWave = 10 + 5 * toInt(math.max(f32(difficulty * 10), 1))
		rules.winWave = winWave
		sector.info.winWave = winWave
	end

	local waveTimeDec = f32(0.4)

	rules.waveSpacing = Mathf.lerp(60 * 65 * 2, 60 * 60 * 1, math.max(f32(difficulty - waveTimeDec), 0))
	rules.waves = true
	rules.env = sector.planet.defaultEnv
	rules.enemyCoreBuildRadius = 600

	-- spawn air only when spawn is blocked
	rules.spawns = Waves.generate(
		difficulty,
		Rand.new(sector.id),
		rules.attackMode,
		rules.attackMode and Vars.spawner:countGroundSpawns() == 0,
		naval
	)
end

function SerpuloPlanetGenerator.postGenerate(self: any, _tiles: any)
	local sector = self.sector
	if sector:hasEnemyBase() then
		self.basegen:postGenerate()

		-- spawn air enemies
		if Vars.spawner:countGroundSpawns() == 0 then
			local rules = Vars.state.rules
			rules.spawns = Waves.generate(sector.threat, Rand.new(sector.id), rules.attackMode, true, false)
		end
	end
end

return SerpuloPlanetGenerator
