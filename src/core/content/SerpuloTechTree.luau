--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/SerpuloTechTree.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the tree's nodes are data, which ContentData builds.

-- Serpulo's research tree. Upstream's load() builds it in code, a call of node inside its parent's. Here load() has
-- ContentData build the same nodes from the content dump (./data/techtree.luau), in the same order, and
-- ContentData.finish sets their values once every type is loaded. TechTree.spec builds the tree again with node and
-- nodeRoot, and the two are the same.
--
-- It is the first tree to load, so it empties TechTree.all and TechTree.roots: a process can build a game more than
-- once, which Java's doesn't.
local ContentData = require("./ContentData")
local Planets = require("./Planets")
local TechTree = require("./TechTree")

local SerpuloTechTree = {}

function SerpuloTechTree.load()
	TechTree.all:clear()
	TechTree.roots:clear()
	local root = ContentData.loadTree("serpulo")
	TechTree.roots:add(root)
	Planets.serpulo.techTree = root
end

return table.freeze(SerpuloTechTree)
