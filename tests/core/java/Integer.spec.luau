--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's int operators and Integer statics (src/core/java/Integer.luau) and Long.numberOfLeadingZeros, against the
-- results Java gave (data/upstream/vectors/integer.json, from tools/extract/Vectors.java).

local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local Integer = require("../../../src/core/java/Integer")
local Long = require("../../../src/core/java/Long")

local vectors = json.decode(fs.readFile("data/upstream/vectors/integer.json"))

-- f's error message, without the position error() puts before it.
local function message(f: () -> ()): string
	local ok, err = pcall(f)
	assert.equal(ok, false, "errors")
	return (string.gsub(tostring(err), "^[^:]*:%d+: ", ""))
end

return {
	["the operators and statics give Java's ints and strings"] = function()
		local failures, covered = calls.replay(Integer, vectors.integer)
		assert.equal(#failures, 0, calls.summary(failures))
		for _, name in
			{ "shl", "shr", "ushr", "band", "bor", "bxor", "bnot", "numberOfLeadingZeros", "compare", "toString" }
		do
			assert.truthy(covered[name], name)
		end
		assert.truthy(covered.toHexString and covered.parseInt and covered.valueOf and covered.MIN_VALUE)
	end,

	["Long.numberOfLeadingZeros counts across both halves"] = function()
		local failures, covered = calls.replay(Long, vectors.long)
		assert.equal(#failures, 0, calls.summary(failures))
		assert.truthy(covered.numberOfLeadingZeros)
	end,

	["parseInt errors with Java's NumberFormatException messages"] = function()
		assert.equal(
			message(function()
				Integer.parseInt("abc")
			end),
			'For input string: "abc"'
		)
		assert.equal(
			message(function()
				Integer.parseInt("zz", 16)
			end),
			'For input string: "zz" under radix 16'
		)
		assert.equal(
			message(function()
				Integer.parseInt("")
			end),
			'For input string: ""'
		)
		assert.equal(
			message(function()
				Integer.parseInt("-", 2)
			end),
			'For input string: "-" under radix 2'
		)
		assert.equal(
			message(function()
				Integer.parseInt("2147483648")
			end),
			'For input string: "2147483648"'
		)
		assert.equal(
			message(function()
				Integer.parseInt("10", 1)
			end),
			"radix 1 less than Character.MIN_RADIX"
		)
		assert.equal(
			message(function()
				Integer.valueOf("10", 37)
			end),
			"radix 37 greater than Character.MAX_RADIX"
		)
	end,

	["parseInt of 0 is 0, not -0"] = function()
		for _, text in { "0", "+0", "-0", "000" } do
			local n = Integer.parseInt(text)
			assert.equal(1 / n, math.huge, text)
		end
	end,
}
