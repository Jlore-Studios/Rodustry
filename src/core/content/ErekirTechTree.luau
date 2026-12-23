--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/ErekirTechTree.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the tree's nodes are data; so is what rebalance does.

-- Erekir's research tree, which ContentData builds from the content dump as SerpuloTechTree's header says. Its nodes
-- share one map of cost multipliers, upstream's costMultipliers.
--
-- Upstream's load() first calls rebalance(), which takes a quarter off the damage of the bullets of Erekir's units and
-- turrets, each once. The dump holds the damage it leaves, so there is no rebalance here: it would take it off twice.
local ContentData = require("./ContentData")
local Planets = require("./Planets")
local TechTree = require("./TechTree")

local ErekirTechTree = {}

function ErekirTechTree.load()
	local root = ContentData.loadTree("erekir")
	TechTree.roots:add(root)
	Planets.erekir.techTree = root
end

return table.freeze(ErekirTechTree)
