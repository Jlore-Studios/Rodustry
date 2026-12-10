--!strict
-- Rodustry: original file (GPL-3.0).
-- Colors (src/core/arc/graphics/Colors.luau) against Arc's, as one script (data/upstream/vectors/color.json's
-- "colors", from tools/extract/Vectors.java): the map's keys in Java's order (the lowercase names come in an
-- ObjectMap's hash order), every lookup, a put, and a reset, replayed in order against the shared map.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local colors = require("../../../colors")
local json = require("../../../../tools/json")
local Color = require("../../../../src/core/arc/graphics/Color")
local Colors = require("../../../../src/core/arc/graphics/Colors")

local vectors = json.decode(fs.readFile("data/upstream/vectors/color.json"))

local module = {
	keys = function(): string
		return Colors.getColors():orderedKeys():toString(",")
	end,
	get = Colors.get,
	put = Colors.put,
	reset = function(): any
		Colors.reset()
		return nil
	end,
}

return {
	["the map, its order and its lookups are Java's, through a put and a reset"] = function()
		Colors.reset()
		local failures, covered = calls.replay(module, vectors.colors, { types = colors.types })
		Colors.reset()
		assert.equal(#failures, 0, calls.summary(failures))
		for name in module do
			assert.truthy(covered[name], `the script calls {name}`)
		end
	end,

	["the map holds Color's own statics, and the names it overrides"] = function()
		assert.truthy(rawequal(Colors.get("BLUE"), Color.royal), "BLUE is royal")
		assert.truthy(rawequal(Colors.get("lightgrey"), Color.lightGray))
		assert.truthy(not rawequal(Colors.get("red"), Color.red), "RED is e55454")
		assert.equal(Colors.get("red"):toString(), "e55454ff")
		assert.equal(Colors.get("nope"), nil)
		assert.equal(Colors.getColors().size, 76, "38 names and their lowercase forms")
		assert.errors(function()
			(Colors.get :: any)(nil)
		end, "key cannot be null.")
	end,
}
