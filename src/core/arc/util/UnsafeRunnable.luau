--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/UnsafeRunnable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface of one method, as a function type.

-- A runnable where anything might happen: a Luau function that may error, as any may.
local UnsafeRunnable = {}

export type UnsafeRunnable = () -> ()

return table.freeze(UnsafeRunnable)
