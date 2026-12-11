--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weather/MagneticStorm.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the constructor is construct() (Content's header).

-- A weather upstream marks TODO: a Weather and nothing more. The base content has none.
local Weather = require("../Weather")

local MagneticStorm = setmetatable({}, Weather)
MagneticStorm.__index = MagneticStorm

export type MagneticStorm = any

function MagneticStorm.construct(self: MagneticStorm, name: string)
	Weather.construct(self, name)
end

function MagneticStorm.new(name: string): MagneticStorm
	local self = setmetatable({}, MagneticStorm)
	MagneticStorm.construct(self, name)
	return self
end

function MagneticStorm.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MagneticStorm then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MagneticStorm
