--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TiledFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: all but telling the floor renderer.

-- A floor drawn in packed square tiles, as large as the area allows.
--
-- TiledState is the packer upstream's annotation processor generates from TiledStateStruct: a long, here hi, lo, that
-- holds x and y in 4 bits each, size in 8 and the world's change count in 32, from the low bit up.
--
-- Partial (port/status.json): on a client, a scan that changes a tile's square errors "not yet ported
-- (FloorRenderer)", which would draw the old square's root and the tile again.
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Floor = require("./Floor")
local Integer = require("../../../java/Integer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Vars: any = require("../../../Vars")

local TiledFloor = setmetatable({}, Floor)
TiledFloor.__index = TiledFloor

export type TiledFloor = any

local function notPorted(what: string): never
	error(`TiledFloor: not yet ported ({what})`, 3)
end

local TiledState = {}
TiledFloor.TiledState = TiledState

function TiledState.get(x: number, y: number, size: number, changes: number): (number, number)
	local low =
		bit32.bor(bit32.band(x, 0xf), bit32.lshift(bit32.band(y, 0xf), 4), bit32.lshift(bit32.band(size, 0xff), 8))
	return bit32.rshift(changes, 16), bit32.bor(low, bit32.lshift(changes, 16))
end

function TiledState.x(_hi: number, lo: number): number
	return bit32.band(lo, 0xf)
end

function TiledState.y(_hi: number, lo: number): number
	return bit32.band(bit32.rshift(lo, 4), 0xf)
end

function TiledState.size(_hi: number, lo: number): number
	return bit32.band(bit32.rshift(lo, 8), 0xff)
end

function TiledState.changes(hi: number, lo: number): number
	return Integer.bor(bit32.lshift(hi, 16), bit32.rshift(lo, 16))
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

function TiledFloor.load(self: TiledFloor)
	Floor.load(self)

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
function TiledFloor.state(_self: TiledFloor, tile: any): (number, number)
	return Vars.world.tiles:getTmpFloorState(tile:array())
end

function TiledFloor.floorChanged(self: TiledFloor, tile: any)
	-- TODO: none of this state needs to update on servers right now, but it could cause issues if blocks require a certain alignment
	-- either way, this wouldn't be called on map load on servers, so it's broken there
	if Vars.headless then
		return
	end

	if not Vars.world:isGenerating() and TiledState.changes(self:state(tile)) ~= Vars.world.floorChanges then
		self:scan(tile)
	end
end

function TiledFloor.scan(self: TiledFloor, tile: any)
	-- max size possible
	local size = self.maxSize
	local changes = Vars.world.floorChanges
	local isOverlay = tile:overlay() == self

	-- scan to the top right for the biggest size possible. Java's loops read size again at every step.
	local cx = 0
	while cx < size do
		local cy = 0
		while cy < size do
			local other = tile:nearby(cx, cy)
			if
				other == nil
				or (if isOverlay then other:overlay() else other:floor()) ~= self
				or TiledState.changes(self:state(other)) == changes
			then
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
				Vars.world.tiles:setTmpFloorState(other:array(), TiledState.get(x, y, size, changes))
			end
		end
	end
end

function TiledFloor.drawMain(self: TiledFloor, tile: any)
	local hi, lo = self:state(tile)
	-- stale state, start scanning.
	if TiledState.changes(hi, lo) ~= Vars.world.floorChanges then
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

return TiledFloor
