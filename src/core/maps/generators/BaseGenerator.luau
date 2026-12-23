--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/BaseGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but placing schematics.

-- Builds an enemy base around its cores: base parts on the ores, walls around them, and a way out for ground units.
--
-- The translation:
--   - generate's and tryPlace's lambdas that return early are functions.
--   - tryPlace's two forms are one, posc optional. The random generator is a parameter, as in Java.
--   - The pass that replaces walls, which upstream wraps in if(false), is left out.
--
-- Partial (port/status.json): Schematics isn't ported, so a base with parts loaded errors "not yet ported" where it
-- would place or rotate one. With no parts loaded, generate does nothing, as upstream's.
local Angles = require("../../arc/math/Angles")
local Astar = require("../../ai/Astar")
local Attribute = require("../../world/meta/Attribute")
local Battery = require("../../world/blocks/power/Battery")
local Blocks = require("../../content/Blocks")
local BuildVisibility = require("../../world/meta/BuildVisibility")
local Door = require("../../world/blocks/defense/Door")
local Drill = require("../../world/blocks/production/Drill")
local Geometry = require("../../arc/math/geom/Geometry")
local Item = require("../../type/Item")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PayloadBlock = require("../../world/blocks/payloads/PayloadBlock")
local PayloadConveyor = require("../../world/blocks/payloads/PayloadConveyor")
local PowerNode = require("../../world/blocks/power/PowerNode")
local ShockMine = require("../../world/blocks/defense/ShockMine")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")
local Wall = require("../../world/blocks/defense/Wall")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt

local BaseGenerator = {}
BaseGenerator.__index = BaseGenerator

export type BaseGenerator = any

local axis, rotator = Vec2.new(), Vec2.new()

local range = 180
local insanity = false

-- Java's instanceof for a block's class.
local function isA(block: any, class: any): boolean
	local mt = getmetatable(block)
	while mt ~= nil do
		if mt == class then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Schematics, or an error: another part of the port.
local function schematics(): any
	error("BaseGenerator: not yet ported (Schematics)", 3)
end

function BaseGenerator.new(): any
	return setmetatable({ tiles = nil, cores = nil } :: any, BaseGenerator)
end

function BaseGenerator.getDifficultyWall(size: number, difficulty: number): any
	local wallsSmall = Vars.content:blocks():select(function(b: any): boolean
		return isA(b, Wall)
			and b:isVanilla()
			and b.size == size
			and not b.insulated
			and b.buildVisibility == BuildVisibility.shown
			and not isA(b, Door)
			and b:isOnPlanet(Vars.state:getPlanet())
	end)
	wallsSmall:sortFloatf(function(b: any): number
		return b.buildTime
	end)
	return wallsSmall:getFrac(f32(difficulty * f32(0.91)))
end

