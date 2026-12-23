--!strict
-- Rodustry: original file (GPL-3.0).
-- The Throwable stand-in (src/core/java/Throwable.luau), against what JDK 21's Throwable and StackTraceElement write.
-- Strings' spec replays Java's own answers for Arc's error helpers through it; these are the stand-in's own rules.

local assert = require("../../assert")
local Throwable = require("../../../src/core/java/Throwable")

local StackTraceElement = Throwable.StackTraceElement

local function frame(cls: string, method: string, file: string?, line: number): Throwable.StackTraceElement
	return StackTraceElement.new(cls, method, file, line)
end

return {
	["a StackTraceElement writes its file and line, or why it has none"] = function()
		assert.equal(frame("a.B", "run", "B.java", 12):toString(), "a.B.run(B.java:12)")
		assert.equal(frame("a.B", "run", "B.java", 0):toString(), "a.B.run(B.java:0)")
		assert.equal(frame("a.B", "run", "B.java", -1):toString(), "a.B.run(B.java)")
		assert.equal(frame("a.B", "run", nil, 7):toString(), "a.B.run(Unknown Source)")
		assert.equal(frame("a.B", "run", "B.java", -2):toString(), "a.B.run(Native Method)")
		assert.equal(tostring(frame("C", "m", nil, -2)), "C.m(Native Method)")
		local f = frame("a.B", "run", "B.java", 12)
		assert.truthy(f:getClassName() == "a.B" and f:getMethodName() == "run" and f:getFileName() == "B.java")
		assert.truthy(f:getLineNumber() == 12 and not f:isNativeMethod())
	end,

	["StackTraceElements are equal when every field is"] = function()
		local f = frame("a.B", "run", "B.java", 12)
		assert.truthy(f:equals(frame("a.B", "run", "B.java", 12)))
		assert.truthy(not f:equals(frame("a.C", "run", "B.java", 12)))
		assert.truthy(not f:equals(frame("a.B", "go", "B.java", 12)))
		assert.truthy(not f:equals(frame("a.B", "run", nil, 12)))
		assert.truthy(not f:equals(frame("a.B", "run", "B.java", 13)))
		assert.truthy(
			not f:equals({ declaringClass = "a.B", methodName = "run", fileName = "B.java", lineNumber = 12 })
		)
		assert.truthy(not f:equals("a.B.run(B.java:12)"))
	end,

	["simpleName is the name past the package and any enclosing class"] = function()
		assert.equal(Throwable.simpleName("java.lang.RuntimeException"), "RuntimeException")
		assert.equal(Throwable.simpleName("Main"), "Main")
		assert.equal(Throwable.simpleName("a.Outer$Inner"), "Inner")
		assert.equal(Throwable.simpleName("a.Outer$1"), "", "anonymous")
		assert.equal(Throwable.simpleName("a.Outer$12Local"), "Local", "local")
	end,

	["toString, getMessage and getCause, as Java's are"] = function()
		local cause = Throwable.new("java.io.IOException", "io")
		local e = Throwable.new("java.io.UncheckedIOException", cause:toString(), cause)
		assert.equal(e:toString(), "java.io.UncheckedIOException: java.io.IOException: io")
		assert.equal(tostring(Throwable.new("java.lang.IllegalStateException")), "java.lang.IllegalStateException")
		assert.equal(Throwable.new("X", ""):toString(), "X: ")
		assert.truthy(rawequal(e:getCause(), cause) and cause:getCause() == nil)
		assert.truthy(e:getMessage() == "java.io.IOException: io" and e:getLocalizedMessage() == e:getMessage())
		assert.equal(#e:getStackTrace(), 0, "a new one has no frames")
	end,

	["getStackTrace and setStackTrace copy the array, as Java's clone it"] = function()
		local e = Throwable.new("X")
		local trace = { frame("a.B", "run", "B.java", 1) }
		e:setStackTrace(trace)
		table.insert(trace, frame("a.B", "go", "B.java", 2))
		assert.equal(#e:getStackTrace(), 1)
		local got = e:getStackTrace()
		table.remove(got)
		assert.equal(#e:getStackTrace(), 1)
	end,

	["printStackTrace writes each cause, cutting the frames it shares with the one before"] = function()
		local inner = Throwable.new("a.Inner", nil)
		inner:setStackTrace({ frame("a.C", "c", "C.java", 3), frame("a.M", "main", "M.java", 1) })
		local middle = Throwable.new("a.Middle", "m", inner)
		middle:setStackTrace({ frame("a.M", "main", "M.java", 1) })
		local outer = Throwable.new("a.Outer", "o", middle)
		outer:setStackTrace({ frame("a.B", "b", "B.java", 2), frame("a.M", "main", "M.java", 1) })
		assert.equal(
			outer:printStackTrace(),
			table.concat({
				"a.Outer: o",
				"\tat a.B.b(B.java:2)",
				"\tat a.M.main(M.java:1)",
				"Caused by: a.Middle: m",
				"\t... 1 more",
				"Caused by: a.Inner",
				"\tat a.C.c(C.java:3)",
				"\t... 1 more",
				"",
			}, "\n")
		)
		-- A cause with nothing in common, and one with every frame in common.
		local other = Throwable.new("a.Other", "x")
		other:setStackTrace({ frame("a.D", "d", "D.java", 4) })
		local same = Throwable.new("a.Same", "y", other)
		same:setStackTrace({ frame("a.D", "d", "D.java", 5), frame("a.D", "d", "D.java", 4) })
		assert.equal(
			same:printStackTrace(),
			"a.Same: y\n\tat a.D.d(D.java:5)\n\tat a.D.d(D.java:4)\nCaused by: a.Other: x\n\t... 1 more\n"
		)
		local bare = Throwable.new("a.Bare")
		assert.equal(bare:printStackTrace(), "a.Bare\n")
		local differ = Throwable.new("a.Top", nil, other)
		differ:setStackTrace({ frame("a.E", "e", "E.java", 4) })
		assert.equal(
			differ:printStackTrace(),
			"a.Top\n\tat a.E.e(E.java:4)\nCaused by: a.Other: x\n\tat a.D.d(D.java:4)\n"
		)
	end,

	["a cause seen before is marked, not printed again"] = function()
		local first = Throwable.new("a.First", "1")
		local second = Throwable.new("a.Second", "2", first)
		local third = Throwable.new("a.Third", "3", second)
		first.cause = third
		assert.equal(
			first:printStackTrace(),
			"a.First: 1\nCaused by: a.Third: 3\nCaused by: a.Second: 2\nCaused by: [CIRCULAR REFERENCE: a.First: 1]\n"
		)
		-- A loop below the top: each cause is marked as it prints.
		local a = Throwable.new("a.A", "a")
		local b = Throwable.new("a.B", "b", a)
		a.cause = b
		assert.equal(
			Throwable.new("a.Top", nil, a):printStackTrace(),
			"a.Top\nCaused by: a.A: a\nCaused by: a.B: b\nCaused by: [CIRCULAR REFERENCE: a.A: a]\n"
		)
	end,

	["of reads a raised string as Java's toString writes the exception, and wraps any other value"] = function()
		local t = Throwable.new("java.io.IOException", "x")
		assert.truthy(rawequal(Throwable.of(t), t))
		local eof = Throwable.of("EOFException")
		assert.equal(eof.className, "java.io.EOFException")
		assert.equal(eof.message, nil)
		local utf = Throwable.of("java.io.UTFDataFormatException: malformed: 3")
		assert.equal(utf.className, "java.io.UTFDataFormatException")
		assert.equal(utf.message, "malformed: 3")
		assert.equal(Throwable.of("StackOverflowError").className, "java.lang.StackOverflowError")
		for _, text in { "Point2: 1", "src/a:12: attempt to index nil", "no Exception", "" } do
			local other = Throwable.of(text)
			assert.equal(other.className, "java.lang.RuntimeException", text)
			assert.equal(other.message, text)
		end
	end,
}
