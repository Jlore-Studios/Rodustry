--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weather/SolarFlare.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the constructor is construct() (Content's header).

-- A weather upstream marks TODO: a Weather and nothing more. The base content has none.
local Weather = require("../Weather")

local SolarFlare = setmetatable({}, Weather)
SolarFlare.__index = SolarFlare

export type SolarFlare = any

function SolarFlare.construct(self: SolarFlare, name: string)
	Weather.construct(self, name)
end

function SolarFlare.new(name: string): SolarFlare
	local self = setmetatable({}, SolarFlare)
	SolarFlare.construct(self, name)
	return self
end

function SolarFlare.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SolarFlare then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SolarFlare
