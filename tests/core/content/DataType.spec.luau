--!strict
-- Rodustry: original file (GPL-3.0).
-- The dump's entries, 16 MB of tables, are there while content is made of them, and gone after it (src/core/content/DataType.luau).
local assert = require("../../assert")
local heap = require("../../../tools/memory/heap")
local keep = require("../../keep")
local ContentData = require("../../../src/core/content/ContentData")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local DataType = require("../../../src/core/content/DataType")
local Vars = require("../../../src/core/Vars") :: any

local TYPES = { "block", "bullet", "effect", "item", "planet", "sector", "techtree", "unit" }

return keep({ Vars }, {
	["entries are made when they are asked for, and once until they are released"] = function()
		local made = 0
		local data = DataType("item", function()
			made += 1
			return { { name = "copper" } }
		end)
		assert.equal(data.type, "item")
		assert.equal(made, 0)
		local entries = data.entries
		assert.truthy(rawequal(data.entries, entries))
		assert.equal(made, 1)
		data.release()
		assert.truthy(not rawequal(data.entries, entries))
		assert.equal(data.entries, entries)
		assert.equal(made, 2)
	end,

	["nothing holds one once the content is made"] = function()
		local held: { [string]: any } = setmetatable({}, { __mode = "v" }) :: any
		for _, name in TYPES do
			-- the last one, which has a class and values of its own
			local entries = ContentData.entries(name)
			held[name], held[name .. "'s all"] = entries[#entries], entries
		end
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
		heap.collect()
		for name in held do
			assert.truthy(false, `{name} is still held`)
		end
		-- and it can be made again
		local before = Vars.content:blocks().size
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
		assert.equal(Vars.content:blocks().size, before)
	end,
})
