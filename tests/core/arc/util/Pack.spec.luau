--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Pack (src/core/arc/util/Pack.luau): every method against Java's results (the pack list of
-- data/upstream/vectors/util.json, from tools/extract/Vectors.java), bytes, shorts and longs at their edges.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Pack = require("../../../../src/core/arc/util/Pack")

local vectors = json.decode(fs.readFile("data/upstream/vectors/util.json"))

-- bytes and shorts fill an array the caller gives; the replay gives a fresh one.
local module = setmetatable({
	bytes = function(i: number): { number }
		return Pack.bytes(i, {})
	end,
	shorts = function(hi: number, lo: number): { number }
		return Pack.shorts(hi, lo, {})
	end,
}, { __index = Pack })

return {
	["each method gives Java's result"] = function()
		local failures, covered = calls.replay(module :: any, vectors.pack)
		assert.equal(#failures, 0, calls.summary(failures))
		for name, value in Pack do
			if type(value) == "function" then
				assert.truthy(covered[name], name)
			end
		end
	end,

	["bytes and shorts fill the array they're given and return it"] = function()
		local out = { 9, 9, 9, 9, 9 }
		assert.equal(Pack.bytes(0x01020304, out), out)
		assert.equal(out, { 1, 2, 3, 4, 9 })
		local shorts = {}
		assert.equal(Pack.shorts(0x00010002, 0x00030004, shorts), shorts)
		assert.equal(shorts, { 1, 2, 3, 4 })
	end,
}
