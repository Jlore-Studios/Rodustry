--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/PlanetGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the forms of generate have names of their own.

-- What makes a planet's sectors: each one's tiles, its size and weather, and which sector launches to it. It is also
-- the planet's mesher, which gives the globe its heights and colors.
--
-- The translation:
--   - generate(tiles, sec, params) is generateTilesSector, apart from BasicGenerator's generate(tiles, params), which
--     it ends in (BasicGenerator's header says why its forms don't share a name).
--   - The HexMesher defaults are copied in, as a class that implements an interface does (CLAUDE.md, rule 3).
local BasicGenerator = require("./BasicGenerator")
local Blocks = require("../../content/Blocks")
local Core = require("../../arc/Core")
local Fonts = require("../../ui/Fonts")
local HexMesher = require("../../graphics/g3d/HexMesher")
local Iconc = require("../../gen/Iconc")
local ItemSeq = require("../../type/ItemSeq")
local Liquids = require("../../content/Liquids")
local Num = require("../../java/Num")
local ObjectIntMap = require("../../arc/struct/ObjectIntMap")
local ObjectSet = require("../../arc/struct/ObjectSet")
local Simplex = require("../../arc/util/noise/Simplex")
local Threads = require("../../arc/util/Threads")
local Tile = require("../../world/Tile")
local TileGen = require("../../world/TileGen")
local Vars = require("../../Vars")
local Weather = require("../../type/Weather")
local Weathers = require("../../content/Weathers")

local f32, int32, toInt = Num.f32, Num.int32, Num.toInt

local PlanetGenerator = setmetatable({}, BasicGenerator)
PlanetGenerator.__index = PlanetGenerator

export type PlanetGenerator = any

local tmpItems: any = nil

function PlanetGenerator.construct(self: any)
	BasicGenerator.construct(self)
	self.baseSeed = 0
	self.seed = 0
	self.sector = nil
end

PlanetGenerator.getHeight = HexMesher.getHeight
PlanetGenerator.getColor = HexMesher.getColor
PlanetGenerator.getEmissiveColor = HexMesher.getEmissiveColor
PlanetGenerator.isEmissive = HexMesher.isEmissive
PlanetGenerator.skip = HexMesher.skip

function PlanetGenerator.generateSector(_self: any, _sector: any) end

function PlanetGenerator.onSectorCaptured(_self: any, _sector: any) end

function PlanetGenerator.onSectorLost(_self: any, _sector: any) end

function PlanetGenerator.beforeSaveWrite(_self: any, _sector: any) end

function PlanetGenerator.getLockedText(_self: any, _hovered: any, out: any)
	out:append("[gray]"):append(utf8.char(Iconc.codes.lock)):append(" "):append(Core.bundle:get("locked"))
end

function PlanetGenerator.getLockedIcon(_self: any, hovered: any): any
	if hovered.preset == nil and not hovered.planet.allowLaunchToNumbered then
		return nil
	end
	return Fonts.getLargeIcon("lock")
end

-- Whether to allow landing on the specified procedural sector.
function PlanetGenerator.allowLanding(_self: any, sector: any): boolean
	return sector.planet.allowLaunchToNumbered
		and (sector:hasBase() or sector:near():containsBoolf(function(s: any): boolean
			return s:hasBase()
		end))
end

local function free(s: any): boolean
	return s:hasBase() and not s:isAttacked()
end

function PlanetGenerator.findLaunchCandidate(_self: any, destination: any, selected: any?): any?
	if not destination:allowLaunchLoadout() and destination.preset ~= nil then
		if tmpItems == nil then
			tmpItems = ItemSeq.new()
		end
		tmpItems:clear()

		local rules = destination.preset.generator.map:rules()
		for _, stack in rules.loadout do
			if stack.item:isOnPlanet(destination.planet) then
				tmpItems:add(stack.item, stack.amount)
			end
		end

		-- currently played (selected) sector has all the resources
		if
			selected ~= nil
			and selected.planet == destination.planet
			and selected:hasBase()
			and selected:items():has(tmpItems)
			and not selected:isAttacked()
		then
			return selected
		else
			-- find the closest sector that has resources (ranked by distance, not item quantity)
			return destination.planet.sectors:minFloatf(function(s: any): boolean
				return free(s) and s:items():has(tmpItems)
			end, function(s: any): number
				return s.tile.v:dst(destination.tile.v)
			end)
		end
	else
		local launchSector: any = if selected ~= nil
				and selected.planet == destination.planet
				and selected:hasBase()
				and not selected:isAttacked()
			then selected
			else nil
		-- directly nearby.
		if destination:near():contains(launchSector) then
			return launchSector
		end

		local launchFrom = launchSector
		if launchFrom == nil or destination.preset == nil then
			launchFrom = destination:near():find(free)
			if launchFrom == nil and destination.preset ~= nil then
				if launchSector ~= nil then
					return launchSector
				end
				launchFrom = destination.planet.sectors:minFloatf(free, function(s: any): number
					return s.tile.v:dst2(destination.tile.v)
				end)
			end
		end

		return launchFrom
	end
end

-- Whether to allow landing on the specified procedural sector.
function PlanetGenerator.allowAcceleratorLanding(_self: any, sector: any): boolean
	return sector.planet.allowLaunchToNumbered
end

local function has(name: string, part: string): boolean
	return string.find(name, part, 1, true) ~= nil
end

