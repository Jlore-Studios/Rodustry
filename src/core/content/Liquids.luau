--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Liquids.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the liquids' values are data, which ContentData builds.

-- The base game's liquids and gases. Upstream's load() constructs each with its values in code. Here load() has
-- ContentData build them from the content dump (./data/liquid.luau), which sets these fields, upstream's names
-- (Liquids.water), as it goes; each is nil until load() runs. ContentData.finish sets their values once every type is
-- loaded.
local ContentData = require("./ContentData")

local Liquids: { [string]: any } = {}

function Liquids.load()
	ContentData.load("liquid", "Liquids", Liquids)
end

return Liquids
