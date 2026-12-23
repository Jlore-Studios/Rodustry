--!strict
-- Rodustry: original file (GPL-3.0).
-- The maps that the map specs share: tiles from a vector file's layers (tools/extract/VectorsMaps.java's Palette), and
-- the comparison with the layers that Java wrote afterwards.
--
-- The tiles are the port's own, but for their writes: setFloor, setOverlay, setBlock and remove assign the field, which
-- is all that upstream's do to these tiles while a headless world generates.

local Blocks = require("../src/core/content/Blocks")
local GameState = require("../src/core/core/GameState")
local Tile = require("../src/core/world/Tile")
local Tiles = require("../src/core/world/Tiles")
local Vars = require("../src/core/Vars")
local globals = require("./globals")
local latest = require("./latest")

local maptiles = {}

local built: any = nil

-- A new game, with the base game's content. That is built once, and again if another spec has loaded its own since:
-- Blocks, CacheLayer and the rest hold the last one built.
function maptiles.withContent()
	if Vars.content ~= built or not latest(built) then
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	end
	Vars.state = GameState.new()
end

-- The spec's tests, each putting back the world and the state it found, and taking away the listeners it added (a World
-- adds three): other specs count on the ones they made, or none. The content stays, since building it is slow.
function maptiles.spec(tests: { [string]: () -> () }): { [string]: () -> () }
	local vars = Vars :: any
	for name, test in table.clone(tests) do
		tests[name] = function()
			local hidden = globals.snapshot()
			local world, state = vars.world, vars.state
			local ok, message = pcall(test)
			vars.world, vars.state = world, state
			globals.restoreHidden(hidden)
			if not ok then
				error(message, 0)
			end
		end
	end
	return tests
end

local GenTile = setmetatable({}, Tile) :: any
GenTile.__index = GenTile
maptiles.GenTile = GenTile

function GenTile.setFloor(self: any, floor: any)
	self.floorField = floor
end

function GenTile.setOverlay(self: any, overlay: any)
	self.overlayField = overlay
end

function GenTile.clearOverlay(self: any)
	self:setOverlay(Blocks.air)
end

function GenTile.setBlock(self: any, block: any)
	self.blockField = block
end

function GenTile.remove(self: any)
	self:setBlock(Blocks.air)
	self.build = nil
end

-- Tile.solid stops at a building until Building lands.
function GenTile.solid(self: any): boolean
	return self.blockField.solid or self.floorField.solid or (self.build ~= nil and self.build:checkSolid())
end

function maptiles.tile(x: number, y: number): any
	return setmetatable(Tile.new(x, y) :: any, GenTile)
end

-- The block of the i-th tile (from 0) in a layer. The palette's n-th block is written as character 48 + n, past the
-- backslash one further.
function maptiles.block(palette: { string }, layer: string, i: number): any
	local code = string.byte(layer, i + 1)
	if code > 92 then
		code -= 1
	end
	return Vars.content:block(palette[code - 48 + 1])
end

-- The map of `case`: its w, h, floor, overlay and block.
function maptiles.tiles(palette: { string }, case: any): any
	local tiles = Tiles.new(case.w, case.h)
	for i = 0, case.w * case.h - 1 do
		local tile = maptiles.tile(i % case.w, i // case.w)
		tile.floorField = maptiles.block(palette, case.floor, i)
		tile.overlayField = maptiles.block(palette, case.overlay, i)
		tile.blockField = maptiles.block(palette, case.block, i)
		tiles:seti(i, tile)
	end
	return tiles
end

-- How many tiles differ from the layers of `want`, and the first that does.
function maptiles.differences(palette: { string }, tiles: any, want: any): (number, string?)
	local wrong = 0
	local first: string? = nil
	for i = 0, tiles.width * tiles.height - 1 do
		local tile = tiles:geti(i)
		local floor = maptiles.block(palette, want.floor, i)
		local overlay = maptiles.block(palette, want.overlay, i)
		local block = maptiles.block(palette, want.block, i)
		if tile:floor() ~= floor or tile:overlay() ~= overlay or tile:block() ~= block then
			wrong += 1
			first = first
				or `({tile.x}, {tile.y}) is {tile:floor().name}/{tile:overlay().name}/{tile:block().name}, Java has {floor.name}/{overlay.name}/{block.name}`
		end
	end
	return wrong, first
end

-- Runs f with every Tile writing as these do, for a generator that makes its own tiles: Tile.new reports the change to
-- the world, which isn't ported. Returns what pcall(f) does.
function maptiles.quietly(f: () -> ()): (boolean, any)
	local class = Tile :: any
	local kept: { [string]: any } = {}
	local quiet: { [string]: any } = {
		changed = function() end,
		setFloor = GenTile.setFloor,
		setOverlay = GenTile.setOverlay,
		clearOverlay = GenTile.clearOverlay,
		setBlock = GenTile.setBlock,
		remove = GenTile.remove,
	}
	for name, write in quiet do
		kept[name] = class[name]
		class[name] = write
	end
	local ok, message = pcall(f)
	for name, write in kept do
		class[name] = write
	end
	return ok, message
end

return maptiles
