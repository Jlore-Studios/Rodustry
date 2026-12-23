--!strict
-- Rodustry: original file (GPL-3.0).
-- tests/requires.luau, which the runner looks for modules that require each other with, before it loads any.
local assert = require("./assert")
local requires = require("./requires")

return {
	["a require counts where it runs as the module loads"] = function()
		assert.equal(
			requires.topLevel([==[
local A = require("./A")
local B: any = (require :: any)("../B")
local C = require('@self/C') :: any
local D = {
	d = require("./D"),
}
if D then
	require("./E")
end
return require("./F")
]==]),
			{ "./A", "../B", "@self/C", "./D", "./E", "./F" }
		)
	end,

	["one inside a function, a type or a comment doesn't"] = function()
		assert.equal(
			requires.topLevel([==[
-- require("./comment")
--[[ require("./long")
require("./long")
]]
export type T = typeof(require("./T"))
local function f()
	if true then
		return require("./f")
	end
end
local g = lazy(function(): any
	return require("./g")
end)
local h = function() return require("./h") end
function M.i(self: any)
	local function j()
		return require("./j")
	end
end
local text = [[
require("./text")
]]
local requirements = need("./n")
local A = require("./A") -- require("./after")
]==]),
			{ "./A" }
		)
	end,

	["a path is taken from the module's folder, and an init's from its folder's parent"] = function()
		local files =
			{ ["src/a/B.luau"] = true, ["src/C.luau"] = true, ["src/d/init.luau"] = true, ["src/d/E.luau"] = true }
		local function resolve(from: string, path: string): string?
			return requires.resolve(from, path, function(file)
				return files[file] == true
			end)
		end
		assert.equal(resolve("src/a/X.luau", "./B"), "src/a/B.luau")
		assert.equal(resolve("src/a/X.luau", "../C"), "src/C.luau")
		assert.equal(resolve("src/a/X.luau", "../d"), "src/d/init.luau")
		assert.equal(resolve("src/d/init.luau", "./C"), "src/C.luau")
		assert.equal(resolve("src/d/init.luau", "@self/E"), "src/d/E.luau")
		assert.equal(resolve("src/a/X.luau", "@lune/fs"), nil)
		assert.equal(resolve("src/a/X.luau", "./None"), nil)
	end,

	["a cycle is named around, and one through a function is none"] = function()
		local sources = {
			["src/A.luau"] = 'local B = require("./B")',
			["src/B.luau"] = 'local D = require("./D")\nlocal C = require("./C")',
			["src/C.luau"] = 'local B = require("./B")',
			["src/D.luau"] = "",
		}
		assert.equal(requires.cycle(sources), { "src/B.luau", "src/C.luau", "src/B.luau" })
		sources["src/C.luau"] = 'local function b()\n\treturn require("./B")\nend'
		assert.equal(requires.cycle(sources), nil)
		sources["src/D.luau"] = 'return require("./D")'
		assert.equal(requires.cycle(sources), { "src/D.luau", "src/D.luau" })
	end,

	["nothing in src does"] = function()
		assert.equal(requires.cycle(requires.read("src")), nil)
	end,
}
