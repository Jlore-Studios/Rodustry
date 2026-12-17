--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TiledFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the constructors; no drawing, World or Tile.

-- A floor drawn in packed square tiles, as large as the area allows.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": load and drawMain (rendering),
-- and what reads the world's tiles (state, floorChanged, scan). The sized regions stay nil, and the packed tile
-- state (TiledState) comes with the Tile.
local Floor = require("./Floor")

local TiledFloor = setmetatable({}, Floor)
TiledFloor.__index = TiledFloor

export type TiledFloor = any

local function notPorted(what: string): never
	error(`TiledFloor: not yet ported ({what})`, 3)
end

-- TiledFloor(name), and TiledFloor(name, variants, maxSize).
function TiledFloor.construct(self: TiledFloor, name: string, variants: number?, maxSize: number?)
	Floor.construct(self, name)
	self.sizedRegions = nil
	self.maxSize = 3

	if variants ~= nil then
		self.variants = variants
	end
	if maxSize ~= nil then
		self.maxSize = maxSize
	end
end

function TiledFloor.new(name: string, variants: number?, maxSize: number?): TiledFloor
	local self = setmetatable({}, TiledFloor)
	TiledFloor.construct(self, name, variants, maxSize)
	return self
end

function TiledFloor.load(_self: TiledFloor)
	notPorted("rendering")
end

function TiledFloor.state(_self: TiledFloor, _tile: any): number
	-- world.tiles.getTmpFloorState(tile.array())
	return notPorted("World")
end

function TiledFloor.floorChanged(_self: TiledFloor, _tile: any)
	-- scans when the packed state is stale, unless the world is generating
	notPorted("World")
end

function TiledFloor.scan(_self: TiledFloor, _tile: any)
	notPorted("World")
end

function TiledFloor.drawMain(_self: TiledFloor, _tile: any)
	notPorted("rendering")
end

return TiledFloor
