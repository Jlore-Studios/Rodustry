--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Align (src/core/arc/util/Align.luau): its flags, tests and names for every combination of the five flags,
-- against Java's (the align list of data/upstream/vectors/util.json).

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Align = require("../../../../src/core/arc/util/Align")

local vectors = json.decode(fs.readFile("data/upstream/vectors/util.json"))

return {
	["the flags and their tests are Java's"] = function()
		local failures, covered = calls.replay(Align, vectors.align)
		assert.equal(#failures, 0, calls.summary(failures))
		for name in Align do
			assert.truthy(covered[name], name)
		end
	end,
}
