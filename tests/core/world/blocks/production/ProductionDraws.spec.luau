--!strict
-- Rodustry: original file (GPL-3.0).
-- What the drills, crafters, separators, heat blocks and incinerators draw, built and while being placed, against Java
-- (tests/productiondraws.luau, over upstream's own sprites).

local draws = require("../../../../productiondraws")
local keep = require("../../../../keep")

return keep({}, {
	["the buildings draw as Java's do"] = function()
		draws.with(draws.builds)
	end,
	["the crafters, separators and heat blocks draw as Java's do, by their drawers"] = function()
		draws.with(draws.crafters)
	end,
	["placing one draws and says what Java's does"] = function()
		draws.with(draws.places)
	end,
	["a crafter shows where its liquids come out"] = function()
		draws.with(draws.overlays)
	end,
})
