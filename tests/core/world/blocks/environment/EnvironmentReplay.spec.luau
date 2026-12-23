--!strict
-- Rodustry: original file (GPL-3.0).
-- The environment blocks over a map, against Java: tools/extract/VectorsProduction.java's environment() makes the map and
-- writes what each block answers about each tile, what a placed, changed or picked block writes, the packed tile data,
-- and the squares the tiled floors and walls scan (data/upstream/vectors/environment.json).

local CharacterOverlay = require("../../../../../src/core/world/blocks/environment/CharacterOverlay")
local ColoredFloor = require("../../../../../src/core/world/blocks/environment/ColoredFloor")
local Core: any = require("../../../../../src/core/arc/Core")
local Floor = require("../../../../../src/core/world/blocks/environment/Floor")
local Geometry = require("../../../../../src/core/arc/math/geom/Geometry")
local Num = require("../../../../../src/core/java/Num")
local StaticWall = require("../../../../../src/core/world/blocks/environment/StaticWall")
local Team = require("../../../../../src/core/game/Team")
local TiledFloor = require("../../../../../src/core/world/blocks/environment/TiledFloor")
local Vars: any = require("../../../../../src/core/Vars")
local World = require("../../../../../src/core/core/World")
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local json = require("../../../../../tools/json")
local replay = require("../../../../productionreplay")
local fs = require("@lune/fs")

local NULL = "null"
local vectors: any = json.decode(fs.readFile("data/upstream/vectors/environment.json"), { null = NULL } :: any)

local function block(name: string): any
	local found = Vars.content:block(name)
	if found == nil or found.name ~= name then
		error(`no block {name}`, 2)
	end
	return found
end

