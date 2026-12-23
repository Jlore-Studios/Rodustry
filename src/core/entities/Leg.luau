--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Leg.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- One leg of a walking unit: where its joint and its foot are.
local Vec2 = require("../arc/math/geom/Vec2")

local Leg = {}
Leg.__index = Leg

export type Leg = typeof(setmetatable(
	{} :: {
		joint: Vec2.Vec2,
		base: Vec2.Vec2,
		group: number,
		moving: boolean,
		stage: number,
	},
	Leg
))

function Leg.new(): Leg
	return setmetatable({ joint = Vec2.new(), base = Vec2.new(), group = 0, moving = false, stage = 0 }, Leg)
end

return Leg
