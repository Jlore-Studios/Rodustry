--!strict
-- Rodustry: original file (GPL-3.0).
-- Core (src/core/arc/Core.luau): statics a host sets, null until then, as Java's start.
local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core")

return {
	["statics start null, but for the bundle, which is empty, and the executor"] = function()
		for _, name in { "app", "audio", "files", "assets", "gl", "gl20", "gl30", "nothing" } do
			assert.equal((Core :: any)[name], nil, name)
		end
		assert.equal(Core.bundle:has("anything"), false)
		assert.truthy(Core.executor ~= nil)
	end,
}