-- The class of a block, or of one it extends.
local function isA(x: any, class: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == class then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Runs fn over the map's tiles, in Java's order, then drops the world again.
local function withMap(fn: ({ any }) -> ())
	replay.launch()
	local world: any = World.new()
	Vars.world = world
	local headless = Vars.headless
	Vars.headless = true
	local ok, err = pcall(function()
		world:resize(vectors.w, vectors.h)
		world.tiles:fill()
		local tiles = {}
		for i, cell in vectors.map do
			local tile = world.tiles:geti(i - 1)
			tile.floorField, tile.overlayField, tile.blockField = block(cell[1]), block(cell[2]), block(cell[3])
			tile.extraData, tile.overlayData = cell[4], cell[5]
			tiles[i] = tile
		end
		fn(tiles)
	end)
	Vars.world = nil
	Vars.headless = headless
	if not ok then
		error(err, 0)
	end
end

-- withMap, not headless: fn gets a function that runs what was posted to the app since its last call, and answers the
-- positions of the tiles the floor renderer was told to draw anew.
local function asClient(fn: (() -> { number }) -> ())
	local app, renderer = Core.app, Vars.renderer
	local posted: { () -> () } = {}
	local told: { number } = {}
	local ok, err = pcall(withMap, function()
		Vars.headless = false
		Core.app = {
			post = function(_: any, run: () -> ())
				table.insert(posted, run)
			end,
		} :: any
		Vars.renderer = {
			blocks = {
				floor = {
					recacheTile = function(_: any, tile: any)
						table.insert(told, tile:pos())
					end,
				},
			},
		}
		fn(function(): { number }
			assert.equal(#told, 0, "nothing is recached before the app runs what was posted")
			for _, run in posted do
				run()
			end
			table.clear(posted)
			local out = table.clone(told)
			table.clear(told)
			return out
		end)
	end)
	Core.app, Vars.renderer = app, renderer
	if not ok then
		error(err, 0)
	end
end

local function sameBits(got: number, want: number, label: string)
	assert.equal(Num.floatToRawIntBits(got) % 4294967296, want, label)
end

return keep({}, {
	["every block answers about every tile as Java's does"] = function()
		withMap(function(tiles)
			for i, tile in tiles do
				local java = vectors.answers[i]
				local at = 0
				local label = `tile {tile.x}, {tile.y} ({table.concat(vectors.map[i], " ", 1, 3)})`
				local function same(got: any, what: string)
					at += 1
					assert.equal(got, java[at], `{label}: {what}`)
				end
				for _, name in { "stone-vent", "arkyic-vent" } do
					local vent = block(name)
					same(vent:checkAdjacent(tile), `{name}.checkAdjacent`)
					same(vent:isCenterVent(tile), `{name}.isCenterVent`)
					same(vent:shouldIndex(tile), `{name}.shouldIndex`)
					same(vent:updateRender(tile), `{name}.updateRender`)
				end
				for _, name in { "remove-wall", "remove-ore", "ore-copper", "ore-wall-beryllium" } do
					same(block(name):canPlaceOn(tile, Team.sharded, 0), `{name}.canPlaceOn`)
				end
				for _, name in { "cliff", "colored-floor", "colored-wall", "stone" } do
					same(block(name):minimapColor(tile), `{name}.minimapColor`)
				end
				for _, name in { "colored-floor", "colored-wall", "character-overlay", "rune-overlay", "stone" } do
					at += 1
					local want = java[at]
					local got = block(name):getConfig(tile)
					assert.equal(got, if want == NULL then nil else tonumber(want[2]), `{label}: {name}.getConfig`)
				end
				for _, name in { "colored-wall", "stone-wall" } do
					same(block(name):isDarkened(tile), `{name}.isDarkened`)
				end
				for _, name in { "stone-wall", "test-tiled-wall" } do
					same(block(name):eq(tile.x, tile.y), `{name}.eq`)
				end
				local floor, overlay = tile:floor(), tile:overlay()
				same(floor:realBlendId(tile), "floor.realBlendId")
				same(overlay:realBlendId(tile), "overlay.realBlendId")
				local floorSame, overlaySame, wallSame, edges = 0, 0, 0, 0
				local coloredWallSame, coloredFloorSame = 0, 0
				for d = 0, 7 do
					local other = tile:nearby(Geometry.d8(d))
					local bit = 2 ^ d
					floorSame += if floor:checkAutotileSame(tile, other) then bit else 0
					overlaySame += if overlay:checkAutotileSame(tile, other) then bit else 0
					if StaticWall.instanceOf(tile:block()) then
						wallSame += if tile:block():checkAutotileSame(tile, other) then bit else 0
					end
					coloredWallSame += if block("colored-wall"):checkAutotileSame(tile, other) then bit else 0
					coloredFloorSame += if block("colored-floor"):checkAutotileSame(tile, other) then bit else 0
					if other ~= nil then
						edges += if other:floor():realBlendId(other) > floor:realBlendId(tile) then bit else 0
						assert.equal(floor:doEdge(tile, other, other:floor()), true, "headless, no floor has edges")
					end
				end
				same(floorSame, "floor.checkAutotileSame")
				same(overlaySame, "overlay.checkAutotileSame")
				same(wallSame, "block.checkAutotileSame")
				same(coloredWallSame, "colored-wall.checkAutotileSame")
				same(coloredFloorSame, "colored-floor.checkAutotileSame")
				same(edges, "the blend ids' order")
				at += 1
				local x, y = tile.x, tile.y
				sameBits(
					ColoredFloor.sample(block("colored-floor"), x, y, x - 1, y - 1, x, y - 1, x - 1, y),
					java[at],
					`{label}: sample`
				)
				assert.equal(at, #java, "every answer was asked for")
			end
		end)
	end,

	["the packed character and square data is Java's"] = function()
		for _, java in vectors.characters do
			local packed = CharacterOverlay.CharOverlayData.get(java[1], java[2])
			assert.equal(packed, java[3])
			assert.equal(CharacterOverlay.CharOverlayData.character(packed), java[4])
			assert.equal(CharacterOverlay.CharOverlayData.rotation(packed), java[5])
		end
		local TiledState = TiledFloor.TiledState
		for _, java in vectors.states do
			local hi, lo = TiledState.get(java[1], java[2], java[3], java[4])
			assert.equal(string.format("%08x%08x", hi, lo), java[5])
			assert.equal(TiledState.x(hi, lo), java[6])
			assert.equal(TiledState.y(hi, lo), java[7])
			assert.equal(TiledState.size(hi, lo), java[8])
			assert.equal(TiledState.changes(hi, lo), java[9])
		end
	end,

	["a placed, changed or picked block writes what Java's does"] = function()
		withMap(function(tiles)
			local spot = tiles[1]
			for _, java in vectors.writes do
				local name, extra, rotation, typed = java[1], java[2], java[3], java[4]
				local label = `{name} over {extra}, {if typed == NULL then "null" else `{typed[1]} {typed[2]}`}`
				local config: any = nil
				if typed ~= NULL then
					-- a Byte is no Integer: the port holds one in a table (RuneOverlay's header)
					config = if typed[1] == "Byte" then { byte = typed[2] } else typed[2]
				end
				local of = block(name)
				local before = of.lastConfig
				spot.extraData, spot.overlayData = extra, -90
				if isA(of, Floor) then
					of:floorChanged(spot)
				else
					of:blockChanged(spot)
				end
				assert.equal(spot.extraData, java[5], `{label}: changed`)
				of:placeEnded(spot, nil, rotation, config)
				assert.equal(spot.extraData, java[6], `{label}: placed`)
				assert.equal(spot.overlayData, java[7], `{label}: placed overlay`)
				of:editorPicked(spot)
				local picked = of.lastConfig
				local want = java[8]
				assert.equal(
					if type(picked) == "table" then picked.byte else picked,
					if want == NULL then nil else want[2],
					`{label}: picked`
				)
				assert.equal(type(picked) == "table", want ~= NULL and want[1] == "Byte", `{label}: a Byte`)
				spot.overlayData = 77
				of:placeEnded(spot, nil, 2, picked)
				assert.equal(spot.extraData, java[9], `{label}: placed again`)
				assert.equal(spot.overlayData, java[10], `{label}: placed again, overlay`)
				of.lastConfig = before
			end
		end)
	end,

	["the tiled floors and walls scan Java's squares, and a client draws the same tiles anew"] = function()
		asClient(function(recached)
			local world = Vars.world
			for i, java in vectors.scans do
				local changes, what = java[1], java[2]
				world.floorChanges, world.tileChanges = changes, changes
				local tile = world:tile(java[3], java[4])
				local of = if what == "floor"
					then tile:floor()
					elseif what == "overlay" then tile:overlay()
					else tile:block()
				of:scan(tile)
				local count, hash = 0, 1
				for pos = 0, vectors.w * vectors.h - 1 do
					local hi, lo
					if what == "block" then
						hi, lo = world.tiles:getTmpBlockState(pos)
					else
						hi, lo = world.tiles:getTmpFloorState(pos)
					end
					count += if hi ~= 0 or lo ~= 0 then 1 else 0
					hash = Num.int32(Num.imul(31, hash) + lo)
					hash = Num.int32(Num.imul(31, hash) + hi)
				end
				local label = `scan {i}, {what} at {java[3]}, {java[4]}`
				assert.equal(count, java[5], `{label}: tiles with a state`)
				assert.equal(hash, java[6], `{label}: the states`)
				assert.equal(table.concat(recached(), " "), table.concat(java[7], " "), `{label}: the tiles recached`)
			end
		end)
	end,

	["remove-wall and remove-ore clear what they are placed on"] = function()
		withMap(function()
			local tile = Vars.world:tile(3, 3)
			tile:setBlock(block("stone-wall"))
			tile:setOverlay(block("ore-copper"))
			block("remove-wall"):placeEnded(tile, nil, 0, nil)
			assert.equal(tile:block().name, "air")
			assert.equal(tile:overlay().name, "ore-copper")
			block("remove-ore"):placeEnded(tile, nil, 0, nil)
			assert.equal(tile:overlay().name, "air")
		end)
	end,

	["a picked letter turns the player's input as Java's does"] = function()
		withMap(function(tiles)
			local before = Vars.control
			local input = { rotation = -1 }
			Vars.control = { input = input }
			local ok, err = pcall(function()
				for _, java in vectors.rotations do
					tiles[1].overlayData = java[2]
					block(java[1]):onPicked(tiles[1])
					assert.equal(input.rotation, java[3], `{java[1]} with {java[2]}`)
				end
			end)
			Vars.control = before
			if not ok then
				error(err, 0)
			end
		end)
	end,
})
