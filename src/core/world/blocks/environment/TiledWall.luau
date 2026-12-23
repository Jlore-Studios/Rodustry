--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TiledWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: all but telling the floor renderer.

-- A wall drawn in packed square tiles, as large as the area allows.
--
-- Partial (port/status.json): on a client, a scan that changes a tile's square errors "not yet ported
-- (FloorRenderer)", which would draw the old square's root and the tile again.
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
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

function TiledWall.load(self: TiledWall)
	StaticWall.load(self)

	self.sizedRegions = table.create(self.maxSize + 1)
	self.sizedRegions[1] = {}

	for size = 1, self.maxSize do
		local sized = table.create(math.max(self.variants, 1))
		for v = 0, math.max(self.variants, 1) - 1 do
			local base = Core.atlas:find(self.name .. "-" .. size .. "-" .. v)
			local actualSize = size
			if not base:found() then
				base = Core.atlas:find(self.name .. "-" .. size)
			end
			if not base:found() then
				actualSize = 1 -- the 1x1 sprite should not be split like a larger region
				base = self.region
			end

			sized[v + 1] = base:split(Num.idiv(base.width, actualSize), Num.idiv(base.height, actualSize))
		end
		self.sizedRegions[size + 1] = sized
	end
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
					notPorted("FloorRenderer")
				end

				-- mark as updated
				Vars.world.tiles:setTmpBlockState(other:array(), TiledState.get(x, y, size, changes))
			end
		end
	end
end

function TiledWall.drawBase(self: TiledWall, tile: any)
	local hi, lo = self:state(tile)
	-- stale state, start scanning.
	if TiledState.changes(hi, lo) ~= Vars.world.tileChanges then
		self:scan(tile)
		-- state has most likely updated
		hi, lo = self:state(tile)
	end

	local size = Mathf.clampInt(TiledState.size(hi, lo), 1, self.maxSize)
	local cx, cy = TiledState.x(hi, lo), TiledState.y(hi, lo)
	local variant = self:variant(tile.x - cx, tile.y - cy, self.variants)

	local regions = self.sizedRegions[size + 1][variant + 1]

	Draw.rect(
		regions[Mathf.clampInt(cx, 0, #regions - 1) + 1][Mathf.clampInt(size - 1 - cy, 0, #regions[1] - 1) + 1],
		tile:worldx(),
		tile:worldy()
	)
end

return TiledWall
