--!strict
-- Rodustry: original file (GPL-3.0).
-- Tile (src/core/world/Tile.luau) against Tile.java: the constructors, the pure position and predicate queries,
-- the packed tile data, and the error paths through the world, the Building entity and net. Fake floors and walls
-- stand in for content where the query only reads their fields; one group uses the real air, stone and copper-wall.

local assert = require("../../assert")
local keep = require("../../keep")
local Block = require("../../../src/core/world/Block")
local Floor = require("../../../src/core/world/blocks/environment/Floor")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Tile = require("../../../src/core/world/Tile")
local Vars = require("../../../src/core/Vars")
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

local function hermetic()
	-- Tile.new reads Blocks.air, so even the fake-block tests build the loader once; withContent keeps it fresh.
	withContent()
end

local nextName = 0
local function fakeFloor(fields: { [string]: any }?): any
	hermetic()
	nextName += 1
	local floor = Floor.new(`test-floor-{nextName}`)
	floor.solid = false
	floor.itemDrop = nil
	floor.liquidDrop = nil
	floor.saveData = false
	if fields ~= nil then
		for key, value in fields do
			(floor :: any)[key] = value
		end
	end
	return floor
end

local function fakeWall(fields: { [string]: any }?): any
	hermetic()
	nextName += 1
	local wall = Block.new(`test-wall-{nextName}`)
	wall.size = 1
	wall.offset = 0
	wall.solid = false
	wall.solidifes = false
	wall.destructible = false
	wall.update = false
	wall.breakable = false
	wall.fillsTile = true
	wall.itemDrop = nil
	wall.saveData = false
	if fields ~= nil then
		for key, value in fields do
			(wall :: any)[key] = value
		end
	end
	return wall
end

local function tileWith(floor: any, overlay: any, wall: any, x: number?, y: number?): any
	hermetic()
	local tile = Tile.new(x or 3, y or 4)
	tile.floorField = floor
	tile.overlayField = overlay
	tile.blockField = wall
	return tile
end

