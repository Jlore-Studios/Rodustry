--!strict
-- Rodustry: original file (GPL-3.0).
-- World (src/core/core/World.luau) against World.java: construction, the grid lookups, the coordinate
-- conversions, resizing, the darkness computation against a hand-traced gradient, getDarkness' border blend,
-- checkMapArea over stub buildings, and the raycasts. The sector, map, save and entity paths error, naming
-- their cause. Fake walls stand in for content; one group uses the real air.

local assert = require("../../assert")
local keep = require("../../keep")
local Angles = require("../../../src/core/arc/math/Angles")
local Block = require("../../../src/core/world/Block")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Intersector = require("../../../src/core/arc/math/geom/Intersector")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Noise = require("../../../src/core/arc/util/noise/Noise")
local Num = require("../../../src/core/java/Num")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/core/core/World")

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
local function fakeWall(solid: boolean): any
	withContent()
	nextName += 1
	local wall = Block.new(`test-wall-{nextName}`)
	wall.size = 1
	wall.offset = 0
	wall.solid = solid
	wall.solidifes = false
	wall.destructible = false
	wall.update = false
	wall.fillsTile = true
	return wall
end

-- Puts Vars.darkRadius at upstream's 4 for the test, then back.
local function withDarkRadius(fn: () -> ())
	local V: any = Vars
	local saved = V.darkRadius
	V.darkRadius = 4
	local ok, err = pcall(fn)
	V.darkRadius = saved
	if not ok then
		error(err, 0)
	end
end

local function darkWorld(size: number, holeX: number?, holeY: number?): any
	withContent()
	local solid, open = fakeWall(true), fakeWall(false)
	local world = World.new()
	world:resize(size, size)
	world.tiles:fill()
	for _, tile in world.tiles do
		tile.blockField = solid
		if holeX ~= nil and tile.x == holeX and tile.y == holeY then
			tile.blockField = open
		end
	end
	return world
end

