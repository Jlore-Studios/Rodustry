--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Blocks.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the blocks' values are data.

-- The base game's blocks. Upstream's load() constructs each with its values in code. Here load() has ContentData build
-- them from the content dump (./data/block.luau), which sets these fields, upstream's names (Blocks.air), as it goes;
-- each is nil until load() runs, and a block's constructor that reads one made before it (Floor's wall, Blocks.air)
-- finds it, as in Java. ContentData.finish sets their values once every type is loaded. A block whose class isn't
-- ported yet is a stand-in (ContentData).
local ContentData = require("./ContentData")

local Blocks: { [string]: any } = {}

function Blocks.load()
	ContentData.load("block", "Blocks", Blocks)
end

return Blocks
