--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Scaling against Java's results, to the bit (data/upstream/vectors/scaling.json).

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Num = require("../../../../src/core/java/Num")
local Scaling = require("../../../../src/core/arc/util/Scaling")

local vectors = json.decode(fs.readFile("data/upstream/vectors/scaling.json"))

local scratch = buffer.create(4)
local function float(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local function bitsOf(x: number): number
	buffer.writef32(scratch, 0, x)
	return if x ~= x then 0x7fc00000 else buffer.readu32(scratch, 0)
end

return {
	["apply is Java's for every scaling"] = function()
		local failures = {}
		for _, case in vectors do
			local a = case.args
			local v = (Scaling[case.scaling] :: any):apply(float(a[1]), float(a[2]), float(a[3]), float(a[4]))
			for i, got in { v.x, v.y } do
				local want = float(case.out[i])
				if Num.f32(got) ~= got and got == got or bitsOf(got) ~= bitsOf(want) then
					table.insert(failures, `{case.scaling} {table.concat(a, " ")}: {i} is {got}, Java {want}`)
				end
			end
		end
		assert.none(failures, "sizes")
	end,

	["the constants are Java's, in order"] = function()
		local seen = {}
		for _, case in vectors do
			seen[case.ordinal + 1] = case.scaling
		end
		assert.equal(#Scaling.all, #seen)
		for i, scaling in Scaling.all do
			assert.equal(scaling.name, seen[i])
			assert.equal(scaling.ordinal, i - 1)
			assert.truthy(Scaling[scaling.name] == scaling)
		end
	end,
}
