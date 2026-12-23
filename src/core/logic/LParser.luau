--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LParser.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a statement's tokens start as empty text, not null.

-- Reads program text into statements.
--
-- The translation: positions index the text's chars, as Java's do (JavaString), and an error is Java's exception as
-- text. Upstream's tokens array is static and keeps the tokens of the line before, so a lone `op` as the first line
-- any program ever had is a null pointer there, and nothing special ever after; here the array starts as empty strings,
-- so what a program does never depends on the ones parsed before it.
local Character = require("../java/Character")
local JavaString = require("../java/JavaString")
local LExecutor = require("./LExecutor")
local LStatements = require("./LStatements")
local LogicIO = require("./LogicIO")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")
local StringMap = require("../arc/struct/StringMap")
local Strings = require("../arc/util/Strings")
local Vars = require("../Vars")

local InvalidStatement = LStatements.InvalidStatement
local JumpStatement = LStatements.JumpStatement

local LParser = {}
LParser.__index = LParser

type Fields = {
	statements: Seq.Seq,
	chars: buffer,
	-- How many chars there are: chars.length.
	length: number,
	pos: number,
	line: number,
	tok: number,
	privileged: boolean,
}

export type LParser = typeof(setmetatable({} :: Fields, LParser))

local MAX_TOKENS = 16
local tokens: { string } = table.create(MAX_TOKENS, "")
local maxJumps = 500
local opNameChanges = StringMap.of("atan2", "angle", "dst", "len")

type JumpIndex = { jump: any, location: string }

local jumps: { JumpIndex } = {}
local jumpLocations = ObjectIntMap.new()

local NEWLINE, CR, TAB, SPACE, QUOTE, HASH, SEMICOLON, BACKSLASH = 10, 13, 9, 32, 34, 35, 59, 92
local LOWER_N, LOWER_U = 110, 117

function LParser.new(text: string, privileged: boolean): LParser
	local chars, length = JavaString.toChars(text)
	--normalize CRLF and lone-CR line endings to LF in place; avoids extra allocations, and an extra \n is harmless
	for i = 0, length - 1 do
		if buffer.readu16(chars, 2 * i) == CR then
			buffer.writeu16(chars, 2 * i, NEWLINE)
		end
	end
	return setmetatable(
		{
			statements = Seq.new(),
			chars = chars,
			length = length,
			pos = 0,
			line = 0,
			tok = 0,
			privileged = privileged,
		} :: Fields,
		LParser
	)
end

local function at(self: LParser, i: number): number
	return buffer.readu16(self.chars, 2 * i)
end

function LParser.comment(self: LParser)
	--read until \n or eof
	while self.pos < self.length do
		local c = at(self, self.pos)
		self.pos += 1
		if c == NEWLINE then
			break
		end
	end
end

function LParser.error(_self: LParser, message: string): never
	error("RuntimeException: Invalid code. " .. message, 0)
end

local function utf16size(c: number): number
	--see ByteBufferOutput.writeUTF()
	return if c ~= 0 and c < 0x80 then 1 elseif c < 0x800 then 2 else 3
end
LParser.utf16size = utf16size

function LParser.string(self: LParser): string
	local from = self.pos
	local utflen = 0
	local length = self.length

	while true do
		self.pos += 1
		local pos = self.pos
		if pos >= length then
			break
		end
		local c = at(self, pos)
		local next = if pos + 1 < length then at(self, pos + 1) else -1

		--skip over \n, \" and \\ escape sequences
		--this doesn't actually transform the sequences, as that would output invalid characters into Statement fields and break round-trip parsing
		if c == BACKSLASH and (next == LOWER_N or next == QUOTE or next == BACKSLASH) then
			utflen += utf16size(next)
			self.pos += 1 --consume the escaped character too
			continue
		end

		--uXXXX: validate 4 hex digits
		if c == BACKSLASH and next == LOWER_U then
			if pos + 5 >= length then
				self:error("Invalid \\u escape; expected 4 hex digits.")
			end
			local value = 0
			for j = pos + 2, pos + 5 do
				--if any of the digits is invalid, digit() returns -1 and value becomes and stays negative
				local digit = Character.digit(at(self, j), 16)
				value = if value < 0 or digit < 0 then -1 else value * 16 + digit
			end
			if value < 0 then
				self:error("Invalid \\u escape; expected 4 hex digits.")
			end
			utflen += utf16size(value)
			self.pos += 5 --consume u and the 4 hex digits
			continue
		end

		if c == NEWLINE then
			self:error('Missing closing quote " before end of line.')
		elseif c == QUOTE then
			break
		end

		utflen += utf16size(c)
	end

	if self.pos >= length or at(self, self.pos) ~= QUOTE then
		self:error('Missing closing quote " before end of file.')
	end
	if utflen > 65535 then
		self:error("String value too long.")
	end

	self.pos += 1 --move past the closing quote

	return JavaString.fromChars(self.chars, from, self.pos - from)
