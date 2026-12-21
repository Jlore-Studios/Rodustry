--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; no building.

-- The base of the blocks that make a unit and slide it out as a payload:
-- the units group, rotating, solid and updating.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: UnitBuild, upstream's inner class, comes with the
--     buildings, and with it unitBlockSpawn, the call a dumped payload
--     makes to clear itself.
local BlockGroup = require("../../meta/BlockGroup")
local PayloadBlock = require("../payloads/PayloadBlock")

local UnitBlock = setmetatable({}, PayloadBlock)
UnitBlock.__index = UnitBlock

export type UnitBlock = any

local function notPorted(what: string): never
	error(`UnitBlock: not yet ported ({what})`, 3)
end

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

function UnitBlock.unitBlockSpawn(_tile: any)
	notPorted("buildings")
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
