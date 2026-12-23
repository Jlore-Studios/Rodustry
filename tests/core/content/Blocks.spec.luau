--!strict
-- Rodustry: original file (GPL-3.0).
-- Blocks (src/core/content/Blocks.luau): load() builds the base game's blocks from the content dump onto the holder,
-- each with upstream's id and name. (Wiring Blocks.load into createBaseContent is a shared-file edit, still pending,
-- so the spec loads the holder itself.)

local assert = require("../../assert")
local Blocks = require("../../../src/core/content/Blocks")
local ContentType = require("../../../src/core/ctype/ContentType")
local Vars = require("../../../src/core/Vars")

return {
	["load puts every dumped holder field on Blocks, with its id and name"] = function()
		Vars.init()
		Blocks.load()
		local data = require("../../../src/core/content/data/block")
		local fields = 0
		for _, entry in data.entries do
			local field = entry["$field"]
			if field ~= nil then
				local name = string.match(field, "^Blocks%.(.+)$")
				local block = Blocks[name]
				assert.truthy(block ~= nil, field)
				assert.equal(block.name, entry.name, field)
				assert.equal(block.id, entry.id, field)
				assert.equal(block:getContentType(), ContentType.block, field)
				fields += 1
			end
		end
		local count = 0
		for key, _ in Blocks do
			if key ~= "load" then
				count += 1
			end
		end
		assert.equal(count, fields)
		assert.equal(Blocks.air.name, "air")
		assert.equal(Blocks.air.id, 0)
		-- load() alone leaves the blocks' fields unset: later specs get the whole content.
		Vars.init()
		Vars.content:createBaseContent()
	end,
}
