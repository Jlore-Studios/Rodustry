--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/modules/BlockModule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: read(Reads) and read(Reads, boolean) are one method.

-- A class that represents compartmentalized tile entity state.
--
-- The translation: read(read) and read(read, legacy), overloads by arity, are one method, read(read, legacy?), legacy
-- nil when the caller passed one argument. Upstream's two call each other, so a subclass overrides one of them: here
-- it overrides read, and reads a nil legacy as false (ItemModule), or ignores legacy (upstream's PowerModule overrides
-- read(Reads)). A subclass that overrides neither recurses until the stack overflows, as Java's does.
local BlockModule = {}
BlockModule.__index = BlockModule

export type BlockModule = any

function BlockModule.write(_self: BlockModule, _write: any)
	error("BlockModule.write is abstract", 2)
end

function BlockModule.read(self: BlockModule, read: any, legacy: boolean?)
	if legacy ~= nil then
		-- read(read, legacy)
		self:read(read)
	else
		-- read(read)
		self:read(read, false)
	end
end

return BlockModule
