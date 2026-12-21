--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/MemoryBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, accessible, canBreak, the capacity sense and setStats; no building.

-- A numbered memory for logic: each building holds memoryCapacity slots,
-- each a number or an object, that processors read and write by address.
-- A privileged cell (a world cell) can only be edited where the rules
-- allow world processors.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: MemoryBuild, upstream's inner class, comes with the
--     buildings, and with it the two slot arrays and their saved form
--     (TypeIO), which the logic milestone (M11) makes run.
--   - sense past the capacity is Block's, which errors until logic lands.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local LAccess = require("../../../logic/LAccess")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local MemoryBlock = setmetatable({}, Block)
MemoryBlock.__index = MemoryBlock

export type MemoryBlock = any

function MemoryBlock.construct(self: MemoryBlock, name: string)
	Block.construct(self, name)
	self.memoryCapacity = 32

	self.destructible = true
	self.solid = true
	self.group = BlockGroup.logic
	self.drawDisabled = false
	self.envEnabled = Env.any
	self.canOverdrive = false
end

function MemoryBlock.new(name: string): MemoryBlock
	local self = setmetatable({}, MemoryBlock)
	MemoryBlock.construct(self, name)
	return self
end

function MemoryBlock.setStats(self: MemoryBlock)
	Block.setStats(self)

	self.stats:add(Stat.memoryCapacity, self.memoryCapacity, StatUnit.none)
end

function MemoryBlock.accessible(self: MemoryBlock): boolean
	return not self.privileged or Vars.state.rules.editor or Vars.state.rules.allowEditWorldProcessors
end

function MemoryBlock.sense(self: MemoryBlock, sensor: any): number
	if sensor == LAccess.memoryCapacity then
		return self.memoryCapacity
	end
	return Block.sense(self, sensor)
end

function MemoryBlock.canBreak(self: MemoryBlock, _tile: any): boolean
	return self:accessible()
end

-- Whether x is a MemoryBlock: its class, or a superclass of its class, is MemoryBlock.
function MemoryBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MemoryBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MemoryBlock
