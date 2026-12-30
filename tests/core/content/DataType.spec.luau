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

	["a large type's entries come in parts, with a rest after each, and have what most have alike"] = function()
		local asked = 0
		local function part(...: any): () -> () -> { any }
			local own = { ... }
			return function(): () -> { any }
				asked += 1
				return function(): { any }
					return own
				end
			end
		end
		local shared = { 1, 2 }
		local data = DataType(
			"planet",
			{
				{
					base = function(): { [string]: any }
						return { size = 1, solid = true, list = shared }
					end,
					parts = {
						part({ name = "a" }, { name = "b", size = 2 }),
						part({ name = "c", sectors = {}, ["$without"] = { "solid", "list" } }),
					},
				},
				{
					entry = 3,
					field = "sectors",
					base = function(): { [string]: any }
						return { threat = 0 }
					end,
					parts = { part({ id = 0 }), part({ id = 1, threat = 5 }) },
				},
			} :: { any }
		)
		assert.errors(function()
			return data.entries
		end, "planet isn't loaded")
		assert.equal(asked, 0)
		local seen = {}
		local function rest()
			table.insert(seen, asked)
		end
		data.load(rest)
		assert.equal(seen, { 1, 2, 3, 4 }, "a rest after each part")
		assert.equal(
			data.entries,
			{
				{ name = "a", size = 1, solid = true, list = shared },
				{ name = "b", size = 2, solid = true, list = shared },
				{ name = "c", size = 1, sectors = { { id = 0, threat = 0 }, { id = 1, threat = 5 } } },
			} :: any
		)
		data.load(rest)
		assert.equal(asked, 4, "they are there")
		data.release()
		data.load(rest)
		assert.equal(asked, 8)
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
