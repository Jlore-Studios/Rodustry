--!strict
-- Rodustry: original file (GPL-3.0).
-- Core (src/core/arc/Core.luau): statics a host sets, null until then as Java's are, and the two that have a value from
-- the start.
local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core")

return {
	["statics start null, all but the bundle and the executor"] = function()
		for _, name in
			{
				"app",
				"graphics",
				"audio",
				"input",
				"files",
				"settings",
				"camera",
				"batch",
				"scene",
				"assets",
				"atlas",
				"gl",
				"gl20",
				"gl30",
				"nothing",
			}
		do
			assert.equal((Core :: any)[name], nil, name)
		end
		assert.equal(Core.bundle:get("absent"), "???absent???")
		assert.truthy(Core.executor)
	end,
}
