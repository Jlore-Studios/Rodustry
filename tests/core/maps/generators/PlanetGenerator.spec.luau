--!strict
-- Rodustry: original file (GPL-3.0).
-- PlanetGenerator (src/core/maps/generators/PlanetGenerator.luau) and what comes with it: Java's sector sizes, sector
-- noise, weather by terrain and launch candidates, from data/upstream/vectors/generators.json
-- (tools/extract/VectorsMaps.java); then generateTilesSector's order, BlankPlanetGenerator, HexMesher and Loadouts.

local Core: any = require("../../../../src/core/arc/Core")
local Fonts: any = require("../../../../src/core/ui/Fonts")
local StringBuilder = require("../../../../src/core/java/StringBuilder")
local fs = require("@lune/fs")
local assert = require("../../../assert")
local keep = require("../../../keep")
local json = require("../../../../tools/json")
local maptiles = require("../../../maptiles")
local BlankPlanetGenerator = require("../../../../src/core/maps/generators/BlankPlanetGenerator")
local Blocks = require("../../../../src/core/content/Blocks")
local HexMesher = require("../../../../src/core/graphics/g3d/HexMesher")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items")
local Loadouts = require("../../../../src/core/content/Loadouts")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local PlanetGenerator = require("../../../../src/core/maps/generators/PlanetGenerator")
local Planets = require("../../../../src/core/content/Planets")
local Rand = require("../../../../src/core/arc/math/Rand")
local Rules = require("../../../../src/core/game/Rules")
local SectorInfo = require("../../../../src/core/game/SectorInfo")
local Tile = require("../../../../src/core/world/Tile")
local Tiles = require("../../../../src/core/world/Tiles")
local Vars = require("../../../../src/core/Vars")
local Weather = require("../../../../src/core/type/Weather")
local Weathers = require("../../../../src/core/content/Weathers")
local World = require("../../../../src/core/core/World")
local WorldParams = require("../../../../src/core/world/WorldParams")

local vectors = json.decode(fs.readFile("data/upstream/vectors/generators.json")).planet
local float = Num.intBitsToFloat

local function bits(x: number): number
	return Num.floatToRawIntBits(x) % 4294967296
end

-- PlanetGenerator is abstract; this is one with nothing of its own.
local BareGenerator = setmetatable({}, PlanetGenerator) :: any
BareGenerator.__index = BareGenerator

local function bare(): any
	local self = setmetatable({}, BareGenerator) :: any
	PlanetGenerator.construct(self)
	return self
end

local spec: { [string]: () -> () } = {}

spec["a new generator starts from seed 0, with no map"] = function()
	local generator = bare()
	assert.equal(generator.seed, 0, "seed")
	assert.equal(generator.baseSeed, 0, "baseSeed")
	assert.equal(generator.width, 0, "width")
	assert.equal(generator.height, 0, "height")
end

