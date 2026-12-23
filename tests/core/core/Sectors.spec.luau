--!strict
-- Rodustry: original file (GPL-3.0).
-- World.loadSector (src/core/core) on sectors the planets' generators make, against Java's (tests/sectorcases.luau).

local Blocks = require("../../../src/core/content/Blocks")
local Core = require("../../../src/core/arc/Core")
local JsonIO = require("../../../src/core/io/JsonIO")
local Planets = require("../../../src/core/content/Planets") :: any
local Rand = require("../../../src/core/arc/math/Rand")
local SectorInfo = require("../../../src/core/game/SectorInfo")
local SerpuloPlanetGenerator = require("../../../src/core/maps/planet/SerpuloPlanetGenerator") :: any
local Settings = require("../../../src/core/arc/Settings")
local Tile = require("../../../src/core/world/Tile")
local Vars = require("../../../src/core/Vars") :: any
local WorldParams = require("../../../src/core/world/WorldParams")
local assert = require("../../assert")
local savefiles = require("../../savefiles")
local sectorcases = require("../../sectorcases")

local tests = sectorcases.tests(false)

-- As VectorsWorldMaps.resources lays them.
local FLOORS = { "sand-floor", "darksand", "deep-water", "tar", "molten-slag", "pooled-cryofluid" }
local OVERLAYS = { "ore-copper", "ore-lead", "ore-titanium", "ore-scrap", "ore-wall-beryllium", "ore-wall-thorium" }

tests["a sector's resources are what can be dug in it, by type and id, as Java's"] = function()
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	local planet = Planets.serpulo
	local sector = planet.sectors:get(3)
	local generator, info = planet.generator, sector.info
	local params = WorldParams.new()
	local ok, message = pcall(function()
		for seed, want in sectorcases.vectors.resources do
			local r = Rand.new(seed)
			planet.generator = SerpuloPlanetGenerator.new()
			planet.generator.getSectorSize = function(): number
				return 30
			end
			planet.generator.postGenerate = function() end
			planet.generator.generateTilesSector = function(_: any, tiles: any)
				for y = 0, 29 do
					for x = 0, 29 do
						tiles:set(x, y, Tile.new(x, y, Blocks.stone, Blocks.air, Blocks.air))
					end
				end
				Vars.state.rules.waves = r:randomInt(1) == 1
				if r:randomInt(1) == 1 then
					local rules = Vars.state.rules
					rules.limitMapArea, rules.limitX, rules.limitY = true, 20, 20
					rules.limitWidth, rules.limitHeight = 6, 6
				end
				for i = 0, 11 do
					local mode = r:randomInt(5)
					if mode == 0 then
						continue
					end
					local tile =
						tiles:getn(3 + i * 2, if mode == 3 then 0 elseif mode == 4 then r:randomInt(1, 9) else 10)
					if i < 6 then
						tile:setFloor(Vars.content:block(FLOORS[i + 1]):asFloor())
					else
						tile:setOverlay(Vars.content:block(OVERLAYS[i - 5]))
					end
					if mode == 2 then
						tile:setBlock(Blocks.stoneWall)
					elseif mode == 5 then
						tile:setBlock(Blocks.boulder)
					end
				end
			end
			sector.info = SectorInfo.new()
			sector.info.waves = false
			params.saveInfo = seed % 2 == 1
			Vars.logic:reset()
			Vars.world:loadSector(sector, params)
			local found = {}
			for _, content in sector.info.resources do
				table.insert(found, content.name)
			end
			assert.equal(
				{ found, Vars.state.rules.limitMapArea, sector.info.spawnPosition, sector.info.waves } :: { any },
				want,
				`sector {seed}`
			)
		end
	end)
	planet.generator, sector.info = generator, info
	if not ok then
		error(message, 0)
	end
end

tests["a sector whose planet has no generator can't be loaded, as Java's can't"] = function()
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	local sector = Planets.serpulo.sectors:get(3)
	local generator = Planets.serpulo.generator
	Planets.serpulo.generator = nil
	local ok = pcall(Vars.world.loadSector, Vars.world, sector)
	Planets.serpulo.generator = generator
	assert.equal(ok, false)
end

return savefiles.inGame(tests)
