--!strict
-- Rodustry: original file (GPL-3.0).
-- Mathf (src/core/arc/math/Mathf.luau) against what Arc's Mathf answered (data/upstream/vectors/mathf.json, from
-- tools/extract/Vectors.java): its sine table and constants to the bit, and every function for floats, ints, longs,
-- the edges (NaN, the infinities, -0) included, to the bit as well.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local base64 = require("../../../base64")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Time = require("../../../../src/core/arc/util/Time")

local vectors = json.decode(fs.readFile("data/upstream/vectors/mathf.json"))

-- What the vectors don't call, and the spec that covers each instead.
local ELSEWHERE = {
	rand = "the Rand spec; Mathf's calls replay its sequence",
	sinTable = "the sine table test below",
	signs = "the arrays test below",
	zeroOne = "the arrays test below",
	booleans = "the arrays test below",
	arrive = "the test below, until Vec2 is ported",
	arrivePosition = "the test below, until Vec2 is ported",
}

return {
	["the sine table is Java's, float for float"] = function()
		local want = base64(vectors.sinTable)
		assert.equal(buffer.len(Mathf.sinTable), buffer.len(want), "the table's size in bytes")
		for i = 0, buffer.len(want) // 4 - 1 do
			local got, java = buffer.readu32(Mathf.sinTable, i * 4), buffer.readu32(want, i * 4)
			if got ~= java then
				error(`sinTable[{i}]: {string.format("%08x", got)}, Java {string.format("%08x", java)}`)
			end
		end
	end,

	["every function and constant gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(Mathf, vectors.calls, {
			["@time"] = function(delta: number, now: number)
				Time.delta = delta
				Time.time = now
			end,
			["@seed"] = function(seed: number)
				Mathf.rand:setSeed(seed)
			end,
		})
		Time.delta = 1
		Time.time = 0
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Mathf do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Mathf names the vectors never call")
	end,

	["the arrays keep Java's order"] = function()
		assert.equal(Mathf.signs, { -1, 1 })
		assert.equal(Mathf.zeroOne, { 0, 1 })
		assert.equal(Mathf.booleans, { true, false })
	end,

	["arrive errors until Vec2 is ported"] = function()
		assert.errors(function()
			Mathf.arrive(0, 0, 1, 1, {}, 1, 0, 1, 1)
		end, "Not yet ported")
		assert.errors(function()
			Mathf.arrivePosition({}, {}, {}, 1, 0, 1, 1)
		end, "Not yet ported")
	end,
}
