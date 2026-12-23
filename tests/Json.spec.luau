--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/json.luau: the exact JSON decoder the tests and tools read Java's numbers with.

local serde = require("@lune/serde")
local assert = require("./assert")
local json = require("../tools/json")

return {
	["numbers are exact where serde's are not"] = function()
		-- Java's Double.toString of (nextLong() >>> 11) * 2^-53 for Rand(0)'s second long.
		local text = "[0.9108003665388011]"
		assert.equal(json.decode(text)[1], tonumber("0.9108003665388011"))
		assert.equal(string.format("%.17g", json.decode(text)[1]), "0.91080036653880114")
		-- The reason this decoder exists. If serde gets it right one day, this fails: switch back to serde then.
		assert.truthy(serde.decode("json", text)[1] ~= tonumber("0.9108003665388011"), "serde now rounds correctly")
	end,

	["it reads every kind of value"] = function()
		local v = json.decode(
			[[ {"a": [1, -2.5, 3e2, 1E-3], "b": {"c": true, "d": false, "e": null}, "s": "x\"\\\/\né😀"} ]]
		)
		assert.equal(v.a, { 1, -2.5, 300, 0.001 })
		assert.equal(v.b, { c = true, d = false })
		assert.equal(v.s, 'x"\\/\né😀')
		assert.equal(json.decode("[]"), {})
		assert.equal(json.decode("{}"), {})
	end,

	["it keeps the order of an object's keys for who asks"] = function()
		local order: { [any]: { string } } = {}
		local v = json.decode([[ {"z": {"b": 1, "a": 2, "c": 3}, "a": [{"y": 1, "x": 2}]} ]], { order = order })
		assert.equal(order[v], { "z", "a" })
		assert.equal(order[v.z], { "b", "a", "c" })
		assert.equal(order[v.a[1]], { "y", "x" })
	end,

	["it rejects what isn't JSON"] = function()
		for _, bad in { "[1,", "{'a': 1}", "[1] x", '"open', "[tru]", "{1: 2}" } do
			assert.errors(function()
				json.decode(bad)
			end, "json:", bad)
		end
	end,
}
