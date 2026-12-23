--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Strings (src/core/arc/util/Strings.luau). Arc's own test (tests/upstream/arc/StringsTest.spec.luau) checks a
-- few of its helpers, so: the calls Arc's Strings answered (data/upstream/vectors/strings.json, from
-- tools/extract/Vectors.java), held to Java's results bit for bit. "calls" are the parsers, on hand-picked text
-- (signs, the int and long limits, Unicode digits, each shape of number parseDouble takes or refuses) and random text
-- and numbers, through every overload. "helpers" are the rest, on hand-picked text (surrogate pairs and halves of
-- them, Unicode's cases and digits, every edge of each helper) and random text, numbers and bytes. Then what the calls
-- don't reach: ranges past the end and a radix of 0, where Java throws; deflate, whose bytes Zlib's spec checks; Java's
-- endless loops; and the capital sigma, whose words WordBreak's spec checks.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local colors = require("../../../colors")
local json = require("../../../../tools/json")
local Color = require("../../../../src/core/arc/graphics/Color")
local Colors = require("../../../../src/core/arc/graphics/Colors")
local Long = require("../../../../src/core/java/Long")
local Num = require("../../../../src/core/java/Num")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Strings = require("../../../../src/core/arc/util/Strings")
local Throwable = require("../../../../src/core/java/Throwable")
local Zlib = require("../../../../src/core/java/Zlib")

local vectors = json.decode(fs.readFile("data/upstream/vectors/strings.json"))

-- Java's null where an argument can't be nil (a nil would end the argument list): the replay's module turns it back.
local NULL = table.freeze({})

-- TypedCalls' Throwable: {class, message, trace: [[class, method, file, line]], cause}.
local function decodeThrowable(v: any): Throwable.Throwable?
	if v == nil then
		return nil
	end
	local e = Throwable.new(v.class, v.message, decodeThrowable(v.cause))
	local trace = {}
	for i, frame in v.trace do
		trace[i] = Throwable.StackTraceElement.new(frame[1], frame[2], frame[3], frame[4])
	end
	e:setStackTrace(trace)
	return e
end

-- One of format's arguments: a string, an int or a boolean as it is, or {null}, {float: bits}, {ints}, {color} or
-- {array}, an Object[] whose n counts its nils.
local decodeFormatArgs
local function decodeFormatArg(v: any): any
	if type(v) ~= "table" then
		return v
	elseif v.null then
		return nil
	elseif v.float then
		return calls.float(v.float)
	elseif v.ints then
		return v.ints
	elseif v.color then
		return colors.decode(v.color)
	end
	return decodeFormatArgs(v.array)
end
function decodeFormatArgs(list: { any }): { any }
	local out: { any } = { n = #list }
	for i, v in list do
		out[i] = decodeFormatArg(v)
	end
	return out
end

local function sameArray(got: any, want: { number }): boolean
	if type(got) ~= "table" or #got ~= #want then
		return false
	end
	for i, v in want do
		if not calls.same(got[i], v) then
			return false
		end
	end
	return true
end

local types: { [string]: calls.Type } = {
	-- A string, or {"null": true} for null.
	S = {
		decode = function(v: any): any
			return if type(v) == "table" then NULL else v
		end,
		check = function(results: { any }, want: any): (boolean, string)
			return results[1] == want, if want == nil then "null" else string.format("%q", want)
		end,
	},
	-- A byte[], as signed bytes.
	L = {
		decode = function(v: any): any
			return v
		end,
		check = function(results: { any }, want: any): (boolean, string)
			return sameArray(results[1], want), `\{{table.concat(want, ", ")}\}`
		end,
	},
	-- An int[], or null.
	K = {
		decode = function(v: any): any
			return v
		end,
		check = function(results: { any }, want: any): (boolean, string)
			if want == nil then
				return results[1] == nil, "null"
			end
			return sameArray(results[1], want), `\{{table.concat(want, ", ")}\}`
		end,
	},
	H = { decode = decodeThrowable },
	q = {
		decode = function(v: any): any
			return Seq.with(table.unpack(v))
		end,
	},
	g = { decode = decodeFormatArgs },
	Y = colors.types.Y,
}

-- Strings, with NULL arguments made nil again, and the calls the vectors name for what Java returns: count and
-- replace's char overloads (an int argument) are countChar and replaceChar, getFinalCause and getCauses are written
-- as Java wrote them, and getStackTraceCircular is two causes of each other.
local helpers: { [string]: any } = {}
for name, value in Strings :: any do
	helpers[name] = if type(value) == "function"
		then function(...)
			local args = table.pack(...)
			for i = 1, args.n do
				if args[i] == NULL then
					args[i] = nil
				end
			end
			return value(table.unpack(args, 1, args.n))
		end
		else value
end
function helpers.count(s: string, x: any): number
	return if type(x) == "number" then Strings.countChar(s, x) else Strings.count(s, x)
end
function helpers.replace(builder: string, find: any, replace: string): string
	return if type(find) == "number"
		then Strings.replaceChar(builder, find, replace)
		else Strings.replace(builder, find, replace)
end
function helpers.getFinalCause(e: Throwable.Throwable): string
	return Strings.getFinalCause(e):toString()
end
function helpers.getCauses(e: Throwable.Throwable): string
	return Strings.getCauses(e):toString("|")
end
function helpers.getStackTraceCircular(): string
	local StackTraceElement = Throwable.StackTraceElement
	local first = Throwable.new("java.lang.RuntimeException", "first")
	local second = Throwable.new("java.lang.IllegalStateException", "second", first)
	first.cause = second
	first:setStackTrace({
		StackTraceElement.new("arc.util.Foo", "run", "Foo.java", 12),
		StackTraceElement.new("Main", "main", "Main.java", 3),
	})
	second:setStackTrace({
		StackTraceElement.new("mindustry.core.Logic", "update", "Logic.java", -1),
		StackTraceElement.new("Main", "main", "Main.java", 3),
	})
	return Strings.getStackTrace(first)
end

-- Covered by calls under another name, or by the tests below.
local ELSEWHERE = {
	countChar = "count's calls with a char",
	replaceChar = "replace's calls with a char",
	deflate = "the deflate test below",
}

return {
	["strings.json: every parser call, as Arc's Strings answered it"] = function()
		local failures, covered = calls.replay(Strings, vectors.calls)
		assert.truthy(#failures == 0, calls.summary(failures))
		for _, fn in
			{
				"parseInt",
				"parseLong",
				"parseDouble",
				"parseFloat",
				"canParseInt",
				"canParsePositiveInt",
				"canParseFloat",
				"canParsePositiveFloat",
			}
		do
			assert.truthy(covered[fn], `the calls cover {fn}`)
		end
	end,

	["strings.json: every helper call, as Arc's Strings answered it"] = function()
		local failures, covered = calls.replay(helpers, vectors.helpers, { types = types })
		assert.truthy(#failures == 0, calls.summary(failures))
		local _, parsers = calls.replay(Strings, vectors.calls)
		for name, value in Strings :: any do
			if type(value) == "function" or type(value) == "string" then
				assert.truthy(covered[name] or parsers[name] or ELSEWHERE[name], `the calls cover {name}`)
			end
		end
	end,

	["deflate writes a zlib stream undeflate reads back, '?' for a surrogate that isn't half of a pair"] = function()
		for _, text in { "", "a", "été 日本 😀", string.rep("abc", 500), "x" .. utf8.char(0x10ffff) } do
			local bytes = Strings.deflate(text)
			assert.equal(bytes[1], 120, "a zlib header")
			for _, b in bytes do
				assert.truthy(b >= -128 and b <= 127 and b == math.floor(b), "signed bytes")
			end
			assert.equal(Strings.undeflate(bytes), text)
		end
		assert.equal(Strings.undeflate(Strings.deflate(Strings.truncate("😀x", 1) .. "y")), "?y")
	end,

	["a surrogate half Strings cuts reads back as that unit, and joins its other half into one char"] = function()
		local high = Strings.truncate("😀x", 1)
		assert.equal(high, utf8.char(0xd83d), "WTF-8")
		assert.equal(Strings.levenshtein(high, "😀"), 1)
		assert.equal(Strings.countChar(high .. "😀", 0xd83d), 2)
		assert.equal(Strings.replaceChar(high .. "x", string.byte("x"), utf8.char(0xde00)), "😀")
		assert.equal(Strings.truncate("😀😀", 1, utf8.char(0xde00)), "😀")
		assert.equal(
			Strings.replace("ab", "b", utf8.char(0xde00)),
			"a" .. utf8.char(0xde00),
			"a low half alone stays one"
		)
		assert.equal(Strings.stripGlyphs(utf8.char(0xd83d, 0xe000, 0xde00)), "😀")
	end,

	["UTF-8 reads as Java's chars, beside a surrogate half too, and bytes that aren't UTF-8 as one char each"] = function()
		local function length(text: string): number
			return Strings.levenshtein(text, "")
		end
		-- A high half no char below has, so it pairs with none: WTF-8, which utf8.codes refuses.
		local half = utf8.char(0xd9aa)
		for _, cp in { 0x41, 0x7f, 0x80, 0xe9, 0x7ff, 0x800, 0xffff, 0x10000, 0x1f600, 0x10ffff } do
			local units = if cp >= 0x10000 then 2 else 1
			for _, text in { utf8.char(cp), utf8.char(cp) .. half, half .. utf8.char(cp) } do
				assert.equal(length(text), units + (if text == utf8.char(cp) then 0 else 1), `U+{cp}`)
				assert.equal(Strings.replaceChar(text, 0xd9aa, ""), utf8.char(cp), `U+{cp}, each char read back`)
			end
		end
		local malformed = {
			{ 0x80 },
			{ 0xc1, 0xbf },
			{ 0xc2 },
			{ 0xc2, 0x41 },
			{ 0xc2, 0xc0 },
			{ 0xc4, 0x7f },
			{ 0xe0, 0x9f, 0xbf },
			{ 0xe2, 0x82 },
			{ 0xf0, 0x8f, 0xbf, 0xbf },
			{ 0xf4, 0x90, 0x80, 0x80 },
			{ 0xf5, 0x80, 0x80, 0x80 },
			{ 0xff },
		}
		for _, bytes in malformed do
			local shown = table.concat(bytes, " ")
			for _, text in { "é" .. string.char(table.unpack(bytes)), half .. string.char(table.unpack(bytes)) } do
				-- é's bytes and the half's are chars of their own then too.
				local before = if string.sub(text, 1, 2) == "é" then 2 else 3
				assert.equal(length(text), before + #bytes, `{shown}: a char a byte`)
				assert.equal(Strings.countChar(text, bytes[1]), 1, shown)
			end
		end
	end,

	["a surrogate pair is a high half then a low one; Java's bytes write any other half as '?'"] = function()
		local function wtf(units: { number }): string
			local parts = {}
			for i, unit in units do
				parts[i] = utf8.char(unit)
			end
			return table.concat(parts)
		end
		local c = utf8.char
		-- The units, then the string Strings writes them as, then what Java's getBytes(UTF_8) leaves of them.
		local cases = {
			{ { 0xd7ff, 0xdc00 }, nil, c(0xd7ff) .. "?" },
			{ { 0xd7ff, 0xd9aa }, nil, c(0xd7ff) .. "?" },
			{ { 0xd800, 0xdbff }, nil, "??" },
			{ { 0xd800, 0xdc00 }, c(0x10000), c(0x10000) },
			{ { 0xdbff, 0xdfff }, c(0x10ffff), c(0x10ffff) },
			{ { 0xdbff, 0xe000 }, nil, "?" .. c(0xe000) },
			{ { 0xdc00, 0xdc00 }, nil, "??" },
			{ { 0xe000, 0xdc00 }, nil, c(0xe000) .. "?" },
			{ { 0xd800, 0xdc00, 0xdc00 }, c(0x10000) .. c(0xdc00), c(0x10000) .. "?" },
		}
		for _, case in cases do
			local text = wtf(case[1])
			local shown = string.format(string.rep("%x ", #case[1]), table.unpack(case[1]))
			assert.equal(Strings.replaceChar(text .. "x", 0x78, ""), case[2] or text, shown)
			assert.equal(Strings.undeflate(Strings.deflate(text)), case[3], `{shown}: Java's bytes`)
		end
	end,

	["lowercasing joins a pair into its code point and splits it back, and leaves halves that aren't one"] = function()
		local c = utf8.char
		local function third(text: string): number
			-- One string starts the other, so a third of the distance: of the empty string, its length in chars.
			return Strings.biasedLevenshtein(text, "")
		end
		assert.equal(Strings.matches("𐐨", "𐐀"), true, "Deseret's U+10400 lowercases to U+10428")
		assert.equal(Strings.biasedLevenshtein("𐐀", "𐐨"), 0)
		assert.equal(Strings.matches("𐐨", c(0xd800) .. c(0xe000)), false, "U+E000 is no low half")
		assert.equal(third(c(0xd7ff) .. c(0xdf21)), Num.f32(2 / 3), "U+D7FF is no high half")
		assert.equal(third(c(0xd800) .. c(0xdbff)), Num.f32(2 / 3), "U+DBFF is no low half")
		assert.equal(third(c(0xffff)), Num.f32(1 / 3), "U+FFFF is one char")
		assert.equal(third("𐀀"), Num.f32(2 / 3), "U+10000 is two")
		assert.equal(Strings.matches(c(0xdbff), c(0x10fc00)), true, "U+10FC00's high half is U+DBFF")
		assert.equal(Strings.matches(c(0xd800), "𐀀"), true, "a half finds its pair's")
	end,

	["sha256 writes bytes from 128 up as negative, and 127 as itself"] = function()
		-- Python's hashlib.sha256(b"abc32").
		local hex = "19cbd2208046d6b1d22fb1393b7f618a53bb91bdb279e0b81def1285322f74e3"
		local want = {}
		for i = 1, #hex, 2 do
			local byte = tonumber(string.sub(hex, i, i + 1), 16) :: number
			table.insert(want, if byte > 127 then byte - 256 else byte)
		end
		assert.equal(Strings.sha256("abc32"), want)
	end,

	["stripColors: a [] tag goes, and a hex tag only with 1 to 8 hex digits"] = function()
		assert.equal(Strings.stripColors("a[]b"), "ab")
		assert.equal(Strings.stripColors("[#09afAF]x"), "x")
		for _, ch in { "/", ":", "`", "@", "G", "g", "z" } do
			local text = `[#{ch}0]x`
			assert.equal(Strings.stripColors(text), text, ch)
		end
		assert.equal(Strings.stripColors("[#zz]x"), "[#zz]x")
	end,

	["neatError skips a frame whose class has MethodAccessor anywhere in its name"] = function()
		local StackTraceElement = Throwable.StackTraceElement
		local e = Throwable.new("java.lang.RuntimeException", "boom")
		e:setStackTrace({
			StackTraceElement.new("MethodAccessor", "invoke", nil, 1),
			StackTraceElement.new("a.NativeMethodAccessorImpl", "invoke0", nil, 2),
			StackTraceElement.new("a.b.Main", "run", "Main.java", 5),
		})
		assert.equal(Strings.neatError(e), "> Runtime: 'boom'\nMain.run: 5\n")
	end,

	["an empty find or substring, which Java loops on forever, errors"] = function()
		assert.errors(function()
			Strings.count("abc", "")
		end, "empty substring")
		assert.errors(function()
			Strings.replace("abc", "", "x")
		end, "empty find")
		assert.equal(Strings.replace("", "a", "b"), "")
	end,

	["matches and biasedLevenshtein lowercase a capital sigma by its place in a word"] = function()
		assert.equal(Strings.matches("σ", "Xσ"), true)
		assert.equal(Strings.matches("οδός", "ΟΔΌΣ"), true)
		assert.equal(Strings.matches("οδόσ", "ΟΔΌΣ"), false)
		assert.equal(Strings.matches("σα", "ΟΣΑ"), true)
		assert.equal(Strings.biasedLevenshtein("ΟΣ", "ος"), Strings.biasedLevenshtein("ος", "ος"))
		assert.equal(Strings.camelToKebab("ΑΣ"), "α-σ", "Character's case of one char knows no word")
	end,

	["format: arrays and Seqs as Java writes them, an array inside itself as [...], and nils counted by n"] = function()
		local selfish: { any } = {}
		selfish[1] = selfish
		assert.equal(Strings.format("@", { selfish }), "[[...]]")
		assert.equal(Strings.format("@ @ @", table.pack(nil, 2, nil)), "null 2 null")
		assert.equal(Strings.format("@", { Seq.with("a", "b") }), "[a, b]")
		assert.equal(Strings.format("@@"), "@@")
		assert.equal(Strings.format("@", {}), "@")
	end,

	["join takes a Seq or an array, writes a nil as null, and throws for nothing to join and a separator"] = function()
		assert.equal(Strings.join(", ", Seq.with("a", "b")), "a, b")
		assert.equal(Strings.join("-", table.pack("a", nil)), "a-null")
		assert.equal(Strings.join("", {}), "")
		assert.errors(function()
			Strings.join("ab", {})
		end, "StringIndexOutOfBoundsException")
	end,

	["sanitizeVersion takes only digits between the dots, so a sign parseInt would take fails it"] = function()
		assert.equal(Strings.sanitizeVersion("1.-2"), nil)
		assert.equal(Strings.sanitizeVersion("1.+2"), nil)
		assert.equal(Strings.sanitizeVersion("v 1.2.3.4 "), { 1, 2, 3, 4 })
	end,

	["parseColor gives the named color itself, and the one-argument form a new blank Color each time it fails"] = function()
		assert.truthy(rawequal(Strings.parseColor("red"), Colors.get("red")))
		local a, b = Strings.parseColor("nope"), Strings.parseColor("nope")
		assert.truthy(not rawequal(a, b) and a:equals(Color.new(0, 0, 0, 0)))
		local fallback = Color.new(1, 1, 1, 1)
		assert.truthy(rawequal(Strings.parseColor("nope", fallback), fallback))
	end,

	["undeflate ends a sequence at a byte below 0x80, as Java's decoder does, past its second byte too"] = function()
		local function undeflateRaw(raw: string): string
			local deflated = Zlib.deflate(buffer.fromstring(raw))
			local bytes = {}
			for i = 0, buffer.len(deflated) - 1 do
				bytes[i + 1] = buffer.readi8(deflated, i)
			end
			return Strings.undeflate(bytes)
		end
		local replacement = utf8.char(0xfffd)
		-- The longest start of a sequence is one U+FFFD; the byte that stopped it reads as itself.
		assert.equal(undeflateRaw(string.char(0xe2, 0x82, 0x7f)), replacement .. "\127")
		assert.equal(undeflateRaw(string.char(0xf0, 0x90, 0x80, 0x7f)), replacement .. "\127")
		assert.equal(undeflateRaw(string.char(0xc3, 0x7f)), replacement .. "\127")
	end,

	["parseDouble gives the default for a sign, a dot or a suffix alone"] = function()
		for _, text in { "-", "+", ".", "f", "-.", "+f", "-F" } do
			assert.equal(Strings.parseDouble(text, 7), 7, text)
		end
	end,

	["undeflate errors on what isn't zlib, and on a stream that stops short"] = function()
		assert.errors(function()
			Strings.undeflate({ 1, 2, 3 })
		end)
		local bytes = Strings.deflate("hello there")
		table.remove(bytes)
		table.remove(bytes)
		assert.errors(function()
			Strings.undeflate(bytes)
		end)
	end,

	["the errors Java throws: fixed's decimal places, animated's length of 0, truncate's negative length"] = function()
		assert.errors(function()
			Strings.fixed(1, 9)
		end, "IllegalArgumentException: Unsupported number of decimal places: 9")
		assert.errors(function()
			Strings.fixedBuilder(1, -1)
		end, "Unsupported number of decimal places: -1")
		assert.errors(function()
			Strings.animated(5, 0, 1, ".")
		end, "/ by zero")
		assert.errors(function()
			Strings.truncate("abc", -1, "...")
		end, "StringIndexOutOfBoundsException: begin 0, end -1, length 3")
		assert.equal(Strings.truncate("abc", -1 + 4), "abc", "not cut, nothing checked")
	end,

	["a range past the end throws, as Java's charAt does; an empty one returns the default first"] = function()
		assert.errors(function()
			Strings.parseInt("12", 10, 5, 1, 3)
		end, "StringIndexOutOfBoundsException: Index 2 out of bounds for length 2")
		assert.equal(Strings.parseInt("12", 10, 5, 3, 3), 5, "no char read")
		assert.equal(Strings.parseInt("12", 10, 5, 0, 1), 1)
		assert.errors(function()
			Strings.parseLong("9", 10, 0, 2, 0, 0)
		end, "StringIndexOutOfBoundsException")
	end,

	["parseLong divides by the radix before reading a digit, so a radix of 0 throws"] = function()
		assert.errors(function()
			Strings.parseLong("12", 0, 0, 7)
		end, "/ by zero")
		local hi, lo = Strings.parseLong("", 0, 0, 7)
		assert.truthy(hi == 0 and lo == 7, "empty text returns the default before the division")
		hi, lo = Strings.parseLong(" 1", 0, 0, 7)
		assert.truthy(hi == 0 and lo == 7, "and so does a first char below '0' that is no sign")
		assert.errors(function()
			Strings.parseLong("x", 0, 0, 7)
		end, "/ by zero", "x is above '0', so Java divides first")
	end,

	["longs keep all 64 bits; ints never come back as -0"] = function()
		assert.equal(Long.toHex(Strings.parseLong("-9223372036854775808", 0, 0)), "8000000000000000")
		assert.equal(Long.toHex(Strings.parseLong("9007199254740993", 0, 0)), "0020000000000001", "2^53 + 1")
		assert.equal(Long.toHex(Strings.parseLong("9223372036854775808", 0, 5)), "0000000000000005")
		local zero = Strings.parseInt("-0")
		assert.truthy(zero == 0 and 1 / zero > 0)
		assert.equal(Strings.parseInt("+0", 3), 0)
	end,

	["parseDouble refuses a signed whole part and non-digits past the 18 decimal digits it reads"] = function()
		assert.equal(Strings.parseDouble("--1.5", 9), 9, "the whole part, -1, is negative")
		assert.equal(Strings.parseDouble("+-2.5", 9), 9)
		assert.equal(Strings.parseDouble("0.1234567890123456789x5", 9), 9, "x is past the 18 digits read as a long")
		assert.equal(
			Strings.parseDouble("0.123456789012345678" .. utf8.char(0x663), 9),
			9,
			"so is an Arabic-Indic digit there"
		)
		assert.equal(Strings.parseDouble("0.1234567890123456789", 9), 0.12345678901234568, "digits there are fine")
	end,

	["the arity picks the overload, and a wrong one errors"] = function()
		assert.equal(Strings.parseInt("ff", 16, -1), 255)
		assert.equal(Strings.parseInt("ff", 9), 9)
		assert.equal(Strings.parseInt("ff"), -2147483648)
		assert.errors(function()
			(Strings.parseInt :: any)("1", 10, 0, 0)
		end, "parseInt takes 1, 2, 3 or 5 arguments, not 4")
		assert.errors(function()
			(Strings.parseLong :: any)("1", 0)
		end, "parseLong takes")
		assert.equal(Strings.parseFloat("x"), -math.huge)
		assert.equal(Strings.parseFloat("x", 2), 2)
	end,

	-- The edges a mutation pass found no test held (HANDOFF, Open problems), each value read off Strings.java.
	["each reserved Windows name is unsafe, in any case and with any extension, and sanitizing prefixes it"] = function()
		for _, name in { "CON", "aux.txt", "prn", "NUL", "Con.msch" } do
			assert.equal(Strings.isSafeFilename(name), false, name)
			assert.equal(Strings.sanitizeFilename(name), "_" .. name, name)
		end
		assert.equal(Strings.isSafeFilename("nulx"), true)
		assert.equal(Strings.sanitizeFilename("nulx"), "nulx")
	end,

	["format prints an array met twice in full: only an array inside itself is [...]"] = function()
		local a = { 1 }
		assert.equal(Strings.format("@", { { a, a } }), "[[1], [1]]")
	end,

	["parseColorOrNull takes an alpha of 0, and fails on a bad digit in any channel"] = function()
		local c = Strings.parseColorOrNull(Color.new(), "#ff000000")
		assert.truthy(c ~= nil, "#ff000000 parses")
		assert.equal((c :: any):toString(), "ff000000")
		assert.equal(Strings.parseColorOrNull(Color.new(), "#ff0000zz"), nil)
		assert.equal(Strings.parseColorOrNull(Color.new(), "ff00z000"), nil)
	end,

	["fixed with 8 places multiplies by exactly 10^8 before the float rounds"] = function()
		-- Each sits where 10^8 + 1 (or - 1) would round to the next float: Java gives these.
		assert.equal(Strings.fixed(3.0000033378601074, 8), "3.00000320")
		assert.equal(Strings.fixed(3.000011682510376, 8), "3.00001184")
	end,

	["formatMillis pads a single digit, 9 included"] = function()
		assert.equal(Strings.formatMillis(0, 549000), "0:09:09")
		assert.equal(Strings.formatMillis(0, 600000), "0:10:00")
	end,

	["sanitizeVersion drops trailing dots, and checkNewerSemver reads the fourth number"] = function()
		assert.equal(Strings.sanitizeVersion("1.2.."), { 1, 2, 0, 0 })
		assert.equal(Strings.checkNewerSemver("1.0.0.2", "1.0.0.1"), true)
		assert.equal(Strings.checkNewerSemver("1.0.0.1", "1.0.0.2"), false)
	end,

	["undeflate reads ED 9F BF as U+D7FF, the last code point before the surrogates"] = function()
		local deflated = Zlib.deflate(buffer.fromstring(string.char(0xed, 0x9f, 0xbf, 0xff)))
		local bytes = {}
		for i = 0, buffer.len(deflated) - 1 do
			bytes[i + 1] = buffer.readi8(deflated, i)
		end
		assert.equal(Strings.undeflate(bytes), utf8.char(0xd7ff) .. utf8.char(0xfffd))
	end,
}
