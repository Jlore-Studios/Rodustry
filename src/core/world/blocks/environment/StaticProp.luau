--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/StaticProp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- A prop drawn in the static cache rather than each frame.
local Prop = require("./Prop")

local StaticProp = setmetatable({}, Prop)
StaticProp.__index = StaticProp

export type StaticProp = any

function StaticProp.construct(self: StaticProp, name: string)
	Prop.construct(self, name)
	self.drawDynamic = false
	self.drawCached = true
end

function StaticProp.new(name: string): StaticProp
	local self = setmetatable({}, StaticProp)
	StaticProp.construct(self, name)
	return self
end

return StaticProp
