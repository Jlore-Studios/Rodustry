--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/legacy/LegacyCommandCenter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; no building.

-- The old command center, kept as a LegacyBlock so a save that holds one
-- still loads: the world removes it again (LegacyBlock.removeSelf). The
-- content one is size 2 (Blocks' initializer, the dump's value).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LegacyCommandBuild, upstream's inner class, comes
--     with the buildings, and with it its save pair, which writes one
--     zero byte (the old command) and reads it back to discard it.
local Building: any = require("../../../entities/Building")
local LegacyBlock = require("./LegacyBlock")

local LegacyCommandCenter = setmetatable({}, LegacyBlock)
LegacyCommandCenter.__index = LegacyCommandCenter

export type LegacyCommandCenter = any

function LegacyCommandCenter.construct(self: LegacyCommandCenter, name: string)
	LegacyBlock.construct(self, name)
	self.update = true
end

function LegacyCommandCenter.new(name: string): LegacyCommandCenter
	local self = setmetatable({}, LegacyCommandCenter)
	LegacyCommandCenter.construct(self, name)
	return self
end

-- Java's LegacyCommandCenter.LegacyCommandBuild.
local LegacyCommandBuild: any = setmetatable({}, Building)
LegacyCommandBuild.__index = LegacyCommandBuild
LegacyCommandCenter.LegacyCommandBuild = LegacyCommandBuild
LegacyCommandCenter.buildClass = LegacyCommandBuild

function LegacyCommandBuild.construct(self: any, block: any)
	Building.construct(self, block)
end

function LegacyCommandBuild.write(self: any, write: any)
	Building.write(self, write)
	write:b(0)
end

function LegacyCommandBuild.read(self: any, read: any, version: number)
	Building.read(self, read, version)
	read:b()
end

-- Whether x is a LegacyCommandCenter: its class, or a superclass of its class, is LegacyCommandCenter.
function LegacyCommandCenter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LegacyCommandCenter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LegacyCommandCenter
