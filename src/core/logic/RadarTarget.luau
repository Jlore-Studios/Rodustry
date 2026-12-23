--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/RadarTarget.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants, each with its function.

-- Which units a radar instruction looks at: func(team, other), the team being the radar's. all is values(), by ordinal.
-- Each reads the unit through its component's methods, which come with the units (M9).
local Team = require("../game/Team")

export type RadarTarget = { name: string, ordinal: number, func: (team: any, other: any) -> boolean }

local all: { RadarTarget } = {}
local RadarTarget: { [string]: any } = {}

local function add(name: string, func: (team: any, other: any) -> boolean)
	local target: RadarTarget = table.freeze({ name = name, ordinal = #all, func = func })
	table.insert(all, target)
	RadarTarget[name] = target
end

add("any", function(_team, _other)
	return true
end)
add("enemy", function(team, other)
	return team ~= other.team and other.team ~= Team.derelict
end)
add("ally", function(team, other)
	return team == other.team
end)
add("player", function(_team, other)
	return other:isPlayer()
end)
add("attacker", function(_pos, other)
	return other:canShoot()
end)
add("flying", function(_team, other)
	return other:isFlying()
end)
add("boss", function(_team, other)
	return other:isBoss()
end)
add("ground", function(_team, other)
	return other:isGrounded()
end)

RadarTarget.all = table.freeze(all)

return table.freeze(RadarTarget)
