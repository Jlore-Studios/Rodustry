--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemEfficiency.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: display waits for Stats.

-- A ConsumeItemFilter whose stats show each item's efficiency multiplier; the consumer itself is its parent's.
--
-- Not yet ported, erroring "not yet ported": display(stats), which needs Stats, as ConsumeItemFilter's does.
local ConsumeItemFilter = require("./ConsumeItemFilter")

local ConsumeItemEfficiency = setmetatable({}, ConsumeItemFilter)
ConsumeItemEfficiency.__index = ConsumeItemEfficiency

export type ConsumeItemEfficiency = any

local function notPorted(what: string): never
	error(`ConsumeItemEfficiency: not yet ported ({what})`, 3)
end

-- new(filter) and new(), whose filter passes nothing.
function ConsumeItemEfficiency.construct(self: ConsumeItemEfficiency, filter: ((any) -> boolean)?)
	ConsumeItemFilter.construct(self, filter)
	-- This has no effect on the consumer itself, but is used for stat display.
	self.itemDurationMultipliers = nil
end

function ConsumeItemEfficiency.new(filter: ((any) -> boolean)?): ConsumeItemEfficiency
	local self = setmetatable({}, ConsumeItemEfficiency)
	ConsumeItemEfficiency.construct(self, filter)
	return self
end

function ConsumeItemEfficiency.display(_self: ConsumeItemEfficiency, _stats: any)
	notPorted("Stats")
end

function ConsumeItemEfficiency.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemEfficiency then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemEfficiency
