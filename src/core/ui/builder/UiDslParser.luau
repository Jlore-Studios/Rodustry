--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/UiDslParser.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; it works on the source's UTF-16 chars.

-- Parses String -> UiBuilders.
--
-- The translation: positions index the source's UTF-16 chars, as Java's do. Errors are SerializationExceptions.
local Character = require("../../java/Character")
local JavaEnum = require("../../java/JavaEnum")
local JavaString = require("../../java/JavaString")
local SerializationException = require("../../arc/util/serialization/SerializationException")
local Strings = require("../../arc/util/Strings")
local UiBuilder = require("./UiBuilder")
local UiKey = require("./UiKey")

local Entry, NodeBuilder = UiBuilder.Entry, UiBuilder.NodeBuilder

local NEWLINE, QUOTE, SLASH, COLON, BACKSLASH, OPEN, CLOSE, LETTER_N = 10, 34, 47, 58, 92, 123, 125, 110

local UiDslParser = {}
UiDslParser.__index = UiDslParser

type UiDslParser = typeof(setmetatable(
	{} :: {
		chars: buffer,
		length: number,
		pos: number,
		lastQuoted: boolean, -- whether the most recently parsed value was a quoted string
	},
	UiDslParser
))

local function new(src: string): UiDslParser
	local chars, length = JavaString.toChars(src)
	return setmetatable({ chars = chars, length = length, pos = 0, lastQuoted = false }, UiDslParser)
end

local function fail(message: string): never
	error(SerializationException.new(message))
end

-- A char as text.
local function show(char: number): string
	local chars = buffer.create(2)
	buffer.writeu16(chars, 0, char)
	return JavaString.fromChars(chars, 0, 1)
end

