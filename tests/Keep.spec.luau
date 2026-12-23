--!strict
-- Rodustry: original file (GPL-3.0).
-- tests/keep.luau and tests/latest.luau, which keep a spec from leaving its state to the next one in the process.
local Blocks = require("../src/core/content/Blocks")
local Vars = require("../src/core/Vars")
local assert = require("./assert")
local keep = require("./keep")
local latest = require("./latest")

return {
	["keep puts back what a test changed, added and cleared, and passes its error on"] = function()
		local module: any = { changed = 1, cleared = 2 }
		local tests = keep({ module }, {
			passes = function()
				module.changed, module.cleared, module.added = 10, nil, 3
			end,
			fails = function()
				module.changed, module.added = 10, 3
				error("the test's own error", 0)
			end,
		})
		tests.passes()
		assert.equal(module, { changed = 1, cleared = 2 })
		assert.errors(tests.fails, "the test's own error")
		assert.equal(module, { changed = 1, cleared = 2 })
	end,

	["latest knows the loader whose content the static fields hold"] = keep({ Vars, Blocks }, {
		test = function()
			assert.equal(latest(nil), false)
			Vars.init()
			assert.equal(latest(Vars.content), false, "nothing loaded")
			Vars.content:createBaseContent()
			local first = Vars.content
			assert.equal(latest(first), true)
			Vars.init()
			Vars.content:createBaseContent()
			assert.equal(latest(first), false, "made again since")
			assert.equal(latest(Vars.content), true)
		end,
	}).test,
}
