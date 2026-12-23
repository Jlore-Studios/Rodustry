--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Items.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the items' values are data; load() starts the lists empty.

-- The base game's items. Upstream's load() constructs each with its values in code. Here load() has ContentData build
-- them from the content dump (./data/item.luau), which sets these fields, upstream's names (Items.copper), as it goes;
-- each is nil until load() runs. ContentData.finish sets their values once every type is loaded.
--
-- load() empties the item lists before it fills them. Java's statics would keep the last load's items too, which a game
-- never sees (it loads once); here a process can build a game more than once (each spec does), and a list must hold
-- this game's items.
--
-- A new Rules reads Items.copper from Rules.holders, which this module fills as it loads (Rules' header says why).
local ContentData = require("./ContentData")
local Rules = require("../game/Rules")
local Seq = require("../arc/struct/Seq")

local Items: { [string]: any } = {}

Rules.holders.Items = Items

Items.serpuloItems = Seq.new()
Items.erekirItems = Seq.new()
Items.erekirOnlyItems = Seq.new()

function Items.load()
	ContentData.load("item", "Items", Items)
	Items.serpuloItems:clear()
	Items.erekirItems:clear()
	Items.erekirOnlyItems:clear()

	Items.serpuloItems:addAll({
		Items.scrap,
		Items.copper,
		Items.lead,
		Items.graphite,
		Items.coal,
		Items.titanium,
		Items.thorium,
		Items.silicon,
		Items.plastanium,
		Items.phaseFabric,
		Items.surgeAlloy,
		Items.sporePod,
		Items.sand,
		Items.blastCompound,
		Items.pyratite,
		Items.metaglass,
	})

	Items.erekirItems:addAll({
		Items.graphite,
		Items.thorium,
		Items.silicon,
		Items.phaseFabric,
		Items.surgeAlloy,
		Items.sand,
		Items.beryllium,
		Items.tungsten,
		Items.oxide,
		Items.carbide,
		Items.fissileMatter,
		Items.dormantCyst,
	})

	Items.erekirOnlyItems:addAll(Items.erekirItems):removeAll(Items.serpuloItems)
end

return Items
