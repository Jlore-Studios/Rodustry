--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.regex.Pattern and its Matcher, as far as a server's name bans need them: Pattern.compile(regex, flags),
-- pattern(), and a matcher's find(), matches() and group(). It is a backtracking matcher over code points, held to
-- Java 21's results and messages by data/upstream/vectors/net-regex.json.
--
-- Taken: literals and every escape of a char, `.`, classes with ranges, unions, intersections and negation, the
-- predefined classes and the POSIX ones (\p{Alpha}), ^ $ \A \z \Z \b \B \R, groups (capturing, named, plain, atomic),
-- lookahead and lookbehind, back references, greedy, lazy and possessive quantifiers, \Q..\E, and the flags i, m, s and d.
-- Not yet ported, and an error that says so: Unicode's properties, scripts and blocks (\p{L}, \p{IsLatin}), \X, \N and \G,
-- the flags u, U and x, and a back reference that would match half of a surrogate pair.
--
-- A bad regex throws a Throwable of PatternSyntaxException, whose message is Java's.
local JavaString = require("./JavaString")
local Num = require("./Num")
local Throwable = require("./Throwable")

local Pattern = {}
Pattern.__index = Pattern

local Matcher = {}
Matcher.__index = Matcher

Pattern.UNIX_LINES = 0x01
Pattern.CASE_INSENSITIVE = 0x02
Pattern.MULTILINE = 0x08
Pattern.DOTALL = 0x20

-- The state of one attempt: the text's code points, each group's bounds, each loop's count and last start, and where the
-- match, or the group being tried on its own, ended.
type State = {
	text: { number },
	length: number,
	starts: { [number]: number },
	ends: { [number]: number },
	counts: { [number]: number },
	begins: { [number]: number },
	last: number,
	wanted: number,
}

-- Whether the rest of the regex matches from an index, which is Java's: from 0.
type Match = (s: State, i: number) -> boolean

type Predicate = (ch: number) -> boolean

-- What Java makes of a part's length: how many chars it takes at most, whether that is a limit (valid), and whether it
-- always takes the same way through (fixed). It decides which lookbehinds Java refuses and how far the others look, so
-- the length is an int that wraps, as Java's does past an endless loop.
type Info = { length: number, valid: boolean, fixed: boolean }

-- A part of the regex: link makes its matcher, given what follows it. min is how few chars it takes, study adds it to an
-- Info, single is its predicate when it takes exactly one char, and grouped marks a group.
type Node = {
	link: (next: Match) -> Match,
	min: number,
	study: (info: Info) -> (),
	single: Predicate?,
	grouped: boolean?,
}

export type Pattern = typeof(setmetatable(
	{} :: {
		regex: string,
		flagsField: number,
		match: Match,
		whole: Match,
		groupCount: number,
		names: { [string]: number },
	},
	Pattern
))

export type Matcher = typeof(setmetatable(
	{} :: { parent: Pattern, state: State, first: number, next: number, found: boolean },
	Matcher
))

local function isTerminator(ch: number?): boolean
	return ch == 10 or ch == 13 or ch == 0x85 or ch == 0x2028 or ch == 0x2029
end

local function isDigit(ch: number): boolean
	return ch >= 48 and ch <= 57
end

local function isUpper(ch: number): boolean
	return ch >= 65 and ch <= 90
end

local function isLower(ch: number): boolean
	return ch >= 97 and ch <= 122
end

local function isAlpha(ch: number): boolean
	return isUpper(ch) or isLower(ch)
end

local function isWord(ch: number): boolean
	return isAlpha(ch) or isDigit(ch) or ch == 95
end

local function isSpace(ch: number): boolean
	return ch == 32 or ch >= 9 and ch <= 13
end

local function isHorizontal(ch: number): boolean
	return ch == 32
		or ch == 9
		or ch == 0xa0
		or ch == 0x1680
		or ch == 0x180e
		or ch >= 0x2000 and ch <= 0x200a
		or ch == 0x202f
		or ch == 0x205f
		or ch == 0x3000
end

local function isVertical(ch: number): boolean
	return ch >= 10 and ch <= 13 or ch == 0x85 or ch == 0x2028 or ch == 0x2029
end

local function isPunct(ch: number): boolean
	return ch >= 33 and ch <= 126 and not isAlpha(ch) and not isDigit(ch)
end

