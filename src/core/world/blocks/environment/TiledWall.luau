--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TiledWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: all but the drawing.

-- A wall drawn in packed square tiles, as large as the area allows.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": load and
-- drawBase (rendering), and what a client's scan redraws. scan reads Tile.nearby, which is the world lane's and errors
-- until it lands. The sized regions stay nil.
local StaticWall = require("./StaticWall")
local TiledFloor = require("./TiledFloor")
local Vars: any = require("../../../Vars")

local TiledWall = setmetatable({}, StaticWall)
TiledWall.__index = TiledWall

export type TiledWall = any

local TiledState = TiledFloor.TiledState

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

-- A long, as hi, lo.
function TiledWall.state(_self: TiledWall, tile: any): (number, number)
	return Vars.world.tiles:getTmpBlockState(tile:array())
end

function TiledWall.blockChanged(self: TiledWall, tile: any)
	if Vars.headless then
		return
	end

	if not Vars.world:isGenerating() and TiledState.changes(self:state(tile)) ~= Vars.world.tileChanges then
		self:scan(tile)
	end
end

function TiledWall.scan(self: TiledWall, tile: any)
	-- max size possible
	local size = self.maxSize
	local changes = Vars.world.tileChanges

	-- scan to the top right for the biggest size possible. Java's loops read size again at every step.
	local cx = 0
	while cx < size do
		local cy = 0
		while cy < size do
			local other = tile:nearby(cx, cy)
			if other == nil or other:block() ~= self or TiledState.changes(self:state(other)) == changes then
				size = math.min(math.max(cx, cy), size)
			end
			cy += 1
		end
		cx += 1
	end

	-- assign roots based on max value
	for x = 0, size - 1 do
		for y = 0, size - 1 do
			local other = tile:nearby(x, y)
			if other ~= nil then
				local hi, lo = self:state(other)

				if not Vars.headless and (hi ~= 0 or lo ~= 0) then
					-- renderer.blocks.floor.recacheTile(other), and its old root's
					notPorted("rendering")
				end

				-- mark as updated
				Vars.world.tiles:setTmpBlockState(other:array(), TiledState.get(x, y, size, changes))
			end
		end
	end
end

function TiledWall.drawBase(_self: TiledWall, _tile: any)
	notPorted("rendering")
end

return TiledWall
