--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/BasicGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the overloads' names below.

-- The passes a map generator is made of: ores, terrain, noise, cellular caves, decoration and the rest.
--
-- The translation:
--   - Java overloads generate, and subclasses override the forms on their own. generate(tiles, params) keeps the name
--     and generate(), the one a generator defines, is generate_ (CLAUDE.md, rule 3's trailing underscore).
--   - The noise functions of a position are one noise(x, y, ...), told apart by their count: (scl, mag), (octaves,
--     falloff, scl) and (octaves, falloff, scl, mag). The last is abstract, and what a subclass overrides, so it is
--     noiseAt on its own. noise(floor, block, octaves, falloff, scl, threshold), a pass, is noiseBlock.
--   - The ore field, which ore() shares its name with, is oreField.
--   - Each pass lets a host rest (Threads.rest) at every row or column. None of the shared temporaries is in use there.
--   - Java computes these partly in floats and partly in doubles. Each float step rounds; the doubles don't.
local Astar = require("../../ai/Astar")
local Blocks = require("../../content/Blocks")
local Geometry = require("../../arc/math/geom/Geometry")
local GridBits = require("../../arc/struct/GridBits")
local IntSeq = require("../../arc/struct/IntSeq")
local Loadouts = require("../../content/Loadouts")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Point2 = require("../../arc/math/geom/Point2")
local Rand = require("../../arc/math/Rand")
local Structs = require("../../arc/util/Structs")
local Threads = require("../../arc/util/Threads")
local Vars = require("../../Vars")
local WorldGenerator = require("./WorldGenerator")

local f32, toInt = Num.f32, Num.toInt
local d4, d8 = Geometry.d4Field, Geometry.d8Field
-- How many tiles to flood between two calls of Threads.rest.
local REST = 1024

local BasicGenerator = {}
BasicGenerator.__index = BasicGenerator

-- A generator, whichever its class: subclasses add fields of their own.
export type BasicGenerator = any

function BasicGenerator.construct(self: any)
	self.rand = Rand.new()
	self.width = 0
	self.height = 0
	self.tiles = nil

	-- for drawing
	self.floor = nil
	self.block = nil
	self.oreField = nil

	self.defaultLoadout = Loadouts.basicShard
end

BasicGenerator.postGenerate = WorldGenerator.postGenerate

function BasicGenerator.generate(self: any, tiles: any, _params: any)
	self.tiles = tiles
	self.width = tiles.width
	self.height = tiles.height

	self:generate_()
end

function BasicGenerator.generate_(_self: any) end

-- median(radius), median(radius, percentile) and median(radius, percentile, targetFloor).
function BasicGenerator.median(self: any, radius: number, percentileOr: number?, targetFloor: any?)
	local percentile = percentileOr or 0.5
	local tiles, width, height = self.tiles, self.width, self.height
	local size = tiles.width * tiles.height
	local blocks = buffer.create(size * 2)
	local floors = buffer.create(size * 2)

	-- What each tile has, and Geometry.circle's offsets, found once.
	local floorIds, blockIds = buffer.create(size * 2), buffer.create(size * 2)
	for i = 0, size - 1 do
		local tile = tiles:geti(i)
		buffer.writei16(floorIds, i * 2, tile:floorID())
		buffer.writei16(blockIds, i * 2, tile:blockID())
	end
	local aroundX, aroundY, around = {}, {}, {}
	for dx = -radius, radius do
		for dy = -radius, radius do
			if Mathf.within(dx, dy, radius) then
				table.insert(aroundX, dx)
				table.insert(aroundY, dy)
				table.insert(around, (dx + dy * width) * 2)
			end
		end
	end
	local all = #around

	-- Writes the median of the ids around a tile. Most have a single one all around.
	local values: { number } = {}
	local function writeMedian(ids: buffer, to: buffer, x: number, y: number, inside: boolean)
		local at = (x + y * width) * 2
		local count = 0
		if inside then
			local first = buffer.readi16(ids, at)
			local same = true
			for i, offset in around do
				local id = buffer.readi16(ids, at + offset)
				values[i] = id
				same = same and id == first
			end
			if same then
				buffer.writei16(to, at, first)
				return
			end
			count = all
		else
			table.clear(values)
			for i, dx in aroundX do
				local ox, oy = x + dx, y + aroundY[i]
				if ox >= 0 and oy >= 0 and ox < width and oy < height then
					count += 1
					values[count] = buffer.readi16(ids, (ox + oy * width) * 2)
				end
			end
		end
		table.sort(values)
		buffer.writei16(to, at, values[Mathf.clampInt(toInt(count * percentile), 0, count - 1) + 1])
	end

	tiles:each(function(x: number, y: number)
		if y == 0 then
			Threads.rest()
		end
		if targetFloor ~= nil and tiles:getn(x, y):floor() ~= targetFloor then
			return
		end

		local inside = x >= radius and y >= radius and x < width - radius and y < height - radius
		writeMedian(floorIds, floors, x, y, inside)
		writeMedian(blockIds, blocks, x, y, inside)
	end)

	local content = Vars.content
	self:pass(function(x: number, y: number)
		if targetFloor ~= nil and self.floor ~= targetFloor then
			return
		end

		local at = (x + y * width) * 2
		self.block = content:block(buffer.readi16(blocks, at))
		self.floor = content:block(buffer.readi16(floors, at))
	end)
end

function BasicGenerator.ores(self: any, ores: any)
	self:pass(function(x: number, y: number)
		if not self.floor:asFloor():hasSurface() then
			return
		end

		local offsetX, offsetY = x - 4, y + 23
		for i = ores.size - 1, 0, -1 do
			local entry = ores:get(i)
			if
				math.abs(f32(0.5 - self:noise(offsetX, offsetY + i * 999, 2, 0.7, 40 + i * 2))) > f32(0.26)
				and math.abs(f32(0.5 - self:noise(offsetX, offsetY - i * 999, 1, 1, 30 + i * 4))) > f32(0.37)
			then
				self.oreField = entry
				break
			end
		end
	end)
end

function BasicGenerator.ore(self: any, dest: any, src: any, i: number, thresh: number)
	local step = f32(i * 999)
	local scl1, scl2 = f32(40 + f32(i * 2)), f32(30 + f32(i * 4))
	local above1, above2 = f32(f32(0.26) * thresh), f32(f32(0.37) * thresh)
	self:pass(function(x: number, y: number)
		if self.floor ~= src then
			return
		end

		if
			math.abs(f32(0.5 - self:noise(x, f32(y + step), 2, 0.7, scl1))) > above1
			and math.abs(f32(0.5 - self:noise(x, f32(y - step), 1, 1, scl2))) > above2
		then
			self.oreField = dest
		end
	end)
end

function BasicGenerator.oreAround(self: any, ore: any, wall: any, radius: number, scl: number, thresh: number)
	local tiles = self.tiles
	local reach = f32(radius + f32(0.001))

	local function found(x: number, y: number): boolean
		for dx = x - radius, x + radius do
			for dy = y - radius, y + radius do
				if Mathf.within(dx, dy, x, y, reach) and tiles:inInt(dx, dy) and tiles:get(dx, dy):block() == wall then
					return true
				end
			end
		end
		return false
	end

	for _, tile in tiles do
		local x, y = tile.x, tile.y
		if x == 0 then
			Threads.rest()
		end

		if
			tile:block() == Blocks.air
			and tile:floor():hasSurface()
			and self:noise(x, y + ore.id * 999, scl, 1) > thresh
		then
			if found(x, y) then
				tile:setOverlay(ore)
			end
		end
	end
end

function BasicGenerator.wallOre(self: any, src: any, dest: any, scl: number, thresh: number)
	local overlay = dest:isOverlay()
	local tiles = self.tiles
	self:pass(function(x: number, y: number)
		if self.block ~= Blocks.air then
			local empty = false
			for _, p in d8 do
				local other = tiles:get(x + p.x, y + p.y)
				if other ~= nil and other:block() == Blocks.air then
					empty = true
					break
				end
			end

			if empty and self:noise(x + 78, y, 4, f32(0.7), scl, 1) > thresh and self.block == src then
				if overlay then
					self.oreField = dest
				else
					self.block = dest
				end
			end
		end
	end)
end

function BasicGenerator.cliffs(self: any)
	local tiles = self.tiles
	for _, tile in tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		if not tile:block():isStatic() or tile:block() == Blocks.cliff then
			continue
		end

		local rotation = 0
		for i, p in d8 do
			local other = tiles:get(tile.x + p.x, tile.y + p.y)
			if other ~= nil and not other:block():isStatic() then
				rotation = bit32.bor(rotation, bit32.lshift(1, i - 1))
			end
		end

		if rotation ~= 0 then
			tile:setBlock(Blocks.cliff)
		end

		tile.data = Num.int8(rotation)
	end

	for _, tile in tiles do
		if tile:block() ~= Blocks.cliff and tile:block():isStatic() then
			tile:setBlock(Blocks.air)
		end
	end
end

function BasicGenerator.terrain(self: any, dst: any, scl: number, mag: number, cmag: number)
	local width, height = self.width, self.height
	self:pass(function(x: number, y: number)
		local rocks = f32(
			f32(self:noise(x, y, 5, 0.5, scl) * mag) + f32(Mathf.dst(f32(x / width), f32(y / height), 0.5, 0.5) * cmag)
		)

		local edgeDist = math.min(x, y, math.abs(x - (width - 1)), math.abs(y - (height - 1)))
		local transition = 5
		if edgeDist < transition then
			rocks += (transition - edgeDist) / transition / 1.5
		end

		if rocks > 0.9 then
			self.block = dst
		end
	end)
end

function BasicGenerator.noiseBlock(
	self: any,
	floor: any,
	block: any,
	octaves: number,
	falloff: number,
	scl: number,
	threshold: number
)
	local tiles = self.tiles
	self:pass(function(x: number, y: number)
		-- Upstream passes these in this order: the octaves and falloff are the position, and scl the octaves.
		if self:noise(octaves, falloff, scl, x, y) > threshold then
			local tile = tiles:getn(x, y)
			self.floor = floor
			if tile:block().solid then
				self.block = block
			end
		end
	end)
end

function BasicGenerator.overlay(
	self: any,
	floor: any,
	block: any,
	chance: number,
	octaves: number,
	falloff: number,
	scl: number,
	threshold: number
)
	local tiles, rand = self.tiles, self.rand
	self:pass(function(x: number, y: number)
		if
			self:noise(x, y, octaves, falloff, scl) > threshold
			and rand:chance(chance)
			and tiles:getn(x, y):floor() == floor
		then
			self.oreField = block
		end
	end)
end

-- tech() and tech(floor1, floor2, wall).
function BasicGenerator.tech(self: any, floor1Or: any?, floor2Or: any?, wallOr: any?)
	local floor1 = floor1Or or Blocks.darkPanel3
	local floor2 = floor2Or or Blocks.darkPanel4
	local wall = wallOr or Blocks.darkMetal

	local secSize = 20
	local rand = self.rand
	self:pass(function(x: number, y: number)
		if not self.floor:asFloor():hasSurface() then
			return
		end

		local mx, my = x % secSize, y % secSize
		local sclx, scly = x // secSize, y // secSize
		if
			self:noise(sclx, scly, f32(0.2), 1) > f32(0.63)
			and self:noise(sclx, scly + 999, 200, 1) > f32(0.6)
			and (mx == 0 or my == 0 or mx == secSize - 1 or my == secSize - 1)
		then
			if rand:chance(self:noise(x + 0x231523, y, 40, 1)) then
				self.floor = floor1
				if Mathf.dst(mx, my, secSize // 2, secSize // 2) > secSize / 2 + 2 then
					self.floor = floor2
				end
			end

			if self.block.solid and rand:chance(0.7) then
				self.block = wall
			end
		end
	end)
end

function BasicGenerator.distort(self: any, scl: number, mag: number)
	local tiles = self.tiles
	local size = tiles.width * tiles.height
	local blocks = buffer.create(size * 2)
	local floors = buffer.create(size * 2)
	local half = f32(mag / 2)

	tiles:each(function(x: number, y: number)
		if y == 0 then
			Threads.rest()
		end
		local idx = y * tiles.width + x
		local cx = f32(f32(x + self:noise(x - 155, y - 200, scl, mag)) - half)
		local cy = f32(f32(y + self:noise(x + 155, y + 155, scl, mag)) - half)
		local other =
			tiles:getn(Mathf.clampInt(toInt(cx), 0, tiles.width - 1), Mathf.clampInt(toInt(cy), 0, tiles.height - 1))
		buffer.writei16(blocks, idx * 2, other:block().id)
		buffer.writei16(floors, idx * 2, other:floor().id)
	end)

	local content = Vars.content
	for i = 0, size - 1 do
		if i % tiles.width == 0 then
			Threads.rest()
		end
		local tile = tiles:geti(i)
		local floor: any = content:block(buffer.readi16(floors, i * 2))
		tile:setFloor(floor:asFloor())
		tile:setBlock(content:block(buffer.readi16(blocks, i * 2)))
	end
end

function BasicGenerator.scatter(self: any, target: any, dst: any, chance: number)
	local rand = self.rand
	self:pass(function(_x: number, _y: number)
		if not rand:chance(chance) then
			return
		end
		if self.floor == target then
			self.floor = dst
		elseif self.block == target then
			self.block = dst
		end
	end)
end

function BasicGenerator.each(self: any, r: (number, number) -> ())
	for x = 0, self.width - 1 do
		Threads.rest()
		for y = 0, self.height - 1 do
			r(x, y)
		end
	end
end

-- cells(iterations) and cells(iterations, birthLimit, deathLimit, cradius).
function BasicGenerator.cells(
	self: any,
	iterations: number,
	birthLimitOr: number?,
	deathLimitOr: number?,
	cradiusOr: number?
)
	local birthLimit = birthLimitOr or 16
	local deathLimit = deathLimitOr or 16
	local cradius = cradiusOr or 3

	local tiles = self.tiles
	local width, height = tiles.width, tiles.height
	-- Upstream's are GridBits: a byte to a cell here, which is read 28 times for each.
	local write = buffer.create(width * height)
	local read = buffer.create(width * height)

	tiles:each(function(x: number, y: number)
		buffer.writeu8(read, x + y * width, if tiles:get(x, y):block():isAir() then 0 else 1)
	end)

	-- The cells around one, which upstream finds anew for each.
	local aroundX, aroundY = {}, {}
	for cx = -cradius, cradius do
		for cy = -cradius, cradius do
			if (cx ~= 0 or cy ~= 0) and Mathf.within(cx, cy, cradius) then
				table.insert(aroundX, cx)
				table.insert(aroundY, cy)
			end
		end
	end

	for _ = 1, iterations do
		tiles:each(function(x: number, y: number)
			if y == 0 then
				Threads.rest()
			end
			local alive = 0

			local at = x + y * width
			if x >= cradius and y >= cradius and x < width - cradius and y < height - cradius then
				for i, cx in aroundX do
					alive += buffer.readu8(read, at + cx + aroundY[i] * width)
				end
			else
				for i, cx in aroundX do
					local ox, oy = x + cx, y + aroundY[i]
					if not Structs.inBounds(ox, oy, width, height) then
						alive += 1
					else
						alive += buffer.readu8(read, ox + oy * width)
					end
				end
			end

			local lives = if buffer.readu8(read, at) ~= 0 then alive >= deathLimit else alive > birthLimit
			buffer.writeu8(write, at, if lives then 1 else 0)
		end)

		-- flush results
		buffer.copy(read, 0, write)
	end

	for _, t in tiles do
		t:setBlock(if buffer.readu8(read, t.x + t.y * width) == 0 then Blocks.air else t:floor().wall)
	end
end

-- noise(x, y, scl, mag), noise(x, y, octaves, falloff, scl) and noise(x, y, octaves, falloff, scl, mag).
function BasicGenerator.noise(self: any, x: number, y: number, a: number, b: number, scl: number?, mag: number?): number
	if scl == nil then
		return self:noiseAt(x, y, 1, 1, a, b)
	end
	return self:noiseAt(x, y, a, b, scl, mag or 1)
end

function BasicGenerator.noiseAt(
	_self: any,
	_x: number,
	_y: number,
	_octaves: number,
	_falloff: number,
	_scl: number,
	_mag: number
): number
	error("AbstractMethodError: BasicGenerator.noise", 2)
end

function BasicGenerator.pass(self: any, r: (number, number) -> ())
	for _, tile in self.tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		self.floor = tile.floorField
		self.block = tile.blockField
		self.oreField = tile.overlayField
		r(tile.x, tile.y)
		-- Setting the floor or the overlay that a tile has does nothing, and most keep theirs.
		if self.floor ~= tile.floorField then
			tile:setFloor(self.floor:asFloor())
		end
		if self.block ~= tile.blockField then
			tile:setBlock(self.block)
		end
		if self.oreField ~= tile.overlayField then
			tile:setOverlay(self.oreField)
		end
	end
end

function BasicGenerator.nearWall(self: any, x: number, y: number): boolean
	local tiles, air = self.tiles, Blocks.air
	for _, p in d8 do
		local other = tiles:get(x + p.x, y + p.y)
		if other ~= nil and other.blockField ~= air then
			return true
		end
	end
	return false
end

function BasicGenerator.nearAir(self: any, x: number, y: number): boolean
	for _, p in d4 do
		local other = self.tiles:get(x + p.x, y + p.y)
		if other ~= nil and other:block() == Blocks.air then
			return true
		end
	end
	return false
end

function BasicGenerator.removeWall(self: any, cx: number, cy: number, rad: number, pred: (any) -> boolean)
	for x = -rad, rad do
		for y = -rad, rad do
			local wx, wy = cx + x, cy + y
			if Structs.inBounds(wx, wy, self.width, self.height) and Mathf.within(x, y, rad) then
				local other = self.tiles:getn(wx, wy)
				if pred(other:block()) then
					other:setBlock(Blocks.air)
				end
			end
		end
	end
end

function BasicGenerator.near(self: any, cx: number, cy: number, rad: number, block: any): boolean
	for x = -rad, rad do
		for y = -rad, rad do
			local wx, wy = cx + x, cy + y
			if Structs.inBounds(wx, wy, self.width, self.height) and Mathf.within(x, y, rad) then
				local other = self.tiles:getn(wx, wy)
				if other:block() == block then
					return true
				end
			end
		end
	end
	return false
end

function BasicGenerator.decoration(self: any, chance: number)
	local world, rand = Vars.world, self.rand
	self:pass(function(x: number, y: number)
		for _, p in d4 do
			local near = world:tile(x + p.x, y + p.y)
			if near ~= nil and near:block() ~= Blocks.air then
				return
			end
		end

		if rand:chance(chance) and self.floor:asFloor():hasSurface() and self.block == Blocks.air then
			self.block = self.floor:asFloor().decoration
		end
	end)
end

function BasicGenerator.blend(self: any, floor: any, around: any, radius: number)
	local tiles = self.tiles
	local r2 = f32(radius * radius)
	local cap = Mathf.ceil(radius)
	local max = tiles.width * tiles.height
	local dest = around:asFloor()

	for i = 0, max - 1 do
		if i % tiles.width == 0 then
			Threads.rest()
		end
		local tile = tiles:geti(i)
		if tile:floor() == floor or tile:block() == floor then
			for cx = -cap, cap do
				for cy = -cap, cap do
					if cx * cx + cy * cy <= r2 then
						local other = tiles:get(tile.x + cx, tile.y + cy)

						if other ~= nil and other:floor() ~= floor then
							other:setFloor(dest)
						end
					end
				end
			end
		end
	end
end

function BasicGenerator.brush(self: any, path: any, rad: number)
	local count = 0
	path:each(function(tile: any)
		if count % 32 == 0 then
			Threads.rest()
		end
		count += 1
		self:erase(tile.x, tile.y, rad)
	end)
end

function BasicGenerator.erase(self: any, cx: number, cy: number, rad: number)
	for x = -rad, rad do
		for y = -rad, rad do
			local wx, wy = cx + x, cy + y
			if Structs.inBounds(wx, wy, self.width, self.height) and Mathf.within(x, y, rad) then
				local other = self.tiles:getn(wx, wy)
				other:setBlock(Blocks.air)
			end
		end
	end
end

function BasicGenerator.pathfind(
	_self: any,
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	th: any,
	dh: any
): any
	-- world:getDarkness(tile.x, tile.y) <= 1
	local edge = (Vars.world :: any):edgeDarkness()
	return Astar.pathfind(startX, startY, endX, endY, th, dh, function(tile: any): boolean
		return edge(tile.x, tile.y) <= 1 and (tile.data <= 1 or not tile:isDarkened())
	end)
end

function BasicGenerator.trimDark(self: any)
	local tiles = self.tiles
	local edge = (Vars.world :: any):edgeDarkness()
	-- world:getDarkness(x, y) > 0
	local function dark(x: number, y: number): boolean
		if edge(x, y) > 0 then
			return true
		end
		local tile = tiles:get(x, y)
		return tile ~= nil and tile.data > 0 and tile:isDarkened()
	end
	for _, tile in tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		local any = dark(tile.x, tile.y)
		for _, p in d4 do
			if any then
				break
			end
			any = dark(tile.x + p.x, tile.y + p.y)
		end

		if any then
			tile:setBlock(tile:floor().wall)
		end
	end
end

function BasicGenerator.inverseFloodFill(self: any, start: any)
	local tiles = self.tiles
	local used = GridBits.new(tiles.width, tiles.height)

	local arr = IntSeq.new()
	arr:add(start:pos())
	local popped = 0
	while not arr:isEmpty() do
		popped += 1
		if popped % REST == 0 then
			Threads.rest()
		end
		local i = arr:pop()
		local x, y = Point2.x(i), Point2.y(i)
		used:set(x, y)
		for _, point in d4 do
			local newx, newy = x + point.x, y + point.y
			if tiles:inInt(newx, newy) then
				local child = tiles:getn(newx, newy)
				if child:block() == Blocks.air and not used:get(child.x, child.y) then
					used:set(child.x, child.y)
					arr:add(child:pos())
				end
			end
		end
	end

	for _, tile in tiles do
		if not used:get(tile.x, tile.y) and tile:block() == Blocks.air then
			tile:setBlock(tile:floor().wall)
		end
	end
end

return BasicGenerator
