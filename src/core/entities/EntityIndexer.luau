--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/EntityIndexer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a functional interface, so the module is a type.

-- Tells an entity its new index in a group. A functional interface is a Luau function (CLAUDE.md, rule 3):
-- indexer.change(entity, index) is indexer(entity, index).
export type EntityIndexer = (t: any, index: number) -> ()

local EntityIndexer = {}

return EntityIndexer
