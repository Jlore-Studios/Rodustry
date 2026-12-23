--!strict
-- Rodustry: original file (GPL-3.0).
-- What the lane's blocks hand ItemSelection to open their pickers: upstream's seven arguments, or five where the block
-- leaves the rows and columns to it. ItemSelection's own spec holds the table it builds to Java's.
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local ContentLoader = require("../../../../../src/core/core/ContentLoader")
local DirectionalUnloader = require("../../../../../src/core/world/blocks/distribution/DirectionalUnloader")
local DuctRouter = require("../../../../../src/core/world/blocks/distribution/DuctRouter")
local ItemSelection: any = require("../../../../../src/core/world/blocks/ItemSelection")
local ItemSource = require("../../../../../src/core/world/blocks/sandbox/ItemSource")
local LiquidSource = require("../../../../../src/core/world/blocks/sandbox/LiquidSource")
local Sorter = require("../../../../../src/core/world/blocks/distribution/Sorter")
local Unloader = require("../../../../../src/core/world/blocks/storage/Unloader")
local Vars: any = require("../../../../../src/core/Vars")

-- Each block, the field its picker shows, the content it picks from, and whether it passes its rows and columns.
local PICKERS: { { any } } = {
	{ "DirectionalUnloader", DirectionalUnloader, "unloadItem", "items", false },
	{ "DuctRouter", DuctRouter, "sortItem", "items", false },
	{ "Sorter", Sorter, "sortItem", "items", true },
	{ "ItemSource", ItemSource, "outputItem", "items", true },
	{ "LiquidSource", LiquidSource, "source", "liquids", true },
	{ "Unloader", Unloader, "sortItem", "items", true },
}

return keep({ Vars, ItemSelection }, {
	["each picker hands ItemSelection what Java's does"] = function()
		Vars.content = ContentLoader.new()
		for _, picker in PICKERS do
			local name, class, field, kind, counts = table.unpack(picker)
			local block = class.new(`picker-{name}`)
			block.selectionRows = 7
			block.selectionColumns = 3
			local building = block:newBuilding()
			building.block = block
			local configured: { any } = {}
			building.configure = function(_self: any, value: any)
				table.insert(configured, value)
			end
			local given: any = nil
			ItemSelection.buildTable = function(...: any)
				given = table.pack(...)
			end
			local into = {}
			building:buildConfiguration(into)
			assert.equal(given.n, if counts then 7 else 5, name)
			assert.truthy(rawequal(given[1], block), `{name}: the block`)
			assert.truthy(rawequal(given[2], into), `{name}: the table`)
			assert.truthy(rawequal(given[3], Vars.content[kind](Vars.content)), `{name}: the {kind}`)
			-- The current pick is read when asked for, not when the table is built.
			local picked = {}
			building[field] = picked
			assert.truthy(rawequal(given[4](), picked), `{name}: {field}`)
			building[field] = nil
			assert.equal(given[4](), nil, `{name}: nothing picked`)
			given[5](picked)
			assert.truthy(#configured == 1 and rawequal(configured[1], picked), `{name}: configure`)
			if counts then
				assert.equal({ given[6], given[7] }, { 7, 3 }, `{name}: rows, then columns`)
			end
		end
	end,
})
