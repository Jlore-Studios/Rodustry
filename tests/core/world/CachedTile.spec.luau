--!strict
-- Rodustry: original file (GPL-3.0).
-- CachedTile (src/core/world/CachedTile.luau), TileGen, WorldParams and WorldContext's defaults:
-- the cached tile's silent preChanged and its module-wiring changeBuild over fake buildings, the
-- generator tile's stone-under-air default and reset, the load parameters' defaults, and the four
-- default context answers. What Java shows for these classes is their constructors and these
-- methods alone; the base content gives the real air, stone and module classes behind them.

local assert = require("../../assert")
local Block = require("../../../src/core/world/Block")
local Blocks = require("../../../src/core/content/Blocks")
local CachedTile = require("../../../src/core/world/CachedTile")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local LiquidModule = require("../../../src/core/world/modules/LiquidModule")
local PowerModule = require("../../../src/core/world/modules/PowerModule")
local Tile = require("../../../src/core/world/Tile")
local TileGen = require("../../../src/core/world/TileGen")
local Vars = require("../../../src/core/Vars")
local WorldContext = require("../../../src/core/world/WorldContext")
local WorldParams = require("../../../src/core/world/WorldParams")

local built: any = nil
local function withContent()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		built = Vars.content
	else
		Vars.content = built
	end
end

local nextName = 0
local function fakeBlock(fields: { [string]: any }): any
	withContent()
	nextName += 1
	local block = Block.new(`cachedspec-{nextName}`)
	for key, value in fields do
		(block :: any)[key] = value
	end
	return block
end

return {
	["a cached tile is a Tile at the origin, all air, and preChanged says nothing"] = function()
		withContent()
		local tile = CachedTile.new()
		assert.truthy(rawequal(getmetatable(getmetatable(tile)), Tile), "a Tile subclass")
		assert.equal(tile.x, 0)
		assert.equal(tile.y, 0)
		assert.truthy(rawequal(tile:block(), Blocks.air), "its wall is air")
		assert.truthy(rawequal(tile:floor(), Blocks.air), "its floor is air")
		assert.truthy(rawequal(tile:overlay(), Blocks.air), "its overlay is air")
		-- Tile's own preChanged reads the world, and errors with none; the override just returns. Another spec in this
		-- process may have left a world.
		local world = Vars.world
		Vars.world = nil
		local ok, err = pcall(function()
			tile:preChanged()
			assert.errors(function()
				Tile.new(1, 1):preChanged()
			end, "not yet ported (Vars.world)", "the base tile still walks the world there")
		end)
		Vars.world = world
		if not ok then
			error(err, 0)
		end
	end,

	["changeBuild keeps the provided building with the modules its block uses, unbuilt otherwise"] = function()
		local full = fakeBlock({ hasItems = true, hasLiquids = true, hasPower = true, update = true })
		local tile = CachedTile.new()
		tile.blockField = full
		local made: any = {}
		tile:changeBuild(nil, function(): any
			return made
		end, 0)
		assert.truthy(rawequal(tile.build, made), "the provided entity, kept")
		assert.truthy(rawequal(made.tile, tile))
		assert.truthy(rawequal(made.block, full))
		assert.truthy(rawequal(getmetatable(made.items), ItemModule))
		assert.truthy(rawequal(getmetatable(made.liquids), LiquidModule))
		assert.truthy(rawequal(getmetatable(made.power), PowerModule))

		-- Only the modules the block's flags name.
		local dry = fakeBlock({ hasItems = true, update = true })
		local tile2 = CachedTile.new()
		tile2.blockField = dry
		local made2: any = {}
		tile2:changeBuild(nil, function(): any
			return made2
		end, 0)
		assert.truthy(rawequal(getmetatable(made2.items), ItemModule))
		assert.equal(made2.liquids, nil)
		assert.equal(made2.power, nil)

		-- No building to have: the provider never runs, and a kept building is dropped.
		local bare = fakeBlock({ destructible = false, update = false })
		local tile3 = CachedTile.new()
		tile3.blockField = bare
		tile3.build = made
		tile3:changeBuild(nil, function(): any
			error("must not be called")
		end, 0)
		assert.equal(tile3.build, nil)
	end,

	["TileGen starts and resets to stone under air"] = function()
		withContent()
		local gen = TileGen.new()
		assert.truthy(rawequal(gen.floor, Blocks.stone))
		assert.truthy(rawequal(gen.block, Blocks.air))
		assert.truthy(rawequal(gen.overlay, Blocks.air))
		gen.floor = gen.block
		gen.overlay = gen.floor
		gen:reset()
		assert.truthy(rawequal(gen.floor, Blocks.stone), "reset puts the stone back")
		assert.truthy(rawequal(gen.overlay, Blocks.air))
	end,

	["WorldParams saves sector info and overrides nothing until told"] = function()
		local params = WorldParams.new()
		assert.equal(params.seedOffset, 0)
		assert.equal(params.saveInfo, true)
		assert.equal(params.corePositionOverride, 0)
	end,

	["WorldContext's defaults: no sector, not a map, and the read hooks do nothing"] = function()
		local context: any = {}
		context.onReadBuilding = WorldContext.onReadBuilding
		context.onReadTileData = WorldContext.onReadTileData
		context.getSector = WorldContext.getSector
		context.isMap = WorldContext.isMap
		context:onReadBuilding()
		context:onReadTileData()
		assert.equal(context:getSector(), nil)
		assert.equal(context:isMap(), false)
	end,
}
