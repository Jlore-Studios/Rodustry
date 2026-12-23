--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/WobbleProp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: no drawing; the break sound is nil.

-- A prop that wobbles in the wind.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported". The break sound, Sounds.plantBreak,
-- is nil: sounds aren't ported.
local Num = require("../../../java/Num")
local Prop = require("./Prop")

local WobbleProp = setmetatable({}, Prop)
WobbleProp.__index = WobbleProp

export type WobbleProp = any

function WobbleProp.construct(self: WobbleProp, name: string)
	Prop.construct(self, name)
	self.wscl = 25
	self.wmag = Num.f32(0.4)
	self.wtscl = 1
	self.wmag2 = 1

	self.breakSound = nil -- Sounds.plantBreak
end

function WobbleProp.new(name: string): WobbleProp
	local self = setmetatable({}, WobbleProp)
	WobbleProp.construct(self, name)
	return self
end

function WobbleProp.drawBase(_self: WobbleProp, _tile: any)
	error("WobbleProp: not yet ported (rendering)", 2)
end

return WobbleProp