-- \p{name} for the names of ASCII's classes.
local POSIX: { [string]: Predicate } = {
	Lower = isLower,
	Upper = isUpper,
	ASCII = function(ch)
		return ch < 128
	end,
	Alpha = isAlpha,
	Digit = isDigit,
	Alnum = function(ch)
		return isAlpha(ch) or isDigit(ch)
	end,
	Punct = isPunct,
	Graph = function(ch)
		return ch >= 33 and ch <= 126
	end,
	Print = function(ch)
		return ch >= 32 and ch <= 126
	end,
	Blank = function(ch)
		return ch == 32 or ch == 9
	end,
	Cntrl = function(ch)
		return ch < 32 or ch == 127
	end,
	XDigit = function(ch)
		return isDigit(ch) or ch >= 65 and ch <= 70 or ch >= 97 and ch <= 102
	end,
	Space = isSpace,
}

local CLASSES: { [string]: Predicate } = { d = isDigit, w = isWord, s = isSpace, h = isHorizontal, v = isVertical }

-- The escapes that stand for one char.
local CHARS: { [string]: number } = { t = 9, n = 10, r = 13, f = 12, a = 7, e = 27 }

local function negate(p: Predicate): Predicate
	return function(ch)
		return not p(ch)
	end
end

local function either(a: Predicate?, b: Predicate): Predicate
	if a == nil then
		return b
	end
	return function(ch)
		return a(ch) or b(ch)
	end
end

-- A char of ASCII in the other case.
local function swapCase(ch: number): number
	return if isUpper(ch) then ch + 32 elseif isLower(ch) then ch - 32 else ch
end

local MAX_REPS = 0x7fffffff

local function studied(node: Node): Info
	local info = { length = 0, valid = true, fixed = true }
	node.study(info)
	return info
end

local function nothing() end

local function one(p: Predicate): Node
	return {
		min = 1,
		study = function(info)
			info.length = Num.int32(info.length + 1)
		end,
		single = p,
		link = function(next: Match): Match
			return function(s, i)
				return i < s.length and p(s.text[i + 1]) and next(s, i + 1)
			end
		end,
	}
end

-- What takes no chars and looks at where it is.
local function at(test: (s: State, i: number) -> boolean): Node
	return {
		min = 0,
		study = nothing,
		link = function(next: Match): Match
			return function(s, i)
				return test(s, i) and next(s, i)
			end
		end,
	}
end

-- The end of a part tried on its own.
local function accept(s: State, i: number): boolean
	s.last = i
	return true
end

local function sequence(nodes: { Node }): Node
	if #nodes == 1 then
		return nodes[1]
	end
	local min = 0
	for _, node in nodes do
		min += node.min
	end
	return {
		min = min,
		study = function(info)
			for _, node in nodes do
				node.study(info)
			end
		end,
		link = function(next: Match): Match
			for i = #nodes, 1, -1 do
				next = nodes[i].link(next)
			end
			return next
		end,
	}
end

local function branches(nodes: { Node }): Node
	if #nodes == 1 then
		return nodes[1]
	end
	local min = math.huge
	for _, node in nodes do
		min = math.min(min, node.min)
	end
	return {
		min = min,
		study = function(info)
			local longest = -1
			for _, node in nodes do
				local branch = studied(node)
				longest = math.max(longest, branch.length)
				info.valid = info.valid and branch.valid
			end
			info.length = Num.int32(info.length + longest)
			info.fixed = false
		end,
		link = function(next: Match): Match
			local all = {}
			for i, node in nodes do
				all[i] = node.link(next)
			end
			return function(s, i)
				for _, match in all do
					if match(s, i) then
						return true
					end
				end
				return false
			end
		end,
	}
end

-- (?:x)
local function plain(node: Node): Node
	return { min = node.min, study = node.study, link = node.link, grouped = true }
end

-- Tries a part once, with no way back into it: (?>x), and x*+.
local function atomic(node: Node): Node
	return {
		min = node.min,
		study = node.study,
		link = function(next: Match): Match
			local match = node.link(accept)
			return function(s, i)
				return match(s, i) and next(s, s.last)
			end
		end,
	}
end

