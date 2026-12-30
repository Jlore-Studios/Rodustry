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

	["a large type's entries are in modules that a client loads in some milliseconds each, and are the dump's"] = function()
		local PARTS = "src/core/content/parts"
		local count = 0
		for _, file in fs.readDir(SOURCE) do
			local text = fs.readFile(`{SOURCE}/{file}`)
			local module, parts = lib.modules(file, text)
			assert.truthy(#module <= 110000, `{file}'s own module has {#module} characters`)
			for name, part in parts do
				count += 1
				assert.truthy(#part <= 110000, `{name} has {#part} characters`)
				local path = `{PARTS}/{name}.luau`
				assert.truthy(
					fs.isFile(path) and fs.readFile(path) == part,
					`{path} is stale: run lune run tools/content generate`
				)
			end
			local data = (require :: any)(`../{TARGET}/{string.gsub(file, "%.json$", "")}`)
			data.load(function() end)
			local entries = lib.decode(text).entries
			assert.equal(#data.entries, #entries)
			for i, entry in entries do
				-- Each module has a null of its own.
				local made = string.gsub(lib.write(data.entries[i], 0), '{ %["%$null"%] = true }', "NULL")
				assert.truthy(made == lib.write(entry, 0), `{file}: entry {i - 1} isn't the dump's`)
			end
			data.release()
		end
		assert.equal(#fs.readDir(PARTS), count, "a part no dump makes")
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
