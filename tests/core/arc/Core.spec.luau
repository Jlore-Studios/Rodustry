--!strict
-- Rodustry: original file (GPL-3.0).
-- Core (src/core/arc/Core.luau): statics a host sets, null until then, and the ones that aren't ported.
local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core")

return {
	["statics start null, and an unported one errors"] = function()
		assert.equal(Core.audio, nil)
		assert.equal((Core :: any).nothing, nil)
		for _, name in { "app", "files", "assets", "bundle", "executor", "gl", "gl20", "gl30" } do
			assert.errors(function()
				local _ = (Core :: any)[name]
			end, "not yet ported", name)
		end
	end,
}