-- node{min,max}, greedy, or with kind "?" lazy, or with "+" possessive. braces says it was written {min,max}, and loop
-- numbers it in the state.
local function repeated(node: Node, min: number, max: number, kind: string, braces: boolean, loop: number): Node
	local single, lazy = node.single, kind == "?"
	local function study(info: Info)
		if max == 1 and not braces then
			node.study(info)
			info.fixed = false
			return
		elseif max == math.huge and not braces and single ~= nil and kind == "" then
			info.length = Num.int32(info.length + MAX_REPS)
			info.fixed = false
			return
		end
		local inner = studied(node)
		if node.grouped and kind ~= "+" and not inner.fixed then
			info.valid, info.fixed = false, false
			return
		end
		local length = Num.int32(Num.imul(inner.length, math.min(max, MAX_REPS)) + info.length)
		info.valid = info.valid and inner.valid and length >= info.length
		if info.valid then
			info.length = length
		end
		info.fixed = info.fixed and inner.fixed and min == max
	end
	local link: (next: Match) -> Match
	if single ~= nil and lazy then
		link = function(next)
			return function(s, i)
				local count = 0
				while true do
					if count >= min and next(s, i) then
						return true
					end
					if count >= max or i >= s.length or not single(s.text[i + 1]) then
						return false
					end
					count += 1
					i += 1
				end
			end
		end
	elseif single ~= nil then
		link = function(next)
			return function(s, i)
				local count = 0
				while count < max and i < s.length and single(s.text[i + 1]) do
					count += 1
					i += 1
				end
				while count >= min do
					if next(s, i) then
						return true
					end
					count -= 1
					i -= 1
				end
				return false
			end
		end
	else
		link = function(next)
			local body: Match
			local function again(s: State, i: number, count: number, begin: number): boolean
				s.counts[loop], s.begins[loop] = count + 1, i
				if body(s, i) then
					return true
				end
				s.counts[loop], s.begins[loop] = count, begin
				return false
			end
			local function step(s: State, i: number): boolean
				local count, begin = s.counts[loop], s.begins[loop]
				if count < min then
					return again(s, i, count, begin)
				end
				-- a turn that took nothing isn't followed by another
				local more = count < max and i > begin
				if lazy then
					return next(s, i) or (more and again(s, i, count, begin))
				end
				return (more and again(s, i, count, begin)) or next(s, i)
			end
			body = node.link(step)
			return function(s, i)
				local count, begin = s.counts[loop], s.begins[loop]
				s.counts[loop], s.begins[loop] = 0, -1
				if step(s, i) then
					return true
				end
				s.counts[loop], s.begins[loop] = count, begin
				return false
			end
		end
	end
	return { min = node.min * min, study = study, link = link }
end

local function capture(node: Node, group: number): Node
	return {
		grouped = true,
		min = node.min,
		study = node.study,
		link = function(next: Match): Match
			-- where the group being tried began, for each time it is entered
			local open: { number } = {}
			local match = node.link(function(s, i)
				local begin = table.remove(open) :: number
				local start, stop = s.starts[group], s.ends[group]
				s.starts[group], s.ends[group] = begin, i
				if next(s, i) then
					return true
				end
				s.starts[group], s.ends[group] = start, stop
				table.insert(open, begin)
				return false
			end)
			return function(s, i)
				table.insert(open, i)
				if match(s, i) then
					return true
				end
				table.remove(open)
				return false
			end
		end,
	}
end

local function ahead(node: Node, wanted: boolean): Node
	return {
		min = 0,
		study = nothing,
		link = function(next: Match): Match
			local match = node.link(accept)
			return function(s, i)
				return match(s, i) == wanted and next(s, i)
			end
		end,
	}
end

local function behind(node: Node, wanted: boolean): Node
	local min, max = node.min, studied(node).length
	return {
		min = 0,
		study = nothing,
		link = function(next: Match): Match
			local match = node.link(function(s, i)
				return i == s.wanted
			end)
			return function(s, i)
				local outer, found = s.wanted, false
				s.wanted = i
				for from = i - min, math.max(Num.int32(i - max), 0), -1 do
					if match(s, from) then
						found = true
						break
					end
				end
				s.wanted = outer
				return found == wanted and next(s, i)
			end
		end,
	}
end

local function notPorted(what: string): never
	error(`Pattern: not yet ported ({what})`, 0)
end

