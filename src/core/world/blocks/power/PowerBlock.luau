--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- The base of the power blocks: solid, updating, holding a PowerModule, in the power group.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")

local PowerBlock = setmetatable({}, Block)
PowerBlock.__index = PowerBlock

export type PowerBlock = any

function PowerBlock.construct(self: PowerBlock, name: string)
	Block.construct(self, name)
	self.update = true
	self.solid = true
	self.hasPower = true
	self.group = BlockGroup.power
end

function PowerBlock.new(name: string): PowerBlock
	local self = setmetatable({}, PowerBlock)
	PowerBlock.construct(self, name)
	return self
end

-- Whether x is a PowerBlock: its class, or a superclass of its class, is PowerBlock.
function PowerBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerBlock
