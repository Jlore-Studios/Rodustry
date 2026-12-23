--!strict
-- Rodustry: original file (GPL-3.0).
-- SerializationException (src/core/arc/util/serialization/SerializationException.luau): its constructors, its
-- message with and without a trace, addTrace and causedBy.

local assert = require("../../../../assert")
local Throwable = require("../../../../../src/core/java/Throwable")
local SerializationException = require("../../../../../src/core/arc/util/serialization/SerializationException")

return {
	["new takes nothing, a message, or a cause"] = function()
		local bare = SerializationException.new()
		assert.equal(bare.className, SerializationException.className)
		assert.equal(bare:getMessage(), nil)

		local said = SerializationException.new("broken")
		assert.equal(SerializationException.getMessage(said), "broken")

		local cause = Throwable.new("java.io.IOException", "gone")
		local wrapped = SerializationException.new(cause)
		-- Java's super("", cause), as the mod-json vectors show.
		assert.equal(wrapped:getMessage(), "")
		assert.equal(wrapped:getCause(), cause)
	end,

	["getMessage appends the trace after Serialization trace:"] = function()
		local ex = SerializationException.new("bad")
		assert.equal(SerializationException.getMessage(ex), "bad")
		SerializationException.addTrace(ex, "field (a.b.C)")
		SerializationException.addTrace(ex, "other (a.b.D)")
		assert.equal(SerializationException.getMessage(ex), "bad\nSerialization trace:\nfield (a.b.C)\nother (a.b.D)")
	end,

	["a missing message writes null before the trace, as Java's StringBuilder does"] = function()
		local ex = SerializationException.new()
		SerializationException.addTrace(ex, "here")
		assert.equal(SerializationException.getMessage(ex), "null\nSerialization trace:\nhere")
	end,

	["causedBy walks the cause chain by class name"] = function()
		local root = Throwable.new("java.io.IOException", "gone")
		local middle = Throwable.new("java.lang.RuntimeException", "wrap", root)
		local top = SerializationException.new("top", middle)
		assert.truthy(SerializationException.causedBy(top, "java.io.IOException"))
		assert.truthy(SerializationException.causedBy(top, "java.lang.RuntimeException"))
		assert.equal(SerializationException.causedBy(top, "java.lang.IllegalStateException"), false)
		assert.equal(SerializationException.causedBy(SerializationException.new("alone"), "x"), false)
	end,

	["addTrace errors on a missing info, as Java's IllegalArgumentException does"] = function()
		assert.errors(function()
			SerializationException.addTrace(SerializationException.new("x"), nil :: any)
		end, "IllegalArgumentException: info cannot be null.")
	end,
}