local function reference(group: number, ignoreCase: boolean): Node
	return {
		min = 0,
		study = function(info)
			info.valid = false
		end,
		link = function(next: Match): Match
			return function(s, i)
				local start, stop = s.starts[group], s.ends[group]
				if start == nil or i + stop - start > s.length then
					return false
				end
				for k = 1, stop - start do
					local a, b = s.text[start + k], s.text[i + k]
					if a ~= b and not (ignoreCase and swapCase(a) == b) then
						-- Java compares chars, and can begin a match inside a pair: the last high half, or the first low one.
						if
							(k == stop - start and b >= 0x10000 and 0xd800 + (b - 0x10000) // 0x400 == a)
							or (k == 1 and a >= 0x10000 and 0xdc00 + a % 0x400 == b)
						then
							notPorted("a back reference to half of a surrogate pair")
						end
						return false
					end
				end
				return next(s, i + stop - start)
			end
		end,
	}
end

local function begin(_: State, i: number): boolean
	return i == 0
end

local function finish(s: State, i: number): boolean
	return i == s.length
end

-- `^` with the flag m: after a line's end, but not at the end of the text.
local function lineBegin(unix: boolean): (s: State, i: number) -> boolean
	return function(s, i)
		if i == s.length then
			return false
		elseif i == 0 then
			return true
		end
		local ch = s.text[i]
		if unix then
			return ch == 10
		end
		return isTerminator(ch) and not (ch == 13 and s.text[i + 1] == 10)
	end
end

-- `$`: at the end, or before the line's end that ends the text, or with the flag m before any.
local function lineEnd(multiline: boolean, unix: boolean): (s: State, i: number) -> boolean
	return function(s, i)
		local ch = s.text[i + 1]
		if i == s.length then
			return true
		elseif unix then
			return ch == 10 and (multiline or i == s.length - 1)
		elseif not isTerminator(ch) or (ch == 10 and i > 0 and s.text[i] == 13) then
			return false
		end
		return multiline or i == s.length - 1 or (i == s.length - 2 and ch == 13 and s.text[i + 2] == 10)
	end
end

local function boundary(s: State, i: number): boolean
	local left = i > 0 and isWord(s.text[i])
	return left ~= (i < s.length and isWord(s.text[i + 1]))
end

-- A regex's text as it is read. at is Java's cursor: the index of the next char, from 0.
type Parser = {
	regex: string,
	chars: { number },
	at: number,
	flags: number,
	groups: number,
	loops: number,
	names: { [string]: number },
}

local function fail(p: Parser, what: string): never
	local index = p.at - 1
	local message = what
	if index >= 0 then
		message ..= ` near index {index}`
	end
	message ..= "\n" .. p.regex
	if index >= 0 and index < #p.chars then
		message ..= "\n" .. string.rep(" ", index) .. "^"
	end
	error(Throwable.new("java.util.regex.PatternSyntaxException", message), 0)
end

-- The next char as text, or "" at the end.
local function peek(p: Parser, offset: number?): string
	local ch = p.chars[p.at + 1 + (offset or 0)]
	return if ch == nil then "" else utf8.char(ch)
end

local function take(p: Parser): string
	local ch = peek(p)
	p.at += 1
	return ch
end

local function has(p: Parser, flag: number): boolean
	return bit32.btest(p.flags, flag)
end

local function digits(p: Parser, count: number, what: string): number
	local value = 0
	for _ = 1, count do
		local digit = tonumber(take(p), 16)
		if digit == nil then
			fail(p, what)
		end
		value = value * 16 + digit :: number
	end
	return value
end

-- What follows a backslash when it is one char, or nil when it is something else.
local function escapedChar(p: Parser): number?
	local ch = peek(p)
	if CHARS[ch] ~= nil then
		p.at += 1
		return CHARS[ch]
	elseif ch == "0" then
		p.at += 1
		local value, count = 0, 0
		while count < 3 and string.find(peek(p), "^[0-7]$") and value * 8 + tonumber(peek(p)) :: number <= 255 do
			value = value * 8 + tonumber(take(p)) :: number
			count += 1
		end
		if count == 0 then
			p.at += 1
			fail(p, "Illegal octal escape sequence")
		end
		return value
	elseif ch == "x" then
		p.at += 1
		if peek(p) ~= "{" then
			return digits(p, 2, "Illegal hexadecimal escape sequence")
		end
		p.at += 1
		if string.find(peek(p), "^%x$") == nil then
			fail(p, "Illegal hexadecimal escape sequence")
		end
		local value = 0
		while string.find(peek(p), "^%x$") do
			value = value * 16 + tonumber(take(p), 16) :: number
			if value > 0x10ffff then
				fail(p, "Hexadecimal codepoint is too big")
			end
		end
		if take(p) ~= "}" then
			fail(p, "Unclosed hexadecimal escape sequence")
		end
		return value
	elseif ch == "u" then
		p.at += 1
		local high = digits(p, 4, "Illegal Unicode escape sequence")
		if high >= 0xd800 and high < 0xdc00 and peek(p) == "\\" and peek(p, 1) == "u" then
			local back = p.at
			p.at += 2
			local low = digits(p, 4, "Illegal Unicode escape sequence")
			if low >= 0xdc00 and low < 0xe000 then
				return 0x10000 + (high - 0xd800) * 0x400 + (low - 0xdc00)
			end
			p.at = back
		end
		return high
	elseif ch == "c" then
		p.at += 1
		if p.at >= #p.chars then
			fail(p, "Illegal control escape sequence")
		end
		p.at += 1
		return bit32.bxor(p.chars[p.at], 64)
	elseif ch ~= "" and string.find(ch, "^%w$") == nil then
		p.at += 1
		return p.chars[p.at]
	end
	return nil
end

-- \p{name} or \pL, after its p.
local function property(p: Parser): Predicate
	local name: string
	if peek(p) == "{" then
		p.at += 1
		local from = p.at
		while p.at < #p.chars and peek(p) ~= "}" do
			p.at += 1
		end
		if p.at >= #p.chars then
			p.at += 1
			fail(p, "Unclosed character family")
		end
		name = ""
		for i = from + 1, p.at do
			name ..= utf8.char(p.chars[i])
		end
		p.at += 1
		if name == "" then
			fail(p, "Empty character family")
		end
	else
		name = take(p)
		if name == "" then
			fail(p, "Unknown character property name {\0}")
		end
	end
	local found = POSIX[name]
	if found == nil then
		notPorted(`the property \\p\{{name}}`)
	end
	if has(p, Pattern.CASE_INSENSITIVE) and (name == "Lower" or name == "Upper") then
		return isAlpha
	end
	return found
end

-- A predefined class after its backslash (\d), or nil.
local function predefined(p: Parser): Predicate?
	local ch = peek(p)
	local lower = string.lower(ch)
	if lower == "p" and ch ~= "" then
		p.at += 1
		local found = property(p)
		return if ch == "P" then negate(found) else found
	elseif CLASSES[lower] ~= nil then
		p.at += 1
		return if ch == lower then CLASSES[lower] else negate(CLASSES[lower])
	end
	return nil
end

local function literal(p: Parser, ch: number): Predicate
	local other = if has(p, Pattern.CASE_INSENSITIVE) then swapCase(ch) else ch
	return function(c)
		return c == ch or c == other
	end
end

-- One char or range of a class, or a predefined class in it.
local function charRange(p: Parser): Predicate
	local first: number
	if peek(p) == "\\" then
		p.at += 1
		local class = predefined(p)
		if class ~= nil then
			return class
		end
		local ch = escapedChar(p)
		if ch == nil then
			local ended = peek(p) == ""
			p.at += 1
			fail(p, if ended then "Unclosed character class" else "Illegal/unsupported escape sequence")
		end
		first = ch :: number
	else
		p.at += 1
		first = p.chars[p.at]
	end
	if peek(p) ~= "-" or peek(p, 1) == "[" or peek(p, 1) == "]" then
		return literal(p, first)
	end
	p.at += 1
	local last: number
	if peek(p) == "\\" then
		p.at += 1
		local ch = escapedChar(p)
		if ch == nil then
			p.at += 1
			fail(p, "Illegal character range")
		end
		last = ch :: number
	else
		p.at += 1
		last = p.chars[p.at] or 0
	end
	if last < first then
		fail(p, "Illegal character range")
	end
	if has(p, Pattern.CASE_INSENSITIVE) then
		return function(ch)
			local other = swapCase(ch)
			return ch >= first and ch <= last or other >= first and other <= last
		end
	end
	return function(ch)
		return ch >= first and ch <= last
	end
end

-- A class from after its `[`, to its `]`, which it takes if it is told to: the right side of && has no brackets.
local function bracketed(p: Parser, consume: boolean): Predicate
	local negated = false
	local found: Predicate? = nil
	if consume and peek(p) == "^" then
		p.at += 1
		negated = true
	end
	while true do
		if p.at >= #p.chars then
			fail(p, "Unclosed character class")
		end
		local ch = peek(p)
		if ch == "[" then
			p.at += 1
			found = either(found, bracketed(p, true))
		elseif ch == "&" and peek(p, 1) == "&" then
			p.at += 2
			local right: Predicate? = nil
			while peek(p) ~= "]" and peek(p) ~= "&" do
				if peek(p) == "[" then
					p.at += 1
					right = either(right, bracketed(p, true))
				else
					right = either(right, bracketed(p, false))
				end
			end
			if found == nil then
				if right == nil then
					fail(p, "Bad class syntax")
				end
				found = right
			elseif right ~= nil then
				local a, b = found :: Predicate, right :: Predicate
				found = function(c)
					return a(c) and b(c)
				end
			end
		elseif ch == "]" and found ~= nil then
			if consume then
				p.at += 1
			end
			return if negated then negate(found :: Predicate) else found :: Predicate
		else
			found = either(found, charRange(p))
		end
	end
end

local alternatives: (p: Parser) -> Node

local FLAGS: { [string]: number } = {
	i = Pattern.CASE_INSENSITIVE,
	m = Pattern.MULTILINE,
	s = Pattern.DOTALL,
	d = Pattern.UNIX_LINES,
}

-- (?ims-ims, up to the `)` or `:` after it, which stays.
local function readFlags(p: Parser)
	local on = true
	while true do
		local ch = peek(p)
		if FLAGS[ch] ~= nil then
			p.flags = if on then bit32.bor(p.flags, FLAGS[ch]) else bit32.band(p.flags, bit32.bnot(FLAGS[ch]))
		elseif ch == "-" and on then
			on = false
		elseif ch == "u" or ch == "U" or ch == "x" or ch == "c" then
			notPorted(`the flag {ch}`)
		else
			return
		end
		p.at += 1
	end
end

local function close(p: Parser)
	if take(p) ~= ")" then
		fail(p, "Unclosed group")
	end
end

-- A group's name, up to its `>`.
local function groupName(p: Parser): string
	if string.find(peek(p), "^%a$") == nil then
		p.at += 1
		fail(p, "capturing group name does not start with a Latin letter")
	end
	local name = ""
	while string.find(peek(p), "^%w$") do
		name ..= take(p)
	end
	if take(p) ~= ">" then
		fail(p, "named capturing group is missing trailing '>'")
	end
	return name
end

-- A group from after its `(`. Nil for flags alone, which hold until the group around them ends.
local function group(p: Parser): Node?
	local flags = p.flags
	local node: Node
	if peek(p) ~= "?" then
		p.groups += 1
		local number = p.groups
		node = capture(alternatives(p), number)
	else
		p.at += 1
		local kind = take(p)
		if kind == ":" then
			node = plain(alternatives(p))
		elseif kind == ">" then
			node = atomic(alternatives(p))
		elseif kind == "=" or kind == "!" then
			node = ahead(alternatives(p), kind == "=")
		elseif kind == "<" and peek(p) ~= "=" and peek(p) ~= "!" then
			local name = groupName(p)
			if p.names[name] ~= nil then
				fail(p, `Named capturing group <{name}> is already defined`)
			end
			p.groups += 1
			local number = p.groups
			p.names[name] = number
			node = capture(alternatives(p), number)
		elseif kind == "<" then
			local wanted = take(p) == "="
			local inner = alternatives(p)
			if not studied(inner).valid then
				fail(p, "Look-behind group does not have an obvious maximum length")
			end
			node = behind(inner, wanted)
		elseif kind == "$" or kind == "@" then
			fail(p, "Unknown group type")
		else
			p.at -= 1
			readFlags(p)
			local after = take(p)
			if after == ")" then
				return nil
			elseif after ~= ":" then
				fail(p, "Unknown inline modifier")
			end
			node = plain(alternatives(p))
		end
	end
	close(p)
	p.flags = flags
	return node
end

-- What follows a backslash outside a class.
local function escape(p: Parser): Node
	local ch = peek(p)
	if ch == "" then
		p.at += 1
		fail(p, "Unescaped trailing backslash")
	elseif string.find(ch, "^[1-9]$") then
		-- as many digits as there are groups for
		local number = tonumber(take(p)) :: number
		while string.find(peek(p), "^%d$") do
			local longer = number * 10 + tonumber(peek(p)) :: number
			if longer > p.groups then
				break
			end
			number = longer
			p.at += 1
		end
		return reference(number, has(p, Pattern.CASE_INSENSITIVE))
	elseif ch == "k" then
		p.at += 1
		if take(p) ~= "<" then
			fail(p, "\\k is not followed by '<' for named capturing group")
		end
		local name = groupName(p)
		if p.names[name] == nil then
			fail(p, `named capturing group <{name}> does not exist`)
		end
		return reference(p.names[name], has(p, Pattern.CASE_INSENSITIVE))
	elseif ch == "A" then
		p.at += 1
		return at(begin)
	elseif ch == "z" then
		p.at += 1
		return at(finish)
	elseif ch == "Z" then
		p.at += 1
		return at(lineEnd(false, has(p, Pattern.UNIX_LINES)))
	elseif ch == "b" or ch == "B" then
		p.at += 1
		if ch == "b" and peek(p) == "{" and peek(p, 1) == "g" then
			notPorted("\\b{g}")
		end
		return at(if ch == "b"
			then boundary
			else function(s, i)
				return not boundary(s, i)
			end)
	elseif ch == "R" then
		p.at += 1
		-- Java takes \r\n whole, but goes back to its \r alone if what follows needs that
		return {
			min = 1,
			study = function(info)
				info.length = Num.int32(info.length + 2)
				info.fixed = false
			end,
			link = function(next: Match): Match
				return function(s, i)
					local c = s.text[i + 1]
					if c == nil or not isVertical(c) then
						return false
					end
					return (c == 13 and s.text[i + 2] == 10 and next(s, i + 2)) or next(s, i + 1)
				end
			end,
		}
	elseif ch == "G" or ch == "X" or ch == "N" then
		notPorted(`\\{ch}`)
	end
	local class = predefined(p)
	if class ~= nil then
		return one(class)
	end
	local char = escapedChar(p)
	if char == nil then
		p.at += 1
		fail(p, "Illegal/unsupported escape sequence")
	end
	return one(literal(p, char :: number))
end

local function atom(p: Parser): Node?
	local ch = take(p)
	if ch == "(" then
		return group(p)
	elseif ch == "[" then
		return one(bracketed(p, true))
	elseif ch == "\\" then
		return escape(p)
	elseif ch == "^" then
		return at(if has(p, Pattern.MULTILINE) then lineBegin(has(p, Pattern.UNIX_LINES)) else begin)
	elseif ch == "$" then
		return at(lineEnd(has(p, Pattern.MULTILINE), has(p, Pattern.UNIX_LINES)))
	elseif ch == "." then
		if has(p, Pattern.DOTALL) then
			return one(function()
				return true
			end)
		elseif has(p, Pattern.UNIX_LINES) then
			return one(function(c)
				return c ~= 10
			end)
		end
		return one(function(c)
			return not isTerminator(c)
		end)
	elseif ch == "*" or ch == "+" or ch == "?" then
		fail(p, `Dangling meta character '{ch}'`)
	elseif ch == "{" then
		-- a quantifier of nothing
		p.at -= 1
		return sequence({})
	end
	return one(literal(p, p.chars[p.at]))
end

local INT_MAX = 2147483647

local function count(p: Parser): number
	local value = 0
	while string.find(peek(p), "^%d$") do
		value = value * 10 + tonumber(take(p)) :: number
		if value > INT_MAX then
			fail(p, "Illegal repetition range")
		end
	end
	return value
end

-- An atom with the quantifier after it, if there is one.
local function closure(p: Parser, node: Node): Node
	local ch = peek(p)
	local min, max = 0, math.huge
	if ch == "?" then
		max = 1
	elseif ch == "+" then
		min = 1
	elseif ch == "{" then
		p.at += 1
		if string.find(peek(p), "^%d$") == nil then
			p.at += 1
			fail(p, "Illegal repetition")
		end
		min = count(p)
		max = min
		if peek(p) == "," then
			p.at += 1
			max = if peek(p) == "}" then math.huge else count(p)
		end
		if peek(p) ~= "}" then
			p.at += 1
			fail(p, "Unclosed counted closure")
		end
		if max < min then
			p.at += 1
			fail(p, "Illegal repetition range")
		end
	elseif ch ~= "*" then
		return node
	end
	p.at += 1
	p.loops += 1
	local after = peek(p)
	local kind = if after == "?" or after == "+" then after else ""
	p.at += #kind
	local loop = repeated(node, min, max, kind, ch == "{", p.loops)
	return if kind == "+" then atomic(loop) else loop
end

function alternatives(p: Parser): Node
	local all: { Node } = {}
	local nodes: { Node } = {}
	while true do
		local ch = peek(p)
		if ch == "" or ch == ")" or ch == "|" then
			table.insert(all, sequence(nodes))
			if ch ~= "|" then
				return branches(all)
			end
			nodes = {}
			p.at += 1
		else
			local node = atom(p)
			if node ~= nil then
				table.insert(nodes, closure(p, node))
			end
		end
	end
end

-- The regex with what \Q..\E quotes escaped, as Java rewrites it before it reads it.
local function unquote(chars: { number }): { number }
	local out, i, quoted = {}, 1, false
	while i <= #chars do
		local ch, after = chars[i], chars[i + 1]
		if not quoted and ch == 92 and after == 81 then
			quoted = true
			i += 2
		elseif quoted and ch == 92 and after == 69 then
			quoted = false
			i += 2
		elseif quoted then
			if ch < 128 and not isAlpha(ch) and not isDigit(ch) then
				table.insert(out, 92)
			end
			table.insert(out, ch)
			i += 1
		elseif ch == 92 and after ~= nil then
			table.insert(out, ch)
			table.insert(out, after)
			i += 2
		else
			table.insert(out, ch)
			i += 1
		end
	end
	return out
end

function Pattern.compile(regex: string, flags: number?): Pattern
	local chosen = flags or 0
	local known = bit32.bor(Pattern.UNIX_LINES, Pattern.CASE_INSENSITIVE, Pattern.MULTILINE, Pattern.DOTALL)
	if bit32.band(chosen, bit32.bnot(known)) ~= 0 then
		notPorted(`the flags {chosen}`)
	end
	local p: Parser = {
		regex = regex,
		chars = unquote((JavaString.codePoints(regex))),
		at = 0,
		flags = chosen,
		groups = 0,
		loops = 0,
		names = {},
	}
	local node = alternatives(p)
	if p.at < #p.chars then
		fail(p, "Unmatched closing ')'")
	end
	return setmetatable({
		regex = regex,
		flagsField = chosen,
		match = node.link(accept),
		-- the text's end is part of what is tried, so a shorter branch gives way to one that reaches it
		whole = node.link(finish),
		groupCount = p.groups,
		names = p.names,
	}, Pattern)
end

-- The regex as it was given.
function Pattern.pattern(self: Pattern): string
	return self.regex
end

function Pattern.flags(self: Pattern): number
	return self.flagsField
end

function Pattern.toString(self: Pattern): string
	return self.regex
end

function Pattern.matcher(self: Pattern, text: string): Matcher
	local chars = JavaString.codePoints(text)
	return setmetatable({
		parent = self,
		state = {
			text = chars,
			length = #chars,
			starts = {},
			ends = {},
			counts = {},
			begins = {},
			last = 0,
			wanted = -1,
		},
		first = 0,
		next = 0,
		found = false,
	}, Matcher)
end

local function try(self: Matcher, from: number): boolean
	local s = self.state
	if not self.parent.match(s, from) then
		return false
	end
	self.first = from
	-- after a match of nothing, the next search starts a char further on
	self.next = if s.last == from then from + 1 else s.last
	s.starts[0], s.ends[0] = from, s.last
	return true
end

-- Finds the next place the pattern matches.
function Matcher.find(self: Matcher): boolean
	self.found = false
	-- as in Java, what a group took in a lookahead that then failed stays, from one place to the next
	table.clear(self.state.starts)
	table.clear(self.state.ends)
	for from = self.next, self.state.length do
		if try(self, from) then
			self.found = true
			return true
		end
	end
	self.next = self.state.length + 1
	return false
end

-- Whether the pattern matches the whole text.
function Matcher.matches(self: Matcher): boolean
	local s = self.state
	table.clear(s.starts)
	table.clear(s.ends)
	self.found = self.parent.whole(s, 0)
	if self.found then
		s.starts[0], s.ends[0] = 0, s.length
	end
	return self.found
end

function Matcher.groupCount(self: Matcher): number
	return self.parent.groupCount
end

-- The text a group took in the last match, or nil if it took no part. Group 0, the whole match, is the default.
function Matcher.group(self: Matcher, which: (number | string)?): string?
	if not self.found then
		error(Throwable.new("java.lang.IllegalStateException", "No match found"), 0)
	end
	local number: number
	if type(which) == "string" then
		number = self.parent.names[which]
		if number == nil then
			error(Throwable.new("java.lang.IllegalArgumentException", `No group with name <{which}>`), 0)
		end
	else
		number = (which or 0) :: number
		if number < 0 or number > self.parent.groupCount then
			error(Throwable.new("java.lang.IndexOutOfBoundsException", `No group {number}`), 0)
		end
	end
	local s = self.state
	local start = s.starts[number]
	if start == nil then
		return nil
	end
	local out = {}
	for i = start + 1, s.ends[number] do
		table.insert(out, utf8.char(s.text[i]))
	end
	return table.concat(out)
end

return Pattern
