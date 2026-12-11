--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/StatusEffects.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: the effects are data, built as stand-ins.

-- The base game's status effects. Upstream's load() constructs each with its values in code. Here load() has
-- ContentData build them from the content dump (./data/status.luau), which sets these fields, upstream's names
-- (StatusEffects.none), as it goes; each is nil until load() runs.
--
-- Partial (port/status.json): StatusEffect isn't ported, so each is a stand-in (ContentData): it has its values and
-- does nothing. The lambdas upstream's load() gives some of them (affinities, opposites, init) come with StatusEffect.
local ContentData = require("./ContentData")

local StatusEffects: { [string]: any } = {}

function StatusEffects.load()
	ContentData.load("status", "StatusEffects", StatusEffects)
end

return StatusEffects
