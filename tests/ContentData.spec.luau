--!strict
-- Rodustry: original file (GPL-3.0).
-- The content data modules (src/core/content/data, tools/content/lib.luau) are what the dump makes: each one is what
-- `lune run tools/content generate` would write from data/upstream/content/constructed, and the dump's floats read back
-- as Java's.

local fs = require("@lune/fs")
local assert = require("./assert")
local lib = require("../tools/content/lib")

local SOURCE = "data/upstream/content/constructed"
local TARGET = "src/core/content/data"

return {
	["each data module is what generate writes from the dump"] = function()
		local count = 0
		for _, file in fs.readDir(SOURCE) do
			local name = string.match(file, "^(.+)%.json$")
			if name then
				count += 1
				local path = `{TARGET}/{name}.luau`
				assert.truthy(fs.isFile(path), `{path} is missing: run lune run tools/content generate`)
				assert.truthy(
					fs.readFile(path) == lib.module(file, fs.readFile(`{SOURCE}/{file}`)),
					`{path} is stale: run lune run tools/content generate`
				)
			end
		end
		assert.equal(#fs.readDir(TARGET), count, "a data module no dump makes")
	end,

	["a float is the one Java's Float.toString wrote"] = function()
		assert.equal(lib.number("0.1"), 0.10000000149011612)
		assert.equal(lib.number("1.0E-5"), 9.999999747378752e-06)
		assert.equal(lib.number("3.4028235E38"), 3.4028234663852886e38)
		assert.equal(lib.number("7"), 7, "an int stays as it is")
		assert.equal(lib.number("16777217"), 16777217, "an int isn't rounded to a float")
		-- 0.100000001 rounds to 0.1's float, which Java writes as 0.1: no dump has this text.
		assert.errors(function()
			lib.number("0.100000001")
		end, "no float reads as 0.100000001")
	end,

	["a null in an array is kept, a null field and an asset are left out"] = function()
		local entry = lib.decode('{"a": null, "b": [1, null], "c": {"$asset": "arc.graphics.Texture"}, "d": 2.5}')
		assert.equal(lib.write(entry, 1), "{ b = { 1, NULL } :: { any }, d = 2.5 }")
	end,
}
