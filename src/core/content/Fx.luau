--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Fx.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: the effects are data, built as stand-ins.

-- The base game's visual effects. Upstream's static initializer constructs each; here ContentData builds them from the
-- content dump (./data/effect.luau) when this module loads, and sets these fields, upstream's names (Fx.none).
--
-- Partial (port/status.json): Effect isn't ported, so each is a stand-in (ContentData) that holds its values. Each
-- effect's renderer, the lambda that draws it, comes with the renderer.
local ContentData = require("./ContentData")

local Fx: { [string]: any } = {}

ContentData.loadEffects(Fx)

return Fx
