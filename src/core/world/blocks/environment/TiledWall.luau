--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TiledWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the constructors; no drawing, World or Tile.

-- A wall drawn in packed square tiles, as large as the area allows.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": load and drawBase (rendering),
-- and what reads the world's tiles (state, blockChanged, scan). The sized regions stay nil, and the packed tile
-- state (TiledState) comes with the Tile.
local StaticWall = require("./StaticWall")

local TiledWall = setmetatable({}, StaticWall)
TiledWall.__index = TiledWall

export type TiledWall = any

local function notPorted(what: string): never
	error(`TiledWall: not yet ported ({what})`, 3)
end

-- TiledWall(name), and TiledWall(name, variants, maxSize).
function TiledWall.construct(self: TiledWall, name: string, variants: number?, maxSize: number?)
	StaticWall.construct(self, name)
	self.sizedRegions = nil
	self.maxSize = 3

	if variants ~= nil then
		self.variants = variants
	end
	if maxSize ~= nil then
		self.maxSize = maxSize
	end
end

function TiledWall.new(name: string, variants: number?, maxSize: number?): TiledWall
	local self = setmetatable({}, TiledWall)
	TiledWall.construct(self, name, variants, maxSize)
	return self
end

function TiledWall.load(_self: TiledWall)
	notPorted("rendering")
end

function TiledWall.state(_self: TiledWall, _tile: any): number
	-- world.tiles.getTmpBlockState(tile.array())
	return notPorted("World")
end

function TiledWall.blockChanged(_self: TiledWall, _tile: any)
	-- scans when the packed state is stale, unless the world is generating
	notPorted("World")
end

function TiledWall.scan(_self: TiledWall, _tile: any)
	notPorted("World")
end

function TiledWall.drawBase(_self: TiledWall, _tile: any)
	notPorted("rendering")
end

return TiledWall
