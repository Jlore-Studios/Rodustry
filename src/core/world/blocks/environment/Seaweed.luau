--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/Seaweed.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- Seaweed that sways in the water.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported".
local Prop = require("./Prop")

local Seaweed = setmetatable({}, Prop)
Seaweed.__index = Seaweed

export type Seaweed = any

function Seaweed.construct(self: Seaweed, name: string)
	Prop.construct(self, name)

	self.obstructsLight = false
end

function Seaweed.new(name: string): Seaweed
	local self = setmetatable({}, Seaweed)
	Seaweed.construct(self, name)
	return self
end

function Seaweed.drawBase(_self: Seaweed, _tile: any)
	error("Seaweed: not yet ported (rendering)", 2)
end

return Seaweed
