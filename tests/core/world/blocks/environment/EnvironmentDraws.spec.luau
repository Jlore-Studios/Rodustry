--!strict
-- Rodustry: original file (GPL-3.0).
-- What the environment blocks load and draw, against Java (tests/productiondraws.luau, over upstream's own sprites):
-- every floor, overlay and wall over maps of patches, with their edges, autotiling, tiled squares and seeds.

local CacheLayer: any = require("../../../../../src/core/graphics/CacheLayer")
local Floor: any = require("../../../../../src/core/world/blocks/environment/Floor")
local draws = require("../../../../productiondraws")
local keep = require("../../../../keep")

local tests: { [string]: () -> () } = {
	["load() finds the regions Java's does"] = function()
		draws.with(draws.regions)
	end,
	["the icons are Java's"] = function()
		draws.with(draws.icons)
	end,
	["a vent makes its effect when Java's does"] = function()
		draws.with(function()
			draws.vents(Floor.UpdateRenderState.new)
		end)
	end,
	["the plans of what is painted draw as Java's do"] = function()
		draws.with(draws.plans)
	end,
}

for i, map in draws.java.maps do
	tests[`map {i} draws as Java's does`] = function()
		draws.with(function()
			draws.map(map, { water = CacheLayer.water, normal = CacheLayer.normal })
		end)
	end
end

return keep({}, tests)