function PlanetGenerator.addWeather(_self: any, _sector: any, rules: any)
	rules.weather:clear()

	-- apply weather based on terrain
	local floorc = ObjectIntMap.new()
	local content = ObjectSet.new()

	local world: any = Vars.world
	-- Inside of these, in a sector with a preset, a tile is as dark as addDarkness left it (World.getDarkness).
	local state: any = Vars.state
	local minX, minY, maxX, maxY = 0, 0, world:width() - 1, world:height() - 1
	if state.rules.limitMapArea then
		minX, minY = state.rules.limitX, state.rules.limitY
		maxX, maxY = minX + state.rules.limitWidth - 1, minY + state.rules.limitHeight - 1
	end
	local preset = not state:hasSector() or state:getSector().preset ~= nil
	-- The tiles past the first of each kind, a floor, an overlay and a block: they count, and add no other content.
	local further: { [number]: number } = {}
	local firsts: { any } = {}

	for _, tile in world.tiles do
		local x, y = tile.x, tile.y
		if x == 0 then
			Threads.rest()
		end
		if preset and x > minX + 2 and x < maxX - 2 and y > minY + 2 and y < maxY - 2 then
			if tile.data >= 3 and tile:isDarkened() then
				continue
			end
		elseif world:getDarkness(x, y) >= 3 then
			continue
		end

		local kind = tile:floor().id + tile:overlay().id * 65536 + tile:block().id * 4294967296
		local count = further[kind]
		if count ~= nil then
			further[kind] = count + 1
			continue
		end
		further[kind] = 0
		table.insert(firsts, { kind = kind, floor = tile:floor(), overlay = tile:overlay(), block = tile:block() })

		local liquid = tile:floor().liquidDrop
		if tile:floor().itemDrop ~= nil then
			content:add(tile:floor().itemDrop)
		end
		if tile:overlay().itemDrop ~= nil then
			content:add(tile:overlay().itemDrop)
		end
		if liquid ~= nil then
			content:add(liquid)
		end

		if not tile:block():isStatic() then
			floorc:increment(tile:floor())
			if tile:overlay() ~= Blocks.air then
				floorc:increment(tile:overlay())
			end
		end
	end

	for _, first in firsts do
		local count = further[first.kind]
		if count > 0 and not first.block:isStatic() then
			floorc:increment(first.floor, count)
			if first.overlay ~= Blocks.air then
				floorc:increment(first.overlay, count)
			end
		end
	end

	-- sort counts in descending order
	local entries = floorc:entries():toArray()
	entries:sortFloatf(function(e: any): number
		return -e.value
	end)
	-- remove all blocks occurring < 30 times - unimportant
	entries:removeAll(function(e: any): boolean
		return e.value < 30
	end)

	-- bad contains() code, but will likely never be fixed
	local first: any = if entries.size > 0 then entries:get(0).key else nil
	local hasSnow = first ~= nil and (has(first.name, "ice") or has(first.name, "snow"))
	local hasRain = first ~= nil and not hasSnow and content:contains(Liquids.water) and not has(first.name, "sand")
	local hasDesert = first ~= nil and not hasSnow and not hasRain and first == Blocks.sand
	local hasSpores = first ~= nil
		and (has(first.name, "spore") or has(first.name, "moss") or has(first.name, "tainted"))

	local WeatherEntry = Weather.WeatherEntry
	if hasSnow then
		rules.weather:add(WeatherEntry.new(Weathers.snow))
	end

	if hasRain then
		rules.weather:add(WeatherEntry.new(Weathers.rain))
		rules.weather:add(WeatherEntry.new(Weathers.fog))
	end

	if hasDesert then
		rules.weather:add(WeatherEntry.new(Weathers.sandstorm))
	end

	if hasSpores then
		rules.weather:add(WeatherEntry.new(Weathers.sporestorm))
	end
end

function PlanetGenerator.genTile(_self: any, _position: any, _tile: any) end

function PlanetGenerator.noiseAt(
	self: any,
	x: number,
	y: number,
	octaves: number,
	falloff: number,
	scl: number,
	mag: number
): number
	local vx, vy, vz = self.sector.rect:coordinates(x, y)
	return f32(Simplex.noise3d(0, octaves, falloff, 1 / scl, vx, vy, vz) * f32(mag))
end

-- The scaling factor for sector rects.
function PlanetGenerator.getSizeScl(_self: any): number
	return 3200
end

function PlanetGenerator.getSectorSize(self: any, sector: any): number
	local res = toInt(f32(sector.rect.radius * self:getSizeScl()))
	return if Num.imod(res, 2) == 0 then res else res + 1
end

function PlanetGenerator.generateTilesSector(self: any, tiles: any, sec: any, params: any)
	self.tiles = tiles
	self.seed = int32(params.seedOffset + self.baseSeed)
	self.sector = sec
	self.width = tiles.width
	self.height = tiles.height
	self.rand:setSeed(int32(sec.id + params.seedOffset + self.baseSeed))

	local gen = TileGen.new()
	local rect = sec.rect
	for y = 0, self.height - 1 do
		Threads.rest()
		for x = 0, self.width - 1 do
			gen:reset()
			local position = rect:project(f32(x / tiles.width), f32(y / tiles.height))

			self:genTile(position, gen)
			tiles:set(x, y, Tile.new(x, y, gen.floor, gen.overlay, gen.block))
		end
	end

	self:generate(tiles, params)
end

return PlanetGenerator