end

function LParser.token(self: LParser): string
	local from = self.pos

	while self.pos < self.length do
		local c = at(self, self.pos)
		if c == NEWLINE or c == SPACE or c == HASH or c == TAB or c == SEMICOLON or c == QUOTE then
			break
		end
		self.pos += 1
	end

	return JavaString.fromChars(self.chars, from, self.pos - from)
end

-- Apply changes after reading a list of tokens.
function LParser.checkRead(_self: LParser)
	if tokens[1] == "op" then
		--legacy name change
		tokens[2] = opNameChanges:get(tokens[2], tokens[2])
	end
	if tokens[1] == "status" then
		if Vars.content:statusEffect(tokens[3]) ~= nil then
			tokens[3] = "@status-" .. tokens[3]
		end
	end
end

-- Reads the next statement until EOL/EOF.
function LParser.statement(self: LParser)
	local expectNext = false
	self.tok = 0

	while self.pos < self.length do
		local c = at(self, self.pos)
		if self.tok >= MAX_TOKENS then
			self:error("Line too long; may only contain " .. MAX_TOKENS .. " tokens")
		end

		--reached end of line, bail out.
		if c == NEWLINE or c == SEMICOLON then
			break
		end

		if expectNext and c ~= SPACE and c ~= HASH and c ~= TAB then
			self:error("Expected space after string/token.")
		end

		expectNext = false

		if c == HASH then
			self:comment()
			break
		elseif c == QUOTE then
			self.tok += 1
			tokens[self.tok] = self:string()
			expectNext = true
		elseif c ~= SPACE and c ~= TAB then
			self.tok += 1
			tokens[self.tok] = self:token()
			expectNext = true
		else
			self.pos += 1
		end
	end

	--only process lines with at least 1 token
	local tok = self.tok
	if tok > 0 then
		self:checkRead()

		--store jump location, always ends with colon
		if tok == 1 and string.sub(tokens[1], -1) == ":" then
			if jumpLocations.size >= maxJumps then
				self:error("Too many jump locations. Max jumps: " .. maxJumps)
			end
			local label = string.sub(tokens[1], 1, -2)
			if jumpLocations:containsKey(label) then
				self:error('Jump label already defined: "' .. label .. '".')
			end
			jumpLocations:put(label, self.line)
		else
			local jumpLoc = ""
			--clean up jump position before parsing
			local wasJump = tokens[1] == "jump" and tok > 1 and not Strings.canParseInt(tokens[2])
			if wasJump then
				jumpLoc = tokens[2]
				tokens[2] = "-1"
			end

			for i = 2, tok do
				if tokens[i] == "@configure" then
					tokens[i] = "@config"
				end
				if tokens[i] == "configure" then
					tokens[i] = "config"
				end
			end

			local ok, st: any = pcall(LogicIO.read, tokens, tok)
			if not ok then
				--replace invalid statements
				st = InvalidStatement.new()
			end

			--discard misplaced privileged instructions
			if not self.privileged and st ~= nil and st:privileged() then
				st = InvalidStatement.new()
			end

			--store jumps that use labels
			if wasJump and Obj.instanceOf(st, JumpStatement) then
				table.insert(jumps, { jump = st, location = jumpLoc })
			end

			if st ~= nil then
				self.statements:add(st)
			else
				--attempt parsing using custom parser if a match is found; this is for mods
				local LAssembler = (require :: any)("./LAssembler")
				local parser = LAssembler.customParsers:get(tokens[1])
				if parser ~= nil then
					local parsed = parser(table.move(tokens, 1, tok, 1, {}))

					if not self.privileged and parsed ~= nil and parsed:privileged() then
						self.statements:add(InvalidStatement.new())
					else
						self.statements:add(parsed)
					end
				else
					--unparseable statement
					self.statements:add(InvalidStatement.new())
				end
			end
			self.line += 1
		end
	end
end

function LParser.parse(self: LParser): Seq.Seq
	table.clear(jumps)
	jumpLocations:clear()

	while self.pos < self.length and self.line < LExecutor.maxInstructions do
		local c = at(self, self.pos)
		if c == NEWLINE or c == SEMICOLON or c == SPACE then
			self.pos += 1 --skip newlines and spaces
		else
			self:statement()
		end
	end

	--load destination indices
	for _, i in jumps do
		if not jumpLocations:containsKey(i.location) then
			self:error(
				'Undefined jump location: "'
					.. i.location
					.. '". Make sure the jump label exists and is typed correctly.'
			)
		end
		i.jump.destIndex = jumpLocations:get(i.location, -1)
	end

	return self.statements
end

return LParser
