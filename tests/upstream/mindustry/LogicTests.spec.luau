--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/LogicTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: JUnit's parameterized cases are tables, each run in turn.

-- Upstream's tests of the logic language's text: string escapes, numbers, colors, sanitize and line endings, each under
-- its Java name.
local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local Colors = require("../../../src/core/arc/graphics/Colors")
local LAssembler = require("../../../src/core/logic/LAssembler")
local LExecutor = require("../../../src/core/logic/LExecutor")
local LStatement = require("../../../src/core/logic/LStatement")
local Vars = require("../../../src/core/Vars")

local SetI = LExecutor.SetI

-- @BeforeAll: ApplicationTests.launchApplication(). It runs when the spec loads.
Vars.init()
Vars.content:createBaseContent()
Vars.content:init()

-- Assembles and loads a small mlog program, mirroring the LogicBlock usage pattern.
local function load(code: string): LExecutor.LExecutor
	local exec = LExecutor.new()
	exec.privileged = true
	exec:load(LAssembler.assemble(code, true))
	return exec
end

-- Runs a single `set result <value>` line and returns the decoded value assigned to `from`.
local function setFromValue(code: string): any
	local exec = load(code)
	assert.truthy(#exec.instructions > 0, "expected at least one instruction to be parsed from: " .. code)
	assert.equal(getmetatable(exec.instructions[1]), SetI, "expected a set instruction from: " .. code)
	return exec.instructions[1].from.objval
end

type Case = { any }

local stringEscapeCases: { Case } = {
	{
		"plain string has no escapes",
		'set result "asdf"',
		"asdf",
	},
	{
		"\\n decodes to a real newline character",
		'set result "line1\\nline2"',
		"line1\nline2",
	},
	{
		'\\" decodes to a literal quote without ending the string',
		'set result "the entity said \\"hi\\""',
		'the entity said "hi"',
	},
	{
		"\\\\ decodes to a single literal backslash",
		'set result "a\\\\b"',
		"a\\b",
	},
	{
		"an escaped backslash immediately followed by a literal n must NOT collapse into a newline",
		'set result "a\\\\nb"',
		"a\\nb",
	},
	{
		"unrecognized escape sequences pass through as a literal backslash + character",
		'set result "tab\\ttab"',
		"tab\\ttab",
	},
	{
		'\\n, \\" and \\\\ combined in a single string',
		'set result "start\\nmid\\"quoted\\"\\\\end"',
		'start\nmid"quoted"\\end',
	},
	{
		"empty quoted string",
		'set result ""',
		"",
	},
	{
		"escaped backslash sitting right before the closing quote",
		'set result "end\\\\"',
		"end\\",
	},
	{
		"\\u0041 decodes to the corresponding unicode character",
		'set result "\\u0041"',
		"A",
	},
	{
		"\\uf8ff decodes to the corresponding unicode character",
		'set result "\\uf8ff\\uf8ff"',
		"",
	},
	{
		"\\u escapes combined with other escapes in one string",
		'set result "\\u0041\\n\\u0042\\\\end"',
		"A\nB\\end",
	},
}

local sanitizeCases: { Case } = {
	{ "a bare single quote character is invalid", '"', "invalid" },
	{ "a bare single semicolon is invalid", ";", "invalid" },
	{ "a bare single space is invalid", " ", "invalid" },
	{ "a single ordinary character passes through unchanged", "a", "a" },
	{ "empty input gets converted to null", "", "null" },
	{ "a plain already-quoted value is untouched", '"hello"', '"hello"' },
	{ "a unescaped quote at the end gets doubled", '"hello\\"', '"hello\\\\"' },
	{
		"a bare, unescaped quote embedded inside a quoted value gets escaped",
		'"a"b"',
		'"a\\"b"',
	},
	{
		"a literal backslash inside a quoted value gets escaped so it can't form an accidental escape",
		'"C:\\Users"',
		'"C:\\\\Users"',
	},
	{
		"a real embedded newline inside a quoted value is turned into the \\n escape sequence",
		'"line1\nline2"',
		'"line1\\nline2"',
	},
	{
		"bare quote + literal backslash + real newline combined inside one quoted value",
		'"a\\b"c\nd"',
		'"a\\\\b\\"c\\nd"',
	},
	{
		"unquoted values get semicolons/spaces/quotes replaced instead of escaped",
		'hello world;test"quote',
		"hello_worldstest'quote",
	},
	{ "a raw newline in an unquoted value gets neutralized like a space", "a\nb\nc", "a_b_c" },
	{ "a raw tab in an unquoted value gets neutralized like a space", "a\tb", "a_b" },
	{ "a raw '#' in an unquoted value gets neutralized so it can't start a comment", "a#b", "a_b" },
	{ "a lone newline character is invalid on its own, same as a lone space", "\n", "invalid" },
	{ "a lone tab character is invalid on its own, same as a lone space", "\t", "invalid" },
	{ "a lone '#' character is invalid on its own, same as a lone space", "#", "invalid" },
	{
		"a well-formed \\uXXXX escape inside a quoted value passes through untouched",
		'"\\u0041"',
		'"\\u0041"',
	},
	{
		"\\uXXXX combined with other escapes inside a quoted value",
		'"\\u0041\\n\\u0042\\\\end"',
		'"\\u0041\\n\\u0042\\\\end"',
	},
	{
		"a malformed \\u escape with too few digits still escapes the backslash instead of throwing",
		'"\\u12"',
		'"\\\\u12"',
	},
	{
		"a malformed \\u escape with non-hex digits still escapes the backslash instead of throwing",
		'"\\u12zz"',
		'"\\\\u12zz"',
	},
	{
		"a \\u escape truncated by the closing quote still escapes the backslash instead of throwing",
		'"a\\u123"',
		'"a\\\\u123"',
	},
}

local sanitizeRoundTripCases: { Case } = {
	{ "plain quoted value", '"hello"', "hello" },
	{ "bare embedded quote round-trips to a literal quote", '"a"b"', 'a"b' },
	{ "literal backslash round-trips to a single backslash", '"C:\\Users"', "C:\\Users" },
	{ "real embedded newline round-trips to a real newline", '"line1\nline2"', "line1\nline2" },
	{ "newline typed as escape turns into real backslash", '"a\\nb\\nc"', "a\nb\nc" },

	--check intentional escapes
	{
		"bare quote + backslash + newline combined round-trip correctly together",
		'"a\\b"c\nd"',
		'a\\b"c\nd',
	},
	{
		"typing \\n by hand in a single-line field decodes to a real newline, not literal backslash+n",
		'"a\\nb\\nc"',
		"a\nb\nc",
	},
	{
		'typing \\" by hand decodes to a literal embedded quote, not literal backslash+quote',
		'"say \\"hi\\""',
		'say "hi"',
	},
	--this case is a little unintuitive (two backslashes = one backslash, but so is one with nothing after it?)
	--I don't have any better ideas for handling this
	{
		"typing \\\\ by hand (two backslashes) decodes to a single literal backslash",
		'"a\\\\b"',
		"a\\b",
	},
	{
		"a lone backslash NOT forming a recognized escape still round-trips as itself, unaffected by the fix",
		'"C:\\Users"',
		"C:\\Users",
	},
	{
		"a trailing lone backslash right before the closing quote still round-trips as itself",
		'"end\\"',
		"end\\",
	},
}

local parseValCases: { Case } = {
	-- name, symbol, expected (Double => numeric, anything else => object)
	{ "parse null", "null", nil },

	--decimal
	{ "decimal: zero", "0", 0.0 },
	{ "decimal: positive integer", "42", 42.0 },
	{ "decimal: negative integer", "-42", -42.0 },
	{ "decimal: explicit plus sign", "+42", 42.0 },
	{ "decimal: fraction", "3.14", 3.14 },
	{ "decimal: negative fraction", "-3.14", -3.14 },
	{ "decimal: leading dot", ".5", 0.5 },
	{ "decimal: large integer", "123456789012", 123456789012.0 },
	{ "decimal: scientific", "1e3", 1000.0 },
	{ "decimal: scientific negative exponent", "1.5e-2", 0.015 },

	--hex
	{ "hex: zero", "0x0", 0.0 },
	{ "hex: uppercase digits", "0xFF", 255.0 },
	{ "hex: lowercase digits", "0xff", 255.0 },
	{ "hex: mixed case", "0xDeadBeef", 3735928559.0 },
	{ "hex: explicit plus", "+0xFF", 255.0 },
	{ "hex: negative", "-0xFF", -255.0 },
	{ "hex: many leading zeros aren't overflow", "0x0000000000000000000000FF", 255.0 },
	{ "hex: only zeros", "0x" .. string.rep("0", 100), 0.0 },
	{ "hex: Long.MAX_VALUE", "0x7FFFFFFFFFFFFFFF", 2 ^ 63 },
	{ "hex: Long.MIN_VALUE (0x8000...)", "0x8000000000000000", -2 ^ 63 },
	{ "hex: unsigned long max wraps to -1", "0xFFFFFFFFFFFFFFFF", -1.0 },
	{ "hex: unsigned long max - 1 wraps to -2", "0xFFFFFFFFFFFFFFFE", -2.0 },
	{ "hex: negated -1 wrap gives 1", "-0xFFFFFFFFFFFFFFFF", 1.0 },
	{ "hex: negative Long.MAX_VALUE", "-0x7FFFFFFFFFFFFFFF", -2 ^ 63 },

	--binary
	{ "bin: zero", "0b0", 0.0 },
	{ "bin: one", "0b1", 1.0 },
	{ "bin: ten", "0b1010", 10.0 },
	{ "bin: explicit plus", "+0b1010", 10.0 },
	{ "bin: negative", "-0b1010", -10.0 },
	{ "bin: many leading zeros aren't overflow", "0b" .. string.rep("0", 70) .. "1", 1.0 },
	{ "bin: 63 ones is Long.MAX_VALUE", "0b0" .. string.rep("1", 63), 2 ^ 63 },
	{ "bin: 1 followed by 63 zeros is Long.MIN_VALUE", "0b1" .. string.rep("0", 63), -2 ^ 63 },
	{ "bin: 64 ones wraps to -1", "0b" .. string.rep("1", 64), -1.0 },
}

local parseColorCases: { Case } = {
	{ "color: rgb white", "%ffffff", Color.toDoubleBitsInt(255, 255, 255, 255) },
	{ "color: rgba", "%ff000080", Color.toDoubleBitsInt(255, 0, 0, 128) },
	{ "color: named", "%[red]", (Colors.get("red") :: Color.Color):toDoubleBits() },
}

local invalidNumberCases: { string } = {
	--fail-fast: first char can't start a number
	"",
	"abc",
	"e10",
	"NaN",
	"Infinity",

	--prefix with no digits
	"0x",
	"0b",
	"+0x",
	"-0b",

	--invalid digits
	"0xG",
	"0x12G4",
	"0b2",
	"0b102",
	"0x-1",
	"0x1.5",

	--overflow: more than 64 significant bits
	"0x1" .. string.rep("0", 16), --17 hex digits
	"-0x1" .. string.rep("0", 16),
	"0x" .. string.rep("F", 17),
	"0b1" .. string.rep("0", 64), --65 binary digits
	"0b" .. string.rep("1", 65),

	--malformed colors
	"%fff",
	"%[nosuchcolor]",
}

local unterminatedStringCases: { Case } = {
	{
		"a trailing escaped quote is content, not a terminator, so the string is left unterminated",
		'set result "asd\\"',
	},
	{
		"a dangling backslash at the absolute end of input has nothing to escape",
		'set result "asd\\',
	},
	{
		"an escaped-quote-then-semicolon does not let the semicolon act as a statement separator inside the string",
		'set result "asd\\"; set bar 5',
	},
	{
		"a string missing its closing quote entirely",
		'set result "asd',
	},
	{
		"a string that never closes before the line ends, with trailing content after it",
		'set result "asd\nset bar 5',
	},
	{
		"a \\u escape with non-hex digits is rejected",
		'set result "\\u12zz"',
	},
	{
		"a \\u escape with non-hex digits is rejected",
		'set result "\\u1h23"',
	},
	{
		"a \\u escape with non-hex digits is rejected",
		'set result "\\uhh23"',
	},
	{
		"a \\u escape truncated by the closing quote is rejected",
		'set result "\\u12"',
	},
}

local tests: { [string]: () -> () } = {}

function tests.parsesStringEscapes()
	for _, case in stringEscapeCases do
		assert.equal(setFromValue(case[2]), case[3], case[1])
	end
end

function tests.plainNumberIsNotTreatedAsAString()
	local set = load("set result 5").instructions[1]
	assert.equal(set.from.isobj, false, "a bare number should not be stored as an object value")
	assert.equal(set.from.numval, 5)
end

function tests.sanitizesInput()
	for _, case in sanitizeCases do
		assert.equal(LStatement.sanitize(case[2]), case[3], case[1])
	end
end

function tests.sanitizedQuotedValuesRoundTripThroughTheParser()
	for _, case in sanitizeRoundTripCases do
		local sanitized = LStatement.sanitize(case[2])
		--sanity check: sanitize should have kept this as a quoted string value
		assert.truthy(string.match(sanitized, '^".*"$') ~= nil, "expected a quoted value, got: " .. sanitized)

		local decoded = setFromValue("set result " .. sanitized)
		assert.equal(decoded, case[3], case[1])

		--make sure read/write roundtrips it
		local statements = LAssembler.read("set result " .. sanitized .. "\n", true)
		assert.equal(LAssembler.write(statements), "set result " .. sanitized .. "\n", case[1])
	end
end

function tests.parseVarValues()
	for _, case in parseValCases do
		local symbol, expected = case[2], case[3]
		local v = LAssembler.new():var(symbol)
		if type(expected) == "number" then
			assert.equal(v.isobj, false, "should be numeric: " .. symbol)
			assert.near(v.numval, expected, 0.00001, case[1])
		else
			assert.truthy(v.isobj, case[1])
			assert.equal(v.objval, expected, case[1])
		end
	end
end

-- Colors are packed into the bits of a (tiny, denormal) double, so they need an exact comparison.
function tests.parseColorValues()
	for _, case in parseColorCases do
		local v = LAssembler.new():var(case[2])
		assert.equal(v.isobj, false, case[1])
		assert.equal(v.numval, case[3], case[1])
	end
end

-- Anything here must NOT be parsed as a number (i.e. it becomes a plain variable name).
function tests.parseInvalidNumbers()
	for _, symbol in invalidNumberCases do
		local v = LAssembler.new():var(symbol)
		assert.truthy(v.isobj, "should not parse as a number: " .. symbol)
		assert.equal(v.objval, nil, symbol)
	end
end

--unterminated / malformed string literals: these must fail loudly, never silently misparse
function tests.unterminatedStringsThrow()
	for _, case in unterminatedStringCases do
		assert.errors(function()
			load(case[2])
		end, "RuntimeException")
	end
end

function tests.varWithProperlyQuotedEmptyString()
	local v = LAssembler.new():var('""')
	assert.truthy(v.isobj)
	assert.equal(v.objval, "")
end

function tests.quoteInVariableNameThrows()
	--quotes mid-variable should not be allowed
	assert.errors(function()
		load('set result abc"def')
	end, "RuntimeException")
end

function tests.quoteAtEndOfVariableNameThrows()
	--ditto
	assert.errors(function()
		load('set result abcdef"')
	end, "RuntimeException")
end

function tests.crlfAfterUnquotedTokenDoesNotCorruptTheToken()
	local exec = load("set a bar\r\nset b bar\n")
	local first, second = exec.instructions[1], exec.instructions[2]
	assert.equal(
		first.from,
		second.from,
		"a CRLF-terminated reference to 'bar' must resolve to the same variable as an LF-terminated one"
	)
end

function tests.crlfAfterQuotedStringParsesCleanly()
	assert.equal(setFromValue('set result "bar"\r\n'), "bar")
end

function tests.loneCarriageReturnActsAsALineEnding()
	--old-style Mac ('\\r'-only) line endings are normalized the same way as CRLF.
	local exec = load("set result 1\rset result2 2\r")
	assert.equal(#exec.instructions, 2, "expected two separate statements, split on the lone '\\r'")
end

function tests.crlfLabelsResolveToTheSameJumpLocationAsLfLabels()
	load("loop:\r\njump loop always\r\n")
end

return tests
