--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but sending unitBlockSpawn; the field progress is progressField.

-- The base of the blocks that make a unit and slide it out as a payload:
-- the units group, rotating, solid and updating.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - unitBlockSpawn runs where it is called, as upstream's does on a server; sending it to clients is src/net's.
local BlockGroup = require("../../meta/BlockGroup")
local Building = require("../../../entities/Building")
local PayloadBlock = require("../payloads/PayloadBlock")

local UnitBlock = setmetatable({}, PayloadBlock)
UnitBlock.__index = UnitBlock

export type UnitBlock = any

function UnitBlock.construct(self: UnitBlock, name: string)
	PayloadBlock.construct(self, name)
	self.group = BlockGroup.units
	self.outputsPayload = true
	self.rotate = true
	self.update = true
	self.solid = true
end

function UnitBlock.new(name: string): UnitBlock
	local self = setmetatable({}, UnitBlock)
	UnitBlock.construct(self, name)
	return self
end

-- UnitBuild. Its progress field shares Building's progress() name, so it is progressField.
local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local UnitBuild = setmetatable({}, PayloadBlockBuild)
UnitBuild.__index = UnitBuild
UnitBlock.UnitBuild = UnitBuild
UnitBlock.buildClass = UnitBuild

export type UnitBuild = any

function UnitBuild.construct(self: UnitBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.progressField = 0
	self.time = 0
	self.speedScl = 0
end

function UnitBuild.spawned(self: UnitBuild)
	self.progressField = 0
	self.payload = nil
end

-- dumpPayload() alone, as PayloadBlockBuild's: with a payload to dump it is Building's.
function UnitBuild.dumpPayload(self: UnitBuild, todump: any?): boolean
	if todump ~= nil then
		return PayloadBlockBuild.dumpPayload(self, todump)
	end
	if self.payload:dump() then
		UnitBlock.unitBlockSpawn(self.tile)
	end
	return false
end

-- Upstream's server remote (Call.unitBlockSpawn): the building's unit is out. Sending it is src/net's.
function UnitBlock.unitBlockSpawn(tile: any)
	if tile == nil or not Building.instanceOf(tile.build, UnitBuild) then
		return
	end
	tile.build:spawned()
end

-- Whether x is a UnitBlock: its class, or a superclass of its class, is UnitBlock.
function UnitBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitBlock
