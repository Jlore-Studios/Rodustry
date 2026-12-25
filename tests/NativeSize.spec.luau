--!strict
-- Rodustry: original file (GPL-3.0).
-- How much native code the port asks a Roblox server for (bench/nativesize.luau): what lies past Roblox's limit is interpreted, and
-- nothing tells of it.
local assert = require("./assert")
local nativesize = require("../bench/nativesize")
local requires = require("./requires")

local PLAIN = [==[
--!strict
local function add(a: number, b: number): number
	local sum = 0
	for i = a, b do
		sum += i
	end
	return sum
end
local names = { a = 1, b = "two", c = { 1, 2, 3 } }
return { add = add, names = names, twice = function(x: number): number
	return add(x, x) * 0.5
end }
]==]

return {
	["all of src stays below the number in bench/nativesize"] = function()
		local megabytes, functions = nativesize.megabytes(requires.read("src"))
		assert.truthy(functions > 0, "some functions are native")
		if megabytes > nativesize.LIMIT then
			error(
				string.format(
					"%d functions ask for %.2f MB of native code, and %.2f is the most. Mark fewer, or choose anew: %s",
					functions,
					megabytes,
					nativesize.LIMIT,
					"lune run bench/native-choose"
				),
				0
			)
		end
	end,

	["what isn't marked costs nothing"] = function()
		local instructions, functions = nativesize.count(PLAIN)
		assert.equal(instructions, 0)
		assert.equal(functions, 0)
		assert.equal(nativesize.megabytes({ plain = PLAIN }), 0)
	end,

	["a marked function counts by itself, and a module with all of its own"] = function()
		local one = (string.gsub(PLAIN, "local function", "@native\nlocal function"))
		local instructions, functions = nativesize.count(one)
		assert.equal(functions, 1)
		assert.truthy(instructions > 5 and instructions < 30, `{instructions} instructions`)

		local all, every = nativesize.count("--!native\n" .. PLAIN)
		-- the module's own code runs once, so Luau leaves it out
		assert.equal(every, 2)
		assert.truthy(all > instructions, "two take more than one")

		local bytes = instructions * nativesize.PER_INSTRUCTION + nativesize.PER_MODULE
		assert.near(nativesize.megabytes({ one = one, plain = PLAIN }), bytes / 1e6, 1e-9)
	end,
}
