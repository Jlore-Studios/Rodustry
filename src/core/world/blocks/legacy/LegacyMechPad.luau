--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/legacy/LegacyMechPad.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; no building.

-- The old mech pad (and, through SaveFileReader's renamed-content map,
-- every old ship pad), kept as a LegacyBlock so a save that holds one
-- still loads: the world removes it again (LegacyBlock.removeSelf).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LegacyMechPadBuild, upstream's inner class, comes
--     with the buildings, and with it its read, which takes the pad's
--     three saved floats only to discard them.
local LegacyBlock = require("./LegacyBlock")

local LegacyMechPad = setmetatable({}, LegacyBlock)
LegacyMechPad.__index = LegacyMechPad

export type LegacyMechPad = any

function LegacyMechPad.construct(self: LegacyMechPad, name: string)
	LegacyBlock.construct(self, name)
	self.update = true
	self.hasPower = true
end

function LegacyMechPad.new(name: string): LegacyMechPad
	local self = setmetatable({}, LegacyMechPad)
	LegacyMechPad.construct(self, name)
	return self
end

-- Whether x is a LegacyMechPad: its class, or a superclass of its class, is LegacyMechPad.
function LegacyMechPad.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LegacyMechPad then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LegacyMechPad