spec["getSectorSize gives Java's size for each of Serpulo's sectors"] = function()
	maptiles.withContent()
	local generator = bare()
	local bad: { string } = {}
	assert.equal(Planets.serpulo.sectors.size, #vectors.sizes)
	for i, want in vectors.sizes do
		local got = generator:getSectorSize(Planets.serpulo.sectors:get(i - 1))
		if got ~= want then
			table.insert(bad, `sector {i - 1}: {got}, Java {want}`)
		end
	end
	assert.none(bad, "sizes")
end

spec["a sector's noise is Java's to the bit"] = function()
	maptiles.withContent()
	local generator = bare()
	local bad: { string } = {}
	for _, case in vectors.noise do
		generator.sector = Planets.serpulo.sectors:get(case[1])
		local got =
			generator:noise(float(case[2]), float(case[3]), case[4], float(case[5]), float(case[6]), float(case[7]))
		if bits(got) ~= case[8] then
			table.insert(bad, `sector {case[1]}: {got}, Java {float(case[8])}`)
		end
	end
	assert.none(bad, "noise")
end

spec["addWeather gives a terrain Java's weather"] = function()
	maptiles.withContent()
	local generator = bare()
	local bad: { string } = {}
	for n, case in vectors.weather do
		Vars.world = World.new() :: any
		local tiles = Tiles.new(case.w, case.h)
		Vars.world.tiles = tiles
		for i = 0, case.w * case.h - 1 do
			local tile = maptiles.tile(i % case.w, i // case.w)
			local second = string.sub(case.tiles, i * 3 + 1, i * 3 + 1) == "1"
			tile.floorField = Vars.content:block(case.floors[if second then 2 else 1])
			tile.overlayField = Blocks.air
			tile.blockField = if string.sub(case.tiles, i * 3 + 2, i * 3 + 2) == "1"
				then Blocks.stoneWall
				else Blocks.air
			tile.data = tonumber(string.sub(case.tiles, i * 3 + 3, i * 3 + 3)) :: number
			tiles:seti(i, tile)
		end
		local rules = Rules.new()
		rules.weather:add(Weather.WeatherEntry.new(Weathers.snow))
		Mathf.rand:setSeed(case.rand)
		generator:addWeather(nil, rules)

		local got, want = {}, {}
		for _, entry in rules.weather do
			table.insert(
				got,
				`{entry.weather.name} {bits(entry.minFrequency)} {bits(entry.maxFrequency)} {bits(entry.minDuration)} {bits(
					entry.maxDuration
				)} {bits(entry.cooldown)}`
			)
		end
		for _, entry in case.weather do
			table.insert(want, table.concat(entry, " "))
		end
		if table.concat(got, ", ") ~= table.concat(want, ", ") then
			table.insert(bad, `map {n} ({table.concat(case.floors, ", ")}): {table.concat(got, ", ")}`)
		end
	end
	assert.none(bad, "weather")
end

spec["findLaunchCandidate and allowLanding choose as Java's do"] = function()
	maptiles.withContent()
	local generator = bare()
	local planet = Planets.serpulo
	local allowed = planet.allowLaunchLoadout
	local bad: { string } = {}
	local generators: { [any]: any } = {}
	for i = 0, planet.sectors.size - 1 do
		local preset = planet.sectors:get(i).preset
		if preset ~= nil and vectors.loadouts[preset.name] ~= nil then
			local loadout: { any } = {}
			for _, stack in vectors.loadouts[preset.name] do
				table.insert(loadout, ItemStack.new(Vars.content:item(stack[1]) :: any, stack[2]))
			end
			generators[preset] = preset.generator or false
			preset.generator = {
				map = {
					rules = function(_self: any): any
						return { loadout = loadout }
					end,
				},
			}
		end
	end

	for n, case in vectors.launches do
		for i = 0, planet.sectors.size - 1 do
			local sector = planet.sectors:get(i)
			sector.info = SectorInfo.new()
			sector.save = nil
		end
		for _, base in case.bases do
			local sector = planet.sectors:get(base[1])
			sector.save = {}
			sector.info.hasCore = base[2]
			sector.info.waves = base[3]
			sector.info.attack = base[4]
			sector.info.items:add(Items.copper, base[5])
			sector.info.items:add(Items.lead, base[6])
		end
		for _, asked in case.asked do
			local to = planet.sectors:get(asked[1])
			local from = if asked[2] == -1 then nil else planet.sectors:get(asked[2])
			planet.allowLaunchLoadout = asked[3]
			local found = generator:findLaunchCandidate(to, from)
			local id = if found == nil then -1 else found.id
			if id ~= asked[4] then
				table.insert(bad, `{n}: {asked[2]} to {asked[1]} ({asked[3]}) launches from {id}, Java {asked[4]}`)
			end
			if generator:allowLanding(to) ~= asked[5] then
				table.insert(bad, `{n}: landing on {asked[1]}, Java {asked[5]}`)
			end
		end
	end

	-- the content is shared: leave it as it was
	planet.allowLaunchLoadout = allowed
	for preset, was in generators do
		preset.generator = was or nil
	end
	for i = 0, planet.sectors.size - 1 do
		local sector = planet.sectors:get(i)
		sector.info = SectorInfo.new()
		sector.save = nil
	end
	assert.none(bad, "launches")
end

spec["generateTilesSector fills the tiles row by row, then generates"] = function()
	maptiles.withContent()
	local generator = bare()
	generator.baseSeed = 5
	local params = WorldParams.new()
	params.seedOffset = 3
	local sector = Planets.serpulo.sectors:get(20)
	local tiles = Tiles.new(4, 3)
	local seen = {}
	generator.genTile = function(self: any, position: any, tile: any)
		assert.equal(self.seed, 8, "the seed is set first")
		assert.equal(tile.floor, Blocks.stone, "each tile starts fresh")
		assert.equal(tile.block, Blocks.air)
		assert.equal(tile.overlay, Blocks.air)
		table.insert(seen, position:cpy())
		tile.floor = Blocks.ice
		tile.block = Blocks.iceWall
		tile.overlay = Blocks.oreLead
	end
	local ran = 0
	generator.generate_ = function(self: any)
		ran += 1
		assert.equal(self.sector, sector)
		assert.equal(self.rand:nextInt(1000), Rand.new(20 + 3 + 5):nextInt(1000), "seeded by the sector")
	end

	-- Tile's constructor reports its change to the world, which isn't ported: here it stays quiet.
	local changed = (Tile :: any).changed;
	(Tile :: any).changed = function() end
	local ok, message = pcall(function()
		generator:generateTilesSector(tiles, sector, params)
	end);
	(Tile :: any).changed = changed
	assert.truthy(ok, tostring(message))

	assert.equal(ran, 1)
	assert.equal(#seen, 12)
	for i, position in seen do
		local x, y = (i - 1) % 4, (i - 1) // 4
		assert.equal(tostring(position), tostring(sector.rect:project(Num.f32(x / 4), Num.f32(y / 3))))
		local tile = tiles:getn(x, y)
		assert.equal(tile.x, x)
		assert.equal(tile.y, y)
		assert.equal(tile:floor(), Blocks.ice)
		assert.equal(tile:block(), Blocks.iceWall)
		assert.equal(tile:overlay(), Blocks.oreLead)
	end
end

spec["a seed past an int wraps, as Java's does"] = function()
	maptiles.withContent()
	local generator = bare()
	generator.baseSeed = 2147483647
	local params = WorldParams.new()
	params.seedOffset = 1
	generator:generateTilesSector(Tiles.new(0, 0), Planets.serpulo.sectors:get(4), params)
	assert.equal(generator.seed, -2147483648)
	assert.equal(generator.rand:nextInt(100000), Rand.new(-2147483644):nextInt(100000))
end

spec["the defaults: nothing on capture, loss and save, and landing by the accelerator"] = function()
	maptiles.withContent()
	local generator = bare()
	local sector = Planets.serpulo.sectors:get(4)
	generator:generateSector(sector)
	generator:onSectorCaptured(sector)
	generator:onSectorLost(sector)
	generator:beforeSaveWrite(sector)
	generator:postGenerate(nil)
	assert.equal(generator:getSizeScl(), 3200)
	assert.equal(generator:allowAcceleratorLanding({ planet = { allowLaunchToNumbered = true } }), true)
	assert.equal(generator:allowAcceleratorLanding({ planet = { allowLaunchToNumbered = false } }), false)
	assert.equal(generator:getLockedIcon({ planet = { allowLaunchToNumbered = false } }), nil)
	local getLargeIcon, bundle = Fonts.getLargeIcon, Core.bundle
	Fonts.getLargeIcon = function(name: string): any
		return `large {name}`
	end
	Core.bundle = {
		get = function(_self: any, key: string): string
			return `<{key}>`
		end,
	}
	local text = StringBuilder.new()
	generator:getLockedText(sector, text)
	local icons = {
		generator:getLockedIcon({ planet = { allowLaunchToNumbered = true } }),
		generator:getLockedIcon({ preset = {}, planet = { allowLaunchToNumbered = false } }),
	}
	Fonts.getLargeIcon, Core.bundle = getLargeIcon, bundle
	assert.equal(icons, { "large lock", "large lock" })
	assert.equal(text:toString(), `[gray]{utf8.char(0xE88D)} <locked>`)
end

spec["BlankPlanetGenerator fills its map with nothing, then generates"] = function()
	maptiles.withContent()
	local blank = BlankPlanetGenerator.new() :: any
	blank.baseSeed = 7
	local params = WorldParams.new()
	params.seedOffset = 2
	local sector = Planets.serpulo.sectors:get(9)
	local tiles = Tiles.new(5, 4)
	local filled, ran = 0, 0
	(tiles :: any).fill = function(_self: any)
		filled += 1
	end
	blank.generate_ = function(self: any)
		ran += 1
		assert.equal(filled, 1)
		assert.equal(self.tiles, tiles)
		assert.equal(self.sector, sector)
		assert.equal(self.width, 5)
		assert.equal(self.height, 4)
		assert.equal(self.rand:nextInt(1000), Rand.new(9 + 2 + 7):nextInt(1000), "seeded by the sector")
	end
	blank:generateTilesSector(tiles, sector, params)
	assert.equal(ran, 1)

	local rules = { weather = "untouched" }
	blank:addWeather(sector, rules)
	assert.equal(rules.weather, "untouched")
end

spec["HexMesher's defaults, BlankPlanetGenerator's loadout, and Loadouts"] = function()
	maptiles.withContent()
	for _, mesher in { bare(), HexMesher :: any } do
		assert.equal(mesher:getHeight(nil), 0)
		assert.equal(mesher:isEmissive(), false)
		assert.equal(mesher:skip(nil), false)
		mesher:getColor(nil, nil)
		mesher:getEmissiveColor(nil, nil)
	end
	local blank = BlankPlanetGenerator.new() :: any
	assert.equal(getmetatable(blank), BlankPlanetGenerator)
	-- Schematics.spec holds what the loadouts are to Java.
	assert.truthy(Loadouts.basicShard ~= nil)
	assert.equal(blank.defaultLoadout, Loadouts.basicShard)
end

return keep({}, maptiles.spec(spec))
