--!strict
-- Rodustry: original file (GPL-3.0).
-- What the environment draws, against Java: every floor, overlay, wall and prop of the game over small maps, what the
-- vents of a map make, plans with a config, and the icons floors show, by environmentdraws.json
-- (tools/extract/VectorsView.java's environmentDraws). Its environmentBlocks are made here too, for what no block of the
-- game uses: tiling and packed floors and walls, smooth colors, and a bush that spreads.
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local BuildPlan = require("../../../../../src/core/entities/units/BuildPlan")
local CacheLayer = require("../../../../../src/core/graphics/CacheLayer")
local ColoredFloor = require("../../../../../src/core/world/blocks/environment/ColoredFloor")
local Core = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../../drawn")
local Floor = require("../../../../../src/core/world/blocks/environment/Floor")
local Groups = require("../../../../../src/core/gen/Groups")
local json = require("../../../../../tools/json")
local Num = require("../../../../../src/core/java/Num")
local SeaBush = require("../../../../../src/core/world/blocks/environment/SeaBush")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Sprites = require("../../../../../src/view/Sprites")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local Tile = require("../../../../../src/core/world/Tile")
local TiledFloor = require("../../../../../src/core/world/blocks/environment/TiledFloor")
local TiledWall = require("../../../../../src/core/world/blocks/environment/TiledWall")
local Tiles = require("../../../../../src/core/world/Tiles")
local Time = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")
local World = require("../../../../../src/core/core/World")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/environmentdraws.json"))

local function region(name: string, size: number)
	Core.atlas:addRegion(name, Texture.new(name, size, size), 0, 0, size, size)
end

local function environmentBlocks()
	region("vectors-tiling-tile1", 128)
	region("vectors-tiling-tile2", 128)
	region("vectors-tiling-edge", 96)
	for _, name in { "vectors-tiled", "vectors-tiledwall" } do
		region(name .. "1", 32)
		region(name .. "2", 32)
		region(name .. "-2", 64)
		region(name .. "-3-0", 96)
		region(name .. "-3-1", 96)
	end
	region("vectors-tiledwall", 32)
	for i = 0, 46 do
		region("vectors-smooth-" .. i, 32)
	end
	region("vectors-smooth", 32)
	region("vectors-bush", 48)
	region("vectors-bush-bot", 40)
	region("vectors-bush-center", 32)
	local tiling = Floor.new("vectors-tiling")
	tiling.tilingVariants = 2
	local tiled = TiledFloor.new("vectors-tiled", 2, 3)
	local smooth = ColoredFloor.new("vectors-smooth")
	smooth.autotile = true
	local wall = TiledWall.new("vectors-tiledwall", 2, 3)
	local bush = SeaBush.new("vectors-bush")
	bush.lobesMin = 3
	bush.lobesMax = 9
	bush.spread = 25
	Vars.headless = false
	for _, block in { tiling, tiled, smooth, wall, bush } do
		block:init()
		block:load()
	end
	Vars.headless = true
end

-- Runs body with the content, the sprites, a world and the environment's blocks loaded.
local function withEnvironment(body: (any) -> ())
	local world, headless, time, delta, globalTime = Vars.world, Vars.headless, Time.time, Time.delta, Time.globalTime
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	local list = drawn.setupRenderer()
	local ok, why = pcall(function()
		Core.atlas = Sprites.atlas()
		Vars.headless = true
		Time.globalTime = 37.5
		Vars.world = World.new()
		Vars.world.generating = true
		local names = { ["colored-floor"] = true, ["colored-wall"] = true, ["character-overlay"] = true }
		names["rune-overlay"], names["remove-ore"], names["remove-wall"] = true, true, true
		for _, map in vectors.maps do
			for _, name in map.names do
				names[name] = if string.sub(name, 1, 8) == "vectors-" then nil else true
			end
		end
		for _, block in Vars.content:blocks() do
			if names[block.name] then
				block:loadIcon()
				block:load()
			end
		end
		for _, liquid in Vars.content:liquids() do
			liquid:loadIcon()
		end
		environmentBlocks()
		body(list)
	end)
	Vars.world, Vars.headless = world, headless
	Time.time, Time.delta, Time.globalTime = time, delta, globalTime
	Draw.reset()
	Draw.z(0)
	drawn.teardownRenderer()
	Groups.clear()
	if not ok then
		error(why, 0)
	end
end

local function report(failures: { string }, count: number)
	assert.equal(
		#failures,
		0,
		`{#failures} of {count} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 40))}`
	)
end

return keep({}, {
	["the environment draws over a map what Java's does, and its vents steam as Java's do"] = function()
		withEnvironment(function(list)
			local failures, count, vents = {}, 0, 0
			for number, map in vectors.maps do
				local blocks: { any } = {}
				for i, name in map.names do
					blocks[i] = Vars.content:block(name)
				end
				local size = math.sqrt(#map.tiles)
				Vars.world.tiles = Tiles.new(size, size)
				for i, cell in map.tiles do
					local x, y = Num.idiv(i - 1, size), Num.imod(i - 1, size)
					local tile: any = Tile.new(x, y, blocks[cell[1] + 1], blocks[cell[2] + 1], blocks[cell[3] + 1])
					tile.data, tile.overlayData, tile.extraData = cell[4], cell[5], cell[6]
					Vars.world.tiles:set(x, y, tile)
				end
				Vars.world.floorChanges, Vars.world.tileChanges = number, number
				Time.time, Time.delta = f32(map.time), f32(map.delta)
				Draw.reset()
				for i, want in map.drawn do
					local tile = Vars.world.tiles:get(Num.idiv(i - 1, size), Num.imod(i - 1, size))
					local where = `map {number}, tile {tile.x} {tile.y}`
					Draw.z(30)
					local function draws(what: string, wanted: { any }, body: () -> ())
						list:begin()
						body()
						list:finish()
						local why = drawn.difference(list, wanted)
						count += 1
						if why ~= nil then
							table.insert(failures, `{where}, {what}: {why}`)
						end
					end
					draws(tile:floor().name .. " under " .. tile:overlay().name, want[2], function()
						tile:floor():drawBase(tile)
					end)
					draws(tile:block().name, want[3], function()
						tile:block():drawBase(tile)
					end)
					draws(`{tile:floor().name} at the edge of layer {want[1]}`, want[4], function()
						tile:floor():drawNonLayer(tile, CacheLayer.all[want[1] + 1])
					end)
				end
				local at = 0
				for i, tile in Vars.world.tiles do
					local index = tile.x * size + tile.y
					local floor = tile:floor()
					local vent: any
					for _, entry in map.vents do
						vent = if entry.tile == index then entry else vent
					end
					assert.equal(floor:updateRender(tile), vent ~= nil, `map {number}, tile {i}: updateRender`)
					if vent == nil then
						continue
					end
					at += 1
					vents += 1
					Groups.clear()
					Vars.headless = false
					local state = Floor.UpdateRenderState.new(tile, floor)
					for _ = 1, 40 do
						floor:renderUpdate(state)
					end
					Vars.headless = true
					assert.near(state.data, vent.data, 1e-4, `map {number}, tile {i}: the vent's data`)
					local made = 0
					for _, s: any in Groups.effect :: any do
						made += 1
						local want = vent.made[made]
						assert.equal(s.effect.id, want[1])
						assert.near(s.x, want[2], 1e-3)
						assert.near(s.y, want[3], 1e-3)
						assert.equal(Num.floatToRawIntBits(s.color:toFloatBits()) % 4294967296, want[5])
					end
					assert.equal(made, #vent.made, `map {number}, tile {i}: the effects of a vent`)
				end
				assert.equal(at, #map.vents)
			end
			report(failures, count)
			assert.equal(vents > 5, true, "the maps have vents")
		end)
	end,

	["a plan with a config draws as Java's does"] = function()
		withEnvironment(function(list)
			local failures = {}
			for i, entry in vectors.plans do
				local block = Vars.content:block(entry.name)
				local x, y, rotation, scale = table.unpack(entry.plan, 1, 4)
				local plan = BuildPlan.new(x, y, rotation, block, entry.plan[5])
				plan.animScale = f32(scale)
				list:begin()
				Draw.z(30)
				block:drawPlan(plan, Seq.new(), true)
				block:drawPlan(plan, Seq.new(), false, 0.5)
				Draw.reset()
				list:finish()
				local why = drawn.difference(list, entry.drawn)
				if why ~= nil then
					table.insert(failures, `{i} {entry.name}: {why}`)
				end
			end
			report(failures, #vectors.plans)
		end)
	end,

	["a floor shows its liquid's icon, and air a clear region"] = function()
		withEnvironment(function()
			local count = 0
			for name, want in vectors.icons do
				local block = Vars.content:block(name)
				local icon =
					block:getDisplayIcon(Tile.new(0, 0, block, Vars.content:block("air"), Vars.content:block("air")))
				assert.equal(if icon == nil then nil else icon.name, want, name)
				count += 1
			end
			assert.equal(count > 50, true, "the floors")
			assert.equal(drawn.regionNames(Vars.content:block("air"):getVariantRegions()), vectors.air)
		end)
	end,
})
