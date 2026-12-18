--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerDistributor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- A power block that gives power out without consuming any itself: the generators and the
-- battery extend it.
local PowerBlock = require("./PowerBlock")

local PowerDistributor = setmetatable({}, PowerBlock)
PowerDistributor.__index = PowerDistributor

export type PowerDistributor = any

function PowerDistributor.construct(self: PowerDistributor, name: string)
	PowerBlock.construct(self, name)
	self.consumesPower = false
	self.outputsPower = true
end

function PowerDistributor.new(name: string): PowerDistributor
	local self = setmetatable({}, PowerDistributor)
	PowerDistributor.construct(self, name)
	return self
end

-- Whether x is a PowerDistributor: its class, or a superclass of its class, is PowerDistributor.
function PowerDistributor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerDistributor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerDistributor
