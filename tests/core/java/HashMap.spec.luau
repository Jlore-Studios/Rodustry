--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.HashMap: scripts of puts, removes and clears, with what each returns in Java and the order Java's keys
-- iterate in after every twentieth (data/upstream/vectors/hashmap.json, from tools/extract/VectorsArc.java).
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local HashMap = require("../../../src/core/java/HashMap")

local scripts = json.decode(fs.readFile("data/upstream/vectors/hashmap.json"))

return {
	["puts, removes and the order are Java's"] = function()
		local orders = 0
		for i, ops in scripts do
			local map = HashMap.new()
			for j, op in ops do
				local call, key, value, want, keys = op[1], op[2], op[3], op[4], op[5]
				local at = `script {i}, call {j}`
				assert.equal(map:containsKey(key), map:get(key) ~= nil, at)
				local got = nil
				if call == "put" then
					got = map:put(key, value)
				elseif call == "remove" then
					got = map:remove(key)
				elseif call == "clear" then
					map:clear()
				else
					got = map:get(key)
				end
				-- json.null, for Java's null
				assert.equal(got, if type(want) == "number" then want else nil, at)
				if keys ~= nil then
					assert.equal(map:keySet(), keys, at)
					assert.equal(map:size(), #keys, at)
					orders += 1
				end
			end
		end
		assert.truthy(orders > 300, "orders")
	end,

	["iterating gives each key and its value"] = function()
		local map = HashMap.new()
		map:put("one", 1)
		map:put("two", 2)
		local seen = {}
		for n, key, value in map do
			seen[n] = `{key}={value}`
		end
		table.sort(seen)
		assert.equal(seen, { "one=1", "two=2" })
	end,

	["a bucket Java makes a tree of errors"] = function()
		local map = HashMap.new()
		local pairs2 = { "Aa", "BB" }
		assert.errors(function()
			for i = 0, 15 do
				local key = ""
				for bit = 0, 3 do
					key ..= pairs2[bit32.extract(i, bit) + 1]
				end
				map:put(key, i)
			end
		end, "not yet ported")
	end,
}
