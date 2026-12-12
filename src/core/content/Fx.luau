--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Fx.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: the effects are data, built as Effects.

-- The base game's visual effects. Upstream's static initializer constructs each; here ContentData builds them from the
-- content dump (./data/effect.luau) when this module loads, and sets these fields, upstream's names (Fx.none).
--
-- Partial (port/status.json): Effect's subclasses (MultiEffect, WrapEffect and the rest) aren't ported, so each of
-- their entries is an Effect holding its values. Each effect's renderer, the lambda that draws it, comes with the
-- renderer.
local ContentData = require("./ContentData")

local Fx: { [string]: any } = {}

local loaded = false

-- Builds every effect into Fx's fields. Runs on require, and ContentLoader.createBaseContent calls it where Fx's
-- class loads upstream: before StatusEffects.load, whose field initializers read Fx.none.
function Fx.load()
	if loaded then
		return
	end
	loaded = true
	ContentData.loadEffects(Fx)
end

Fx.load()

return Fx