return keep({ Vars }, {
	["new keeps its coordinates as shorts and defaults to air"] = function()
		withContent()
		local tile = Tile.new(300, -5)
		assert.equal({ tile.x, tile.y }, { 300, -5 })
		assert.equal(tile.blockField, Vars.content:block("air"))
		assert.equal(tile.floorField, Vars.content:block("air"))
		assert.equal(tile.overlayField, Vars.content:block("air"))
		assert.equal(tile.data, 0)
		assert.equal(tile.floorData, 0)
		assert.equal(tile.overlayData, 0)
		assert.equal(tile.extraData, 0)
		assert.equal(tile.build, nil)
		assert.equal(tile.changing, false)
	end,

	["new without content errors, naming content"] = function()
		local Blocks = require("../../../src/core/content/Blocks")
		local saved = Blocks.air
		Blocks.air = nil
		Vars.init()
		local ok, err = pcall(Tile.new, 1, 2)
		Blocks.air = saved
		assert.truthy(not ok, "expected an error")
		assert.errors(function()
			error(err, 0)
		end, "Tile: not yet ported (content)")
	end,

	["pos packs x and y"] = function()
		withContent()
		local tile = Tile.new(3, 4)
		assert.equal(tile:pos(), Point2.pack(3, 4))
		local negative = Tile.new(-1, -2)
		-- Java's pack keeps each coordinate a short: the unsigned read-back is 65535 and 65534.
		assert.equal(negative:pos(), Point2.pack(-1, -2))
		assert.equal(Point2.x(negative:pos()), -1)
		assert.equal(Point2.y(negative:pos()), -2)
	end,

	["relativeTo finds the four neighbors"] = function()
		withContent()
		local tile = Tile.new(5, 5)
		-- 0 is +x, 1 is +y, 2 is -x, 3 is -y, from the tile to the query.
		assert.equal(tile:relativeTo(5, 4), 3)
		assert.equal(tile:relativeTo(5, 6), 1)
		assert.equal(tile:relativeTo(4, 5), 2)
		assert.equal(tile:relativeTo(6, 5), 0)
		assert.equal(tile:relativeTo(5, 5), -1)
		assert.equal(tile:relativeTo(7, 5), -1)
		local other = Tile.new(5, 4)
		assert.equal(tile:relativeTo(other), 3)
		assert.equal(Tile.relativeToInt(5, 5, 4, 5), 2)
		assert.equal(Tile.relativeToInt(0, 0, 0, 0), -1)
	end,

	["the float relativeTo picks the dominant axis"] = function()
		assert.equal(Tile.relativeTo(5, 5, 3, 5), 2)
		assert.equal(Tile.relativeTo(5, 5, 7, 5), 0)
		assert.equal(Tile.relativeTo(5, 5, 5, 3), 3)
		assert.equal(Tile.relativeTo(5, 5, 5, 7), 1)
		assert.equal(Tile.relativeTo(5, 5, 5.5, 5), -1)
	end,

	["absoluteRelativeTo works for odd sizes and offsets even ones"] = function()
		local wall = fakeWall()
		local tile = tileWith(fakeFloor(), fakeFloor(), wall)
		assert.equal(tile:absoluteRelativeTo(3, 3), 3)
		assert.equal(tile:absoluteRelativeTo(3, 5), 1)
		assert.equal(tile:absoluteRelativeTo(2, 4), 2)
		assert.equal(tile:absoluteRelativeTo(4, 4), 0)
		assert.equal(tile:absoluteRelativeTo(3, 4), -1)
		wall.size = 2
		-- The 2x2 block at (3, 4) covers (2..3, 3..4); its neighbors shift half a tile out.
		assert.equal(tile:absoluteRelativeTo(1, 4), 2)
		assert.equal(tile:absoluteRelativeTo(5, 4), 0)
	end,

	["worldx and worldy scale by the tile size, drawx adds the offset"] = function()
		local wall = fakeWall()
		wall.offset = 4
		local tile = tileWith(fakeFloor(), fakeFloor(), wall, 3, 4)
		assert.equal(tile:worldx(), 24)
		assert.equal(tile:worldy(), 32)
		assert.equal(tile:drawx(), 28)
		assert.equal(tile:drawy(), 36)
		assert.equal(tile:getX(), 28)
		assert.equal(tile:getY(), 36)
	end,

	["the accessors read the fields, cblock erases nothing"] = function()
		local floor, overlay, wall = fakeFloor(), fakeFloor(), fakeWall()
		local tile = tileWith(floor, overlay, wall)
		assert.equal(tile:floor(), floor)
		assert.equal(tile:block(), wall)
		assert.equal(tile:overlay(), overlay)
		assert.equal(tile:cblock(), wall)
		local other = fakeWall()
		tile:updateBlockReference(other)
		assert.equal(tile:block(), other)
		assert.equal(tile:floorID(), floor.id)
		assert.equal(tile:blockID(), other.id)
		assert.equal(tile:overlayID(), overlay.id)
	end,

	["team is derelict without a build, and the center is the tile"] = function()
		withContent()
		local tile = Tile.new(1, 1)
		assert.equal(tile:team(), Team.derelict)
		assert.equal(tile:getTeamID(), 0)
		assert.equal(tile:isCenter(), true)
		assert.equal(tile:centerX(), 1)
		assert.equal(tile:centerY(), 1)
		tile:setTeam(Team.sharded)
		assert.equal(tile:team(), Team.derelict)
	end,

	["passable follows Java's truth table"] = function()
		-- A solid floor under air blocks; a non-solid floor under air passes.
		local open = tileWith(fakeFloor({ solid = false }), fakeFloor(), fakeWall({ solid = false }))
		assert.equal(open:passable(), true)
		local air = Vars.content:block("air")
		local closedFloor = tileWith(fakeFloor({ solid = true }), air, air)
		assert.equal(closedFloor:passable(), false)
		-- A solid wall that is neither destructible nor updating blocks, even on open floor.
		local walled = tileWith(fakeFloor(), fakeFloor(), fakeWall({ solid = true }))
		assert.equal(walled:passable(), false)
		local updatable = tileWith(fakeFloor(), fakeFloor(), fakeWall({ solid = true, update = true }))
		assert.equal(updatable:passable(), true)
		local destructible = tileWith(fakeFloor(), fakeFloor(), fakeWall({ solid = true, destructible = true }))
		assert.equal(destructible:passable(), true)
		-- A solidifying wall over a solid floor still blocks.
		local solidifes =
			tileWith(fakeFloor({ solid = true }), fakeFloor(), fakeWall({ solid = false, solidifes = true }))
		assert.equal(solidifes:passable(), false)
	end,

	["solid, legSolid, dangerous and isDeep read the floor and wall"] = function()
		local tile = tileWith(fakeFloor({ solid = true }), fakeFloor(), fakeWall())
		assert.equal(tile:solid(), true)
		tile.floorField.solid = false
		assert.equal(tile:solid(), false)
		tile.blockField.solid = true
		assert.equal(tile:solid(), true)
		-- legSolid: dark static walls, or solid floor under air.
		local wall = fakeWall({ solid = true })
		local dark = tileWith(fakeFloor(), fakeFloor(), wall)
		wall.data = nil
		dark.data = 2
		assert.equal(dark:legSolid(), true)
		dark.data = 1
		assert.equal(dark:legSolid(), false)
		-- dangerous: an open floor that is deep or damaging.
		local deep = tileWith(fakeFloor(), fakeFloor(), fakeWall())
		assert.equal(deep:dangerous(), false)
		assert.equal(deep:isDeep(), false)
	end,

	["synthetic, breakable and shouldSaveData read the wall"] = function()
		local tile = tileWith(fakeFloor(), fakeFloor(), fakeWall())
		assert.equal(tile:synthetic(), false)
		assert.equal(tile:breakable(), false)
		assert.equal(tile:shouldSaveData(), false)
		tile.blockField.update = true
		assert.equal(tile:synthetic(), true)
		assert.equal(tile:breakable(), true)
		tile.floorField.saveData = true
		assert.equal(tile:shouldSaveData(), true)
	end,

	["drop prefers the overlay's item, wallDrop the wall's"] = function()
		local copper, lead = { name = "copper" }, { name = "lead" }
		local floor = fakeFloor({ itemDrop = copper })
		local overlay = fakeFloor({ itemDrop = lead })
		local tile = tileWith(floor, overlay, fakeWall())
		assert.equal(tile:drop(), lead)
		overlay.itemDrop = nil
		assert.equal(tile:drop(), copper)
		-- A wall with its own drop wins over ore; ore needs a wallOre overlay on a plain wall.
		local walled = tileWith(floor, overlay, fakeWall({ solid = true, itemDrop = lead }))
		assert.equal(walled:wallDrop(), lead)
		local ore = tileWith(floor, fakeFloor({ wallOre = true, itemDrop = lead }), fakeWall({ solid = true }))
		assert.equal(ore:wallDrop(), lead)
		local plain = tileWith(floor, fakeFloor(), fakeWall({ solid = true }))
		assert.equal(plain:wallDrop(), nil)
		local open = tileWith(floor, overlay, fakeWall({ solid = false }))
		assert.equal(open:wallDrop(), nil)
	end,

	["displayable needs a drop or a liquid under air"] = function()
		withContent()
		local air = Vars.content:block("air")
		local tile = Tile.new(0, 0)
		tile.floorField = fakeFloor({ itemDrop = { name = "copper" } })
		assert.equal(tile:displayable(), true)
		tile.floorField.itemDrop = nil
		assert.equal(tile:displayable(), false)
		tile.floorField.liquidDrop = { name = "water" }
		assert.equal(tile:displayable(), true)
		assert.equal(air ~= nil, true)
	end,

	["getFlammability reads the floor's liquid under air, else zero"] = function()
		withContent()
		local air = Vars.content:block("air")
		local stone = Vars.content:block("stone")
		local tile = Tile.new(0, 0)
		tile.floorField = fakeFloor({ liquidDrop = { flammability = 0.5 } })
		assert.equal(tile:getFlammability(), 0.5)
		tile.floorField.liquidDrop = nil
		assert.equal(tile:getFlammability(), 0)
		tile.blockField = stone
		assert.equal(tile:block(), stone)
		assert.equal(tile:getFlammability(), 0)
		assert.equal(air ~= nil, true)
	end,

	["staticDarkness keeps the data of dark static walls"] = function()
		local tile = tileWith(fakeFloor(), fakeFloor(), fakeWall({ solid = true }))
		tile.data = 3
		assert.equal(tile:staticDarkness(), 3)
		tile.data = 0
		assert.equal(tile:staticDarkness(), 0)
		tile.blockField.fillsTile = false
		tile.data = 3
		assert.equal(tile:staticDarkness(), 0)
	end,

	["getPackedData and setPackedData round-trip, layout as the @Struct"] = function()
		withContent()
		local tile = Tile.new(0, 0)
		-- extraData in the low 32 bits, then data, floorData, overlayData a byte each going up.
		tile.extraData = 1
		tile.data = 2
		tile.floorData = 3
		tile.overlayData = 4
		local hi, lo = tile:getPackedData()
		assert.equal({ hi, lo }, { 2 + 3 * 256 + 4 * 65536, 1 })
		local other = Tile.new(0, 0)
		other:setPackedData(hi, lo)
		assert.equal({ other.extraData, other.data, other.floorData, other.overlayData }, { 1, 2, 3, 4 })
		-- Negative bytes and ints wrap as Java's casts do.
		other:setPackedData(255 + 25 * 256 + 128 * 65536, 4294967295)
		assert.equal({ other.extraData, other.data, other.floorData, other.overlayData }, { -1, -1, 25, -128 })
		local hi2, lo2 = other:getPackedData()
		assert.equal({ hi2, lo2 }, { 255 + 25 * 256 + 128 * 65536, 4294967295 })
	end,

	["getLinkedTiles visits just this tile for a 1x1 block"] = function()
		local tile = tileWith(fakeFloor(), fakeFloor(), fakeWall())
		local seen: { any } = {}
		tile:getLinkedTiles(function(found: any)
			table.insert(seen, found)
		end)
		assert.equal(seen, { tile })
		local seq = Seq.new()
		seq:add("stale")
		assert.equal(tile:getLinkedTiles(seq), seq)
		assert.equal(seq.size, 1)
		assert.equal(seq:get(0), tile)
		local asSeq = Seq.new()
		assert.equal(tile:getLinkedTilesAs(fakeWall(), asSeq), asSeq)
		assert.equal(asSeq.size, 1)
	end,

	["getHitbox and getBounds frame the tile in world units"] = function()
		local wall = fakeWall()
		wall.offset = 0
		local tile = tileWith(fakeFloor(), fakeFloor(), wall, 3, 4)
		local Rect = require("../../../src/core/arc/math/geom/Rect")
		-- The hitbox centers the block's footprint on the tile's drawn position.
		local hitbox = tile:getHitbox(Rect.new())
		assert.equal({ hitbox.x, hitbox.y, hitbox.width, hitbox.height }, { 20, 28, 8, 8 })
		local bounds = tile:getBounds(Rect.new())
		assert.equal({ bounds.x, bounds.y, bounds.width, bounds.height }, { 20, 28, 8, 8 })
		wall.size = 2
		wall.offset = 4
		local big = tile:getHitbox(Rect.new())
		assert.equal({ big.x, big.y, big.width, big.height }, { 20, 28, 16, 16 })
	end,

	["adjacentTo reads relativeTo"] = function()
		withContent()
		local tile = Tile.new(5, 5)
		assert.truthy(tile:adjacentTo(Tile.new(5, 4)))
		assert.truthy(not tile:adjacentTo(Tile.new(7, 5)))
	end,

	["Position's defaults work off drawx and drawy"] = function()
		local wall = fakeWall()
		wall.offset = 0
		local tile = tileWith(fakeFloor(), fakeFloor(), wall, 1, 0)
		assert.equal(tile:dst(11, 0), 3)
		assert.equal(tile:dst2(11, 0), 9)
		-- angleTo goes through Angles' tables, which do not land exactly on 0.
		assert.near(tile:angleTo(11, 0), 0, 0.001)
		assert.truthy(tile:within(10, 0, 3))
		assert.truthy(not tile:within(10, 0, 1))
	end,

	["without a world, and what only a client draws, errors, naming its cause"] = function()
		withContent()
		local varsAny = Vars :: any
		varsAny.world = nil
		local tile = Tile.new(2, 2)
		local floor = fakeFloor()
		local wall = fakeWall()
		assert.errors(function()
			tile:array()
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:inMapArea()
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:setBlock(wall, Team.derelict, 0)
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:setFloor(floor)
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:setOverlay(floor)
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:setAir()
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:remove()
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:nearby(0)
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:nearbyBuild(0)
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:circle(1, function(_found: any) end)
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:changed()
		end, "Tile: not yet ported (Vars.world)")
		assert.errors(function()
			tile:display({})
		end, "Tile: not yet ported (UI)")
		assert.errors(function()
			Tile.setTileBlocks(wall, Team.derelict, { 0 })
		end, "Tile: not yet ported (Vars.world)")
		-- A client's renderer, once there is a world.
		Vars.world = World.new()
		local ok, err = pcall(tile.recache, tile)
		Vars.headless = true
		tile:recache()
		tile:recacheWall()
		Vars.headless = false
		Vars.world = nil
		assert.equal(ok, false)
		assert.truthy(string.find(err :: any, "Tile: not yet ported (renderer)", 1, true) ~= nil, err :: any)
		assert.equal(tile:interactable(Team.sharded), true, "a derelict tile is interactable")
	end,
})