function BaseGenerator.generate(
	self: any,
	tiles: any,
	cores: any,
	spawnTile: any,
	team: any,
	sector: any,
	difficulty: number
)
	self.tiles = tiles
	self.cores = cores

	local bases: any = (Vars :: any).bases
	-- don't generate bases when there are no loaded schematics
	if bases.cores:isEmpty() then
		return
	end

	local rand = Mathf.rand
	rand:setSeed(sector.id)
	rand:nextDouble()

	local bracketRange = f32(0.17)
	local baseChance = Mathf.lerp(f32(0.7), f32(2.1), difficulty)
	local wallAngle = 70 -- 180 for full coverage
	local resourceChance = 0.5 * baseChance
	local nonResourceChance = 0.002 * baseChance
	local passes = if difficulty < 0.4 then 1 elseif difficulty < 0.8 then 3 else 5

	local wall = BaseGenerator.getDifficultyWall(1, difficulty)
	local wallLarge = BaseGenerator.getDifficultyWall(2, difficulty)

	for _, tile in cores do
		tile:clearOverlay()
		schematics().placeLoadout(
			bases.cores:getFrac(f32(f32(difficulty + rand:range(f32(0.4))) / f32(1.4))).schematic,
			tile.x,
			tile.y,
			team,
			false
		)

		-- fill core with every type of item (even non-material)
		local entity = tile.build
		for _, item in Vars.content:items() do
			entity.items:add(item, entity.block.itemCapacity)
		end
	end

	-- random schematics
	local function placeParts(tile: any)
		if not tile:block().alwaysReplace then
			return
		end

		if
			(
				(tile:overlay():asFloor().itemDrop ~= nil or (tile:drop() ~= nil and rand:chance(nonResourceChance)))
				or (tile:floor().liquidDrop ~= nil and rand:chance(nonResourceChance * 2))
			) and rand:chance(resourceChance)
		then
			local parts = bases:forResource(if tile:drop() ~= nil then tile:drop() else tile:floor().liquidDrop)
			if not parts:isEmpty() then
				BaseGenerator.tryPlace(
					parts:getFrac(f32(difficulty + rand:range(bracketRange))),
					tile.x,
					tile.y,
					team,
					rand
				)
			end
		elseif rand:chance(nonResourceChance) then
			BaseGenerator.tryPlace(bases.parts:getFrac(rand:random(1)), tile.x, tile.y, team, rand)
		end
	end
	for _ = 1, passes do
		self:pass(placeParts)
	end

	if wallAngle > 0 then
		-- small walls
		self:pass(function(tile: any)
			if tile:block().alwaysReplace then
				local any = false

				for _, p in Geometry.d4Field do
					local o = tiles:get(tile.x + p.x, tile.y + p.y)

					-- do not block payloads
					if o ~= nil and (isA(o:block(), PayloadConveyor) or isA(o:block(), PayloadBlock)) then
						return
					end
				end

				for _, p in Geometry.d8Field do
					if Angles.angleDist(Angles.angle(p.x, p.y), spawnTile:angleTo(tile)) > wallAngle then
						continue
					end

					local o = tiles:get(tile.x + p.x, tile.y + p.y)
					if o ~= nil and o:team() == team and not isA(o:block(), Wall) and not isA(o:block(), ShockMine) then
						any = true
						break
					end
				end

				if any then
					tile:setBlock(wall, team)
				end
			end
		end)

		-- large walls
		self:pass(function(curr: any)
			local walls = 0
			for cx = 0, 1 do
				for cy = 0, 1 do
					local tile = tiles:get(curr.x + cx, curr.y + cy)
					if
						tile == nil
						or tile:block().size ~= 1
						or (tile:block() ~= wall and not tile:block().alwaysReplace)
					then
						return
					end

					if tile:block() == wall then
						walls += 1
					end
				end
			end

			if walls >= 3 then
				curr:setBlock(wallLarge, team)
			end
		end)
	end

	local coreDst = 10 * 8

	-- clear path for ground units
	local waveTeam = Vars.state.rules.waveTeam
	for _, tile in cores do
		Astar.pathfind(tile, spawnTile, function(t: any): number
			return if t:team() == waveTeam and not t:within(tile, coreDst)
				then 100000
				elseif t:floor():hasSurface() then 1
				else 10
		end, function(t: any): boolean
			return not t:block():isStatic()
		end):each(function(t: any)
			if not t:within(tile, coreDst) then
				if t:team() == waveTeam then
					t:setBlock(Blocks.air)
				end

				for _, p in Geometry.d8Field do
					local other = t:nearby(p)
					if other ~= nil and other:team() == waveTeam then
						other:setBlock(Blocks.air)
					end
				end
			end
		end)
	end
end

function BaseGenerator.postGenerate(self: any)
	if self.tiles == nil then
		return
	end

	local waveTeam = Vars.state.rules.waveTeam
	for _, tile in self.tiles do
		if tile:isCenter() and tile:team() == waveTeam then
			if isA(tile:block(), PowerNode) then
				tile.build:configureAny({})
				tile.build:placed()
			elseif isA(tile:block(), Battery) then
				tile.build.power.status = 1
			end
		end
	end
end

function BaseGenerator.pass(self: any, cons: (any) -> ())
	local core = self.cores:first()
	local tiles = self.tiles
	core:circle(range, function(x: number, y: number)
		cons(tiles:getn(x, y))
	end)
