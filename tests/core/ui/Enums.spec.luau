--!strict
-- Rodustry: original file (GPL-3.0).
-- The ui lane's enums without behavior (src/core/input, src/core/ui): each has Java's constants, by name and ordinal
-- (data/upstream/vectors/uienums.json, from tools/extract/VectorsUi.java).

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local JavaEnum = require("../../../src/core/java/JavaEnum")

local vectors = json.decode(fs.readFile("data/upstream/vectors/uienums.json"))

local tests = {}
for path, names in vectors do
	tests[`{path} has Java's constants in Java's order`] = function()
		local values = JavaEnum.values((require :: any)(`../../../src/core/{path}`))
		assert.equal(#values, #names)
		for i, name in names do
			assert.equal(values[i].name, name)
		end
	end
end
return tests
