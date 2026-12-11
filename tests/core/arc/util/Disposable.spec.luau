--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Disposable (src/core/arc/util/Disposable.luau): its one default method.

local assert = require("../../../assert")
local Disposable = require("../../../../src/core/arc/util/Disposable")

return {
	["isDisposed is false unless a class says otherwise"] = function()
		assert.equal(Disposable.isDisposed({}), false)
	end,
}