-- Parses source text into a root TableBuilder (the implicit root table's body).
function UiDslParser.parse(source: string): any
	local root = UiBuilder.TableBuilder.new()
	local p = new(source)
	p:parseStatementsInto(root)
	p:skipWs()
	if not p:atEnd() then
		fail(`Unexpected character '{show(p:peek())}' at line {p:line(p.pos)}`)
	end
	return root
end

function UiDslParser.parseStatementsInto(self: UiDslParser, node: any)
	self:skipWs()
	while not self:atEnd() and self:peek() ~= CLOSE do
		self:parseStatement(node)
		self:skipWs()
	end
end

-- for statements such as image: "cat", the key type is region, not text.
local function getShorthandType(key: JavaEnum.Value): JavaEnum.Value
	return if key == UiKey.image then UiKey.region else UiKey.text
end

function UiDslParser.parseStatement(self: UiDslParser, node: any)
	self:skipWs()
	if self:atEnd() or self:peek() == QUOTE then
		fail(`Expected identifier at line {self:line(self.pos)}`)
	end
	local ident = self:readBareToken()
	if ident == "" then
		fail(`Unexpected character '{show(self:peek())}' at line {self:line(self.pos)}`)
	end

	if ident == "row" then
		node.entries:add(Entry.new(UiKey.row, true))
		return
	end

	local found = UiKey.valueOf(ident)
	if found == nil then
		fail(`Unknown property: "{ident}" at line {self:line(self.pos)}`)
	end
	local key = found :: JavaEnum.Value

	-- TODO hack: everything before the row ordinal is a node type
	local isNodeType = key.ordinal < UiKey.row.ordinal
	self:skipWs()

	-- "ident: value" - shorthand node (label: "text") or plain property (width: 100)
	if not self:atEnd() and self:peek() == COLON then
		self.pos += 1
		local raw = self:parseValue()

		if isNodeType then
			local child = NodeBuilder.create(key)
			child.entries:add(Entry.new(getShorthandType(key), raw))
			self:skipWs()
			if not self:atEnd() and self:peek() == OPEN then
				self.pos += 1
				self:parseStatementsInto(child)
				self:expect(CLOSE)
			end
			node.entries:add(Entry.new(child.type, child))
		else
			node.entries:add(Entry.new(key, self:coerce(raw)))
		end
		return
	end

	-- "ident { ... }" - a node with a block
	if not self:atEnd() and self:peek() == OPEN then
		self.pos += 1
		if not isNodeType then
			fail(`Unknown node type '{ident}' at line {self:line(self.pos)}`)
		end
		local child = NodeBuilder.create(key)
		self:parseStatementsInto(child)
		self:expect(CLOSE)
		node.entries:add(Entry.new(child.type, child))
		return
	end

	-- bare "ident" - childless node (e.g. "space")
	if not isNodeType then
		fail(`Unknown node type '{ident}' at line {self:line(self.pos)}`)
	end
	node.entries:add(Entry.new(key, NodeBuilder.create(key)))
end

-- Converts a parsed bare token into the most specific type it looks like; quoted strings stay strings.
function UiDslParser.coerce(self: UiDslParser, raw: string): any
	if self.lastQuoted then
		return raw
	end
	if raw == "true" then
		return true
	end
	if raw == "false" then
		return false
	end

	local value = Strings.parseFloat(raw, 0 / 0)
	return if value == value then value else raw
end

function UiDslParser.parseValue(self: UiDslParser): string
	self:skipWs()
	if not self:atEnd() and self:peek() == QUOTE then
		self.lastQuoted = true
		return self:parseString()
	end
	self.lastQuoted = false
	local tok = self:readBareToken()
	if tok == "" then
		fail(`Expected value at line {self:line(self.pos)}`)
	end
	return tok
end

function UiDslParser.parseString(self: UiDslParser): string
	self.pos += 1 -- opening quote
	local out = buffer.create(2 * (self.length - self.pos))
	local count = 0
	while not self:atEnd() and self:peek() ~= QUOTE do
		local c = self:peek()
		if c == BACKSLASH and self.pos + 1 < self.length then
			local next = buffer.readu16(self.chars, 2 * (self.pos + 1))
			buffer.writeu16(out, 2 * count, if next == LETTER_N then NEWLINE else next) -- parse \n
			count += 1
			self.pos += 2
			continue
		end
		buffer.writeu16(out, 2 * count, c)
		count += 1
		self.pos += 1
	end
	if self:atEnd() then
		fail(`Unterminated string starting at line {self:line(self.pos)}`)
	end
	self.pos += 1 -- closing quote
	return JavaString.fromChars(out, 0, count)
end

-- reads until whitespace/brace/colon; covers identifiers, numbers, and bare-word values alike
function UiDslParser.readBareToken(self: UiDslParser): string
	local start = self.pos
	while not self:atEnd() do
		local c = self:peek()
		if Character.isWhitespace(c) or c == OPEN or c == CLOSE or c == COLON then
			break
		end
		self.pos += 1
	end
	return JavaString.fromChars(self.chars, start, self.pos - start)
end

function UiDslParser.skipWs(self: UiDslParser)
	while not self:atEnd() do
		local c = self:peek()
		if Character.isWhitespace(c) then
			self.pos += 1
			continue
		end
		-- line comment
		if c == SLASH and self.pos + 1 < self.length and buffer.readu16(self.chars, 2 * (self.pos + 1)) == SLASH then
			while not self:atEnd() and self:peek() ~= NEWLINE do
				self.pos += 1
			end
			continue
		end
		break
	end
end

function UiDslParser.expect(self: UiDslParser, c: number)
	if self:atEnd() or self:peek() ~= c then
		local found = if self:atEnd() then "<eof>" else show(self:peek())
		fail(`Expected '{show(c)}', found '{found}' at line {self:line(self.pos)}`)
	end
	self.pos += 1
end

function UiDslParser.atEnd(self: UiDslParser): boolean
	return self.pos >= self.length
end

function UiDslParser.peek(self: UiDslParser): number
	return buffer.readu16(self.chars, 2 * self.pos)
end

-- counts newlines up to (not including) the given index to determine the 1-based line number
function UiDslParser.line(self: UiDslParser, index: number): number
	local line = 1
	for i = 0, math.min(index, self.length) - 1 do
		if buffer.readu16(self.chars, 2 * i) == NEWLINE then
			line += 1
		end
	end
	return line
end

return UiDslParser
