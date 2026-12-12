--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/SeaBush.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing; rand is seeded with 0.

-- An underwater bush whose lobes wave.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported". The regions stay nil. rand, the
-- generator drawBase reseeds from each tile's position before it draws, is seeded with 0 here rather than from the
-- clock, as Rodustry's core never reads it (CLAUDE.md, Purity).
local Num = require("../../../java/Num")
local Prop = require("./Prop")
local Rand = require("../../../arc/math/Rand")

local f32 = Num.f32

local SeaBush = setmetatable({}, Prop)
SeaBush.__index = SeaBush

export type SeaBush = any

SeaBush.rand = Rand.new()

function SeaBush.construct(self: SeaBush, name: string)
	Prop.construct(self, name)
	self.botRegion = nil
	self.centerRegion = nil

	self.lobesMin = 7
	self.lobesMax = 7
	self.botAngle = 60
	self.origin = f32(0.1)
	self.sclMin = 30
	self.sclMax = 50
	self.magMin = 5
	self.magMax = 15
	self.timeRange = 40
	self.spread = 0

	self.variants = 0
	self.obstructsLight = false
end

function SeaBush.new(name: string): SeaBush
	local self = setmetatable({}, SeaBush)
	SeaBush.construct(self, name)
	return self
end

function SeaBush.drawBase(_self: SeaBush, _tile: any)
	error("SeaBush: not yet ported (rendering)", 2)
end

return SeaBush