end

-- Tries to place a base part at a certain location with a certain team. posc is called with each block's position once
-- the part is known to fit. Returns whether it did.
function BaseGenerator.tryPlace(
	part: any,
	x: number,
	y: number,
	team: any,
	random: any,
	posc: ((number, number) -> ())?
): boolean
	local world: any = Vars.world
	local rotation = random:rangeInt(2)
	axis:set(toInt(f32(part.schematic.width / 2)), toInt(f32(part.schematic.height / 2)))
	local Schematics = schematics()
	local result = Schematics.rotate(part.schematic, rotation)

	rotator:set(part.centerX, part.centerY):rotateAround(axis, rotation * 90)
	-- bottom left schematic corner
	local cx = x - toInt(rotator.x)
	local cy = y - toInt(rotator.y)

	if not insanity then
		for _, tile in result.tiles do
			local realX, realY = tile.x + cx, tile.y + cy
			if
				BaseGenerator.isTaken(tile.block, realX, realY)
				or (
					tile.block == Blocks.oilExtractor
					and tile.block:sumAttribute(Attribute.oil, realX, realY) <= f32(0.001)
				)
			then
				return false
			end
		end
	end

	-- only do callback after validation
	if posc ~= nil then
		for _, tile in result.tiles do
			posc(tile.x + cx, tile.y + cy)
		end
	end

	local item = part.required
	local needsItem = item ~= nil and isA(item, Item)
	if needsItem then
		for _, tile in result.tiles do
			if
				isA(tile.block, Drill)
				and (not insanity or not BaseGenerator.isTaken(tile.block, tile.x + cx, tile.y + cy))
			then
				tile.block:iterateTaken(tile.x + cx, tile.y + cy, function(ex: number, ey: number)
					local placed = world.tiles:get(ex, ey)

					if placed == nil then
						return
					end

					if placed:floor():hasSurface() then
						BaseGenerator.set(placed, item)
					end

					local rand = world.tiles:getc(ex + random:rangeInt(1), ey + random:rangeInt(1))
					if rand:floor():hasSurface() then
						-- random ores nearby to make it look more natural
						BaseGenerator.set(rand, item)
					end
				end)
			end
		end
	end

	Schematics.place(result, cx + idiv(result.width, 2), cy + idiv(result.height, 2), team, false)

	-- fill drills with items after placing
	if needsItem then
		for _, tile in result.tiles do
			if isA(tile.block, Drill) then
				local build = world:build(tile.x + cx, tile.y + cy)

				if build ~= nil and build.block == tile.block then
					build.items:add(item, build.block.itemCapacity)
				end
			end
		end
	end

	return true
end

function BaseGenerator.set(tile: any, item: any)
	local bases: any = (Vars :: any).bases
	if bases.ores:containsKey(item) then
		tile:setOverlay(bases.ores:get(item))
	elseif bases.oreFloors:containsKey(item) then
		tile:setFloor(bases.oreFloors:get(item))
	end
end

function BaseGenerator.isTaken(block: any, x: number, y: number): boolean
	local state, tilesize = Vars.state, Vars.tilesize
	local rules = state.rules
	if
		state.teams:anyEnemyCoresWithin(
			rules.waveTeam,
			f32(x * tilesize + block.offset),
			f32(y * tilesize + block.offset),
			f32(rules.enemyCoreBuildRadius + tilesize)
		)
	then
		return true
	end

	local offsetx = idiv(-(block.size - 1), 2)
	local offsety = idiv(-(block.size - 1), 2)
	local pad = 1

	for dx = -pad, block.size + pad - 1 do
		for dy = -pad, block.size + pad - 1 do
			if BaseGenerator.overlaps(dx + offsetx + x, dy + offsety + y) then
				return true
			end
		end
	end

	return false
end

function BaseGenerator.overlaps(x: number, y: number): boolean
	local world: any = Vars.world
	local tile = world.tiles:get(x, y)

	return tile == nil or not tile:block().alwaysReplace or world:getDarkness(x, y) > 0
end

return BaseGenerator
