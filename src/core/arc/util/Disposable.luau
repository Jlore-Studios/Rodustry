--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Disposable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an interface: its type, and its default method for classes to copy.

-- Interface for disposable resources. A class that implements it defines dispose and copies isDisposed unless it
-- defines its own (CLAUDE.md, rule 3).
local Disposable = {}

export type Disposable = {
	-- Releases all resources of this object.
	dispose: (self: any) -> (),
	isDisposed: (self: any) -> boolean,
}

function Disposable.isDisposed(_self: any): boolean
	return false
end

return table.freeze(Disposable)
