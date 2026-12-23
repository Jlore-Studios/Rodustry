--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Blocks.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the blocks' values are data; sorts has the turrets' choice of target.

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

-- Which unit a turret shoots first, where that isn't the closest: functions, which the dump can't tell apart. Upstream
-- sets each as it makes its block or its bullet. ContentLoader calls this once the values are set.
function Blocks.sorts()
	local Items = (require :: any)("./Items")
	local UnitSorts = (require :: any)("../entities/UnitSorts")

	Blocks.ripple.unitSort = UnitSorts.groupedField
	Blocks.foreshadow.unitSort = UnitSorts.strongest
	Blocks.lustre.unitSort = UnitSorts.strongest
	Blocks.scathe.unitSort = UnitSorts.strongest
	Blocks.malign.unitSort = UnitSorts.strongest

	local titan = Blocks.titan.ammoTypes
	titan:get(Items.thorium).unitSort = UnitSorts.groupedField
	titan:get(Items.carbide).unitSort = UnitSorts.strongest
	titan:get(Items.oxide).unitSort = UnitSorts.groupedField
end

return Blocks