return keep({}, {
	["new starts empty, with the counters Java's constructor leaves"] = function()
		withContent()
		local world = World.new()
		assert.equal(world:width(), 0)
		assert.equal(world:height(), 0)
		assert.equal(world.tileChanges, 1)
		assert.equal(world.floorChanges, 1)
		assert.equal(world:isGenerating(), false)
		assert.equal(world:isInvalidMap(), false)
	end,

	["setGenerating flips, resize swaps the grid"] = function()
		withContent()
		local world = World.new()
		world:setGenerating(true)
		assert.equal(world:isGenerating(), true)
		world:setGenerating(false)
		local tiles = world:resize(3, 4)
		assert.equal(world:width(), 3)
		assert.equal(world:height(), 4)
		assert.equal(world.tiles, tiles)
		-- Resizing only fills through loading; the grid stays empty until then.
		world.tiles:fill()
		assert.equal(world:resize(3, 4), tiles)
		assert.equal(world:packArray(2, 1), 2 + 1 * 3)
	end,

	["unit dimensions scale by the tile size"] = function()
		withContent()
		local world = World.new()
		world:resize(3, 4)
		assert.equal(world:unitWidth(), 24)
		assert.equal(world:unitHeight(), 32)
	end,

	["tile, build and their packed forms read the grid"] = function()
		local world = darkWorld(3, nil, nil)
		world.tiles:fill()
		local tile = world:tile(2, 1)
		assert.equal(tile, world:rawTile(2, 1))
		assert.equal(world:tile(Point2.pack(2, 1)), tile)
		assert.equal(world:tile(9, 9), nil)
		assert.equal(world:tile(Point2.pack(9, 9)), nil)
		-- No builds without the Building entity.
		assert.equal(world:build(2, 1), nil)
		assert.equal(world:build(Point2.pack(2, 1)), nil)
		assert.equal(world:tileBuilding(2, 1), tile)
		assert.equal(world:tileBuilding(9, 9), nil)
		assert.errors(function()
			world:rawTile(9, 9)
		end, "IllegalArgumentException")
	end,

	["solid and passable treat out-of-bounds as solid, walls as they read"] = function()
		local world = darkWorld(3, nil, nil)
		world.tiles:fill()
		for _, tile in world.tiles do
			tile.blockField = fakeWall(false)
		end
		assert.equal(world:solid(9, 9), true)
		assert.equal(world:passable(9, 9), false)
		assert.equal(world:solid(1, 1), false)
		assert.equal(world:passable(1, 1), true)
		assert.equal(world:wallSolid(9, 9), true)
		assert.equal(world:wallSolidFull(9, 9), true)
	end,

	["wallSolid and isAccessible read the solid walls"] = function()
		-- A solid ring around an open center: the center is walled in, the ring's own tiles are not.
		local world = darkWorld(3, 1, 1)
		world.tiles:fill()
		for _, tile in world.tiles do
			tile.blockField = fakeWall(not (tile.x == 1 and tile.y == 1))
		end
		assert.equal(world:wallSolid(1, 1), false)
		assert.equal(world:wallSolid(0, 1), true)
		assert.equal(world:wallSolidFull(0, 1), true)
		assert.equal(world:isAccessible(1, 1), false)
		-- An open grid reaches everywhere.
		local open = darkWorld(3, nil, nil)
		open.tiles:fill()
		for _, tile in open.tiles do
			tile.blockField = fakeWall(false)
		end
		assert.equal(open:isAccessible(1, 1), true)
		assert.equal(open:isAccessible(0, 0), true)
	end,

	["floor reads the tile, falling back to air"] = function()
		local world = darkWorld(3, nil, nil)
		world.tiles:fill()
		local air = Vars.content:block("air")
		assert.equal(world:floor(9, 9), air)
		assert.equal(world:floorWorld(9 * 8, 9 * 8), air)
		local tile = world:tile(1, 1)
		assert.equal(world:floor(1, 1), tile:floor())
	end,

	["conv, unconv and toTile convert as Java's Math.round does"] = function()
		assert.equal(World.conv(16), 2)
		assert.equal(World.unconv(2), 16)
		assert.equal(World.toTile(8), 1)
		assert.equal(World.toTile(4), 1)
		assert.equal(World.toTile(3), 0)
		assert.equal(World.toTile(12), 2)
		-- Java's Math.round(-0.5f) is 0, not -1.
		assert.equal(World.toTile(-4), 0)
		assert.equal(World.toTile(-8), -1)
	end,

	["tileWorld and buildWorld round world coordinates to tiles"] = function()
		local world = darkWorld(4, nil, nil)
		world.tiles:fill()
		assert.equal(world:tileWorld(9, 25), world:tile(1, 3))
		assert.equal(world:buildWorld(9, 25), nil)
	end,

	["addDarkness spreads from the open tiles, hand-traced"] = function()
		-- 5x5, every wall dark and solid but the center. Each of the four passes peels one ring off the hole:
		-- distance 1 ends at 0, distance 2 at 1, distance 3 at 2, and the corners at 3.
		local world = darkWorld(5, 2, 2)
		withDarkRadius(function()
			world:addDarkness(world.tiles)
		end)
		local data: { [number]: { [number]: number } } = {}
		for _, tile in world.tiles do
			data[tile.y * 5 + tile.x + 1] = tile.data
		end
		assert.equal(data[2 * 5 + 2 + 1], 0, "the hole keeps its data")
		assert.equal(data[2 * 5 + 1 + 1], 0, "distance 1 decays to 0")
		assert.equal(data[1 * 5 + 2 + 1], 0, "distance 1 decays to 0")
		assert.equal(data[2 * 5 + 0 + 1], 1, "distance 2 decays to 1")
		assert.equal(data[1 * 5 + 1 + 1], 1, "diagonal distance 2 decays to 1")
		assert.equal(data[1 * 5 + 0 + 1], 2, "distance 3 decays to 2")
		assert.equal(data[0 * 5 + 0 + 1], 3, "the corners decay to 3")
	end,

	["addDarkness marks fully surrounded walls, reading Vars.darkRadius"] = function()
		local world = darkWorld(3, nil, nil)
		world:addDarkness(world.tiles)
		for _, tile in world.tiles do
			assert.equal(tile.data, 5)
		end
	end,

	["addDarkness is what upstream's four passes give, and asks the grid for nothing"] = function()
		local rand = Rand.new(0, 7)
		for _, open in { 0.01, 0.05, 0.3, 0.9 } do
			local size = 23
			local world = darkWorld(size, nil, nil)
			local solid, free = fakeWall(true), fakeWall(false)
			local walls: { boolean } = {}
			for i, tile in world.tiles.array do
				walls[i] = rand:random(1) > open
				tile.blockField = if walls[i] then solid else free
			end
			-- World.addDarkness as Java has it, over a list of numbers.
			local dark: { number } = {}
			for i, wall in walls do
				dark[i] = if wall then 4 else 0
			end
			local function around(i: number, is: (other: number) -> boolean): boolean
				local x, y = (i - 1) % size, (i - 1) // size
				return (x + 1 < size and is(i + 1))
					or (x > 0 and is(i - 1))
					or (y + 1 < size and is(i + size))
					or (y > 0 and is(i - size))
			end
			for _ = 1, 4 do
				local before = table.clone(dark)
				for i, own in before do
					local less = around(i, function(other: number): boolean
						return before[other] < own
					end)
					dark[i] = own - if less then 1 else 0
				end
			end
			local asked = 0
			local tiles = world.tiles
			for _, name in { "inInt", "geti", "get" } do
				local method = tiles[name]
				tiles[name] = function(...: any): any
					asked += 1
					return method(...)
				end
			end
			withDarkRadius(function()
				world:addDarkness(tiles)
			end)
			assert.equal(asked, 0)
			for i, tile in tiles.array do
				local want = dark[i]
				if
					want == 4 and not around(i, function(other: number): boolean
						return dark[other] ~= 4
					end)
				then
					want = 5
				end
				assert.equal(tile.data, want, `{open}: tile {i - 1}`)
			end
		end
	end,

	["getWallDarkness counts to the nearest open tile"] = function()
		local world = darkWorld(3, nil, nil)
		withDarkRadius(function()
			assert.equal(world:getWallDarkness(world:tile(1, 1)), 4)
		end)
		local holed = darkWorld(3, 1, 1)
		withDarkRadius(function()
			-- The corner's nearest open tile is the hole, two steps away.
			assert.equal(holed:getWallDarkness(holed:tile(0, 0)), 1)
			-- The hole itself is not darkened.
			assert.equal(holed:getWallDarkness(holed:tile(1, 1)), 0)
		end)
	end,

	["the context reads the grid, and sectors ride along"] = function()
		local world = darkWorld(3, nil, nil)
		world.tiles:fill()
		assert.equal(world.context.tile(4), world.tiles:geti(4))
		assert.equal(world.context.isGenerating(), false)
		assert.equal(world.context.getSector(), nil)
		assert.equal(world.context.isMap(), false)
		world.context.resize(2, 2)
		assert.equal(world:width(), 2)
		local sector = { id = 7 }
		local ctx = world:makeSectorContext(sector)
		assert.equal(ctx.getSector(), sector)
		Vars.headless = true
		world.context.resize(2, 2)
		world.tiles:fill()
		world.context.begin()
		assert.equal(world:isGenerating(), true, "begin is beginMapLoad")
		Vars.world = world
		world.context.finish()
		Vars.world = nil :: any
		Vars.headless = false
		assert.equal(world:isGenerating(), false, "end is endMapLoad")
	end,

	["clearBuildings removes every building"] = function()
		local world = darkWorld(3, nil, nil)
		world.tiles:fill()
		local removed = 0
		for i = 0, 1 do
			world:tile(1, i).build = {
				remove = function()
					removed += 1
				end,
			}
		end
		world:clearBuildings()
		assert.equal(removed, 2)
	end,

	["loadGenerator loads a map between its events"] = function()
		withContent()
		Vars.headless = true
		local world = World.new()
		Vars.world = world
		local seen: { string } = {}
		for _, name in { "WorldLoadBeginEvent", "WorldLoadEndEvent", "WorldLoadEvent", "TileChangeEvent" } do
			Events.on((EventType :: any)[name], function()
				if Vars.world == world then
					table.insert(seen, `{name} {world:isGenerating()}`)
				end
			end)
		end
		world:loadGenerator(4, 3, function(tiles: any)
			tiles:fill()
			tiles:get(1, 1):setBlock(Vars.content:block("stone-wall"))
		end)
		assert.equal(world:width(), 4)
		assert.equal(world:height(), 3)
		-- No tile event while it generates; WorldLoadEvent once it is done.
		assert.equal(seen, { "WorldLoadBeginEvent true", "WorldLoadEndEvent true", "WorldLoadEvent false" })
		assert.equal(world.tileChanges, -1)
		assert.equal(world.floorChanges, -1)
		world:tile(2, 2):setFloor(Vars.content:block("stone"))
		assert.equal(world.floorChanges, 0, "a floor change counts")
		world:tile(2, 2):setBlock(Vars.content:block("stone-wall"))
		assert.equal(world.tileChanges, 0, "a block change counts")
		Vars.headless = false
		Vars.world = nil :: any
	end,

	["addMapLoader stores the loader"] = function()
		withContent()
		local world = World.new()
		local ran = 0
		world:addMapLoader("custom", function()
			ran += 1
		end)
		assert.equal(world.customMapLoaders:get("custom") ~= nil, true)
		world.customMapLoaders:get("custom")()
		assert.equal(ran, 1)
	end,

	["raycastEach walks the Bresenham line, stopping where told"] = function()
		local seen = {}
		World.raycastEach(0, 0, 3, 0, function(x: number, y: number): boolean
			table.insert(seen, { x, y })
			return false
		end)
		assert.equal(seen, { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 0 } })
		seen = {}
		World.raycastEach(0, 0, 3, 0, function(x: number, y: number): boolean
			table.insert(seen, { x, y })
			return x == 1
		end)
		assert.equal(seen, { { 0, 0 }, { 1, 0 } })
		assert.equal(
			World.raycast(0, 0, 3, 0, function()
				return false
			end),
			false
		)
		assert.equal(
			World.raycast(0, 0, 3, 0, function(x: number)
				return x == 2
			end),
			true
		)
	end,

	["raycastEachNoDiagonal never steps diagonally"] = function()
		local seen = {}
		World.raycastEachNoDiagonal(0, 0, 2, 1, function(x: number, y: number): boolean
			table.insert(seen, { x, y })
			return false
		end)
		assert.equal(seen, { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 2, 1 } })
	end,

	["the world-coordinate raycasts convert to tiles"] = function()
		local seen = {}
		World.raycastEachWorld(0, 0, 24, 0, function(x: number, y: number): boolean
			table.insert(seen, { x, y })
			return false
		end)
		assert.equal(seen, { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 0 } })
		seen = {}
		World.raycastEachNoDiagonalWorld(0, 0, 16, 8, function(x: number, y: number): boolean
			table.insert(seen, { x, y })
			return false
		end)
		assert.equal(seen, { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 2, 1 } })
	end,

	["getDarkness blends the border in and takes a darkened tile's data"] = function()
		local world = darkWorld(9, nil, nil)
		-- The border blend runs over 2 tiles at (2 - edgeDst) * 2.
		assert.equal(world:getDarkness(0, 4), 4, "on the edge")
		assert.equal(world:getDarkness(1, 4), 2, "one in")
		assert.equal(world:getDarkness(2, 4), 0, "two in: no blend left")
		assert.equal(world:getDarkness(8, 8), 4, "the far corner")
		assert.equal(world:getDarkness(-1, 4), 6, "off the map keeps rising")
		-- A darkened tile's saved darkness wins over the border's.
		world:tile(4, 4).data = 3
		assert.equal(world:getDarkness(4, 4), 3, "the tile's own darkness")
		-- With a limited map area, the rect's edges blend instead of the grid's.
		local rules = Vars.state.rules
		rules.limitMapArea = true
		rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 2, 2, 5, 5
		assert.equal(world:getDarkness(2, 4), 4, "on the rect's edge")
		assert.equal(world:getDarkness(4, 4), 3, "inside, the tile's darkness again")
		rules.limitMapArea = false
		rules.borderDarkness = false
		assert.equal(world:getDarkness(0, 4), 0, "no border darkness, no blend")
		rules.borderDarkness = true
	end,

	["a sector's polygon is upstream's to the tile, where it makes one dark"] = function()
		local f32 = Num.f32
		-- World.getDarkness as it is in World.java.
		local function upstreams(sector: any, width: number, height: number, x: number, y: number): number
			local circleBlend = 5
			local offset = f32(sector.rect.rotation + 90)
			local angle = f32(Angles.angle(x, y, Num.idiv(width, 2), Num.idiv(height, 2)) + offset)
			local step = f32(360 / #sector.tile.corners)
			local prev = Mathf.round(angle, step)
			local next = f32(prev + step)
			local length = f32(sector:getSize() / 2)
			local rawDst = f32(
				f32(
					Intersector.distanceLinePoint(
						Vec2.new():trns(prev, length),
						Vec2.new():trns(next, length),
						Vec2.new(x - Num.idiv(width, 2), y - Num.idiv(height, 2)):rotate(offset)
					) / Mathf.sqrt3
				) - 1
			)
			rawDst = f32(rawDst + f32(Noise.noise(x, y, 11, 7) + Noise.noise(x, y, 22, 15)))
			return Num.toInt(f32(rawDst - f32(length - circleBlend)))
		end
		for _, case in { { 5, 120, 13.7 }, { 6, 150, 0 }, { 6, 96, 71.3 }, { 6, 151, -44.25 } } do
			local corners, size, rotation = case[1], case[2], f32(case[3])
			local sector = {
				rect = { rotation = rotation },
				tile = { corners = table.create(corners, 0) },
				getSize = function(): number
					return size
				end,
			}
			local edge, dark, light = World.sectorEdge(sector, size, size), 0, 0
			for y = -3, size + 2 do
				for x = -3, size + 2 do
					local want = math.max(upstreams(sector, size, size, x, y), 0)
					if want > 0 then
						dark += 1
					else
						light += 1
					end
					if math.max(edge(x, y), 0) ~= want then
						assert.equal(math.max(edge(x, y), 0), want, `{corners} corners, {size} wide: {x}, {y}`)
					end
				end
			end
			assert.equal(dark > 500 and light > 500, true, "both kinds of tile are in the test")
		end
	end,

	["what gives one sector's darkness goes on giving it when another's is asked for"] = function()
		local world = darkWorld(60, nil, nil)
		local state = Vars.state
		local function sector(rotation: number): any
			return {
				rect = { rotation = rotation },
				tile = { corners = table.create(6, 0) },
				getSize = function(): number
					return 60
				end,
			}
		end
		local now, hasSector, getSector = sector(0), state.hasSector, state.getSector
		state.hasSector = function(): boolean
			return true
		end
		state.getSector = function(): any
			return now
		end
		local ok, message = pcall(function()
			local function all(edge: any): string
				local out = {}
				for y = 0, 59 do
					for x = 0, 59 do
						table.insert(out, edge(x, y))
					end
				end
				return table.concat(out, " ")
			end
			local one = all(world:edgeDarkness())
			now = sector(25)
			local other = all(world:edgeDarkness())
			assert.equal(one == other, false, "the sectors differ")
			now = sector(0)
			local kept = world:edgeDarkness()
			now = sector(25)
			assert.equal(all(world:edgeDarkness()) == other, true)
			assert.equal(all(kept) == one, true)
		end)
		state.hasSector, state.getSector = hasSector, getSector
		if not ok then
			error(message, 0)
		end
	end,

	["edgeDarkness is getDarkness but for the tile's own"] = function()
		local world = darkWorld(9, nil, nil)
		local rules = Vars.state.rules
		local function compare(what: string)
			local edge = world:edgeDarkness()
			for x = -2, 10 do
				for y = -2, 10 do
					local tile = world:tile(x, y)
					local own = if tile ~= nil and tile:isDarkened() then tile.data else 0
					assert.equal(math.max(edge(x, y), own), world:getDarkness(x, y), `{what}: {x}, {y}`)
				end
			end
			return edge
		end
		world:tile(4, 4).data = 3
		local edge = compare("the map's edges")
		assert.equal(edge(0, 4), 4, "on the edge")
		assert.equal(edge(4, 4), 0, "the tile's own darkness isn't in it")
		rules.limitMapArea = true
		rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 2, 2, 5, 5
		assert.equal(compare("a limited area")(2, 4), 4, "on the rect's edge")
		rules.limitMapArea = false
		rules.borderDarkness = false
		assert.equal(compare("no border")(0, 4), 0)
		rules.borderDarkness = true
	end,

	["checkMapArea re-enables what fell outside and rechecks every building"] = function()
		withContent()
		local world = World.new()
		local calls = 0
		local function build(x: number, enabled: boolean, autoReset: boolean): any
			return {
				enabled = enabled,
				block = { autoResetEnabled = autoReset },
				tile = { x = x, y = x },
				checkAllowUpdate = function(_self: any)
					calls += 1
				end,
			}
		end
		local outside, inside, manual = build(9, false, true), build(1, false, true), build(9, false, false)
		local data = Vars.state.teams:get((require :: any)("../../../src/core/game/Team").sharded)
		data.buildings:add(outside)
		data.buildings:add(inside)
		data.buildings:add(manual)
		Vars.state.teams.present:add(data)
		world:checkMapArea(0, 0, 3, 3)
		assert.equal(outside.enabled, true, "outside the new area: reset")
		assert.equal(inside.enabled, false, "inside: left disabled")
		assert.equal(manual.enabled, false, "no auto-reset: left disabled")
		assert.equal(calls, 3, "every building rechecked")
		Vars.state.teams.present:clear()
		data.buildings:clear()
	end,

	-- World.loadSector is held to Java's in Sectors.spec.luau and SectorMaps.spec.luau.
	["without a limit the map area is the whole map"] = function()
		local world = darkWorld(3, nil, nil)
		assert.equal(world:isInMapArea(1, 1), true, "no limit rect means the whole map")
		local bounds = world:getQuadBounds(Rect.new())
		local width, height = world:width() * 8 + 500, world:height() * 8 + 500
		assert.equal({ bounds.x, bounds.y, bounds.width, bounds.height }, { -250, -250, width, height })
	end,
})
