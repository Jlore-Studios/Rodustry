--!strict
-- Rodustry: original file (GPL-3.0).
-- ArcRuntimeException (src/core/arc/util/ArcRuntimeException.luau): its three constructors, as Throwable stand-ins.
local assert = require("../../../assert")
local ArcRuntimeException = require("../../../../src/core/arc/util/ArcRuntimeException")
local Throwable = require("../../../../src/core/java/Throwable")

return {
	["each constructor sets the message and cause Java's does"] = function()
		local e = ArcRuntimeException.new("bad")
		assert.equal(e.className, "arc.util.ArcRuntimeException")
		assert.equal(e:getMessage(), "bad")
		assert.equal(e:getCause(), nil)
		assert.equal(e:toString(), "arc.util.ArcRuntimeException: bad")

		local cause = Throwable.new("java.io.IOException", "disk")
		local wrapped = ArcRuntimeException.new(cause)
		assert.equal(wrapped:getMessage(), "java.io.IOException: disk")
		assert.equal(wrapped:getCause(), cause)

		local both = ArcRuntimeException.new("loading", cause)
		assert.equal(both:getMessage(), "loading")
		assert.equal(both:getCause(), cause)
	end,
}
