--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LStatement.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but the editor's UI and bundle text.

-- A statement is an intermediate representation of an instruction, to be used mostly in UI. Contains all relevant
-- variable information. Its kinds are in LStatements.
--
-- The translation: build(Table) is buildTable, and build(LAssembler) keeps its name. A class's simpleName field is
-- Java's getClass().getSimpleName().
--
-- Partial (port/status.json), each missing path erroring "not yet ported": the logic editor's UI (buildTable and the
-- layout helpers under it, setupUI and saveUI doing nothing as upstream's do) comes with the logic editor (M16), and
-- bundle() and localizedName() with Core.bundle.
local Align = require("../arc/util/Align")
local Character = require("../java/Character")
local IntMap = require("../arc/struct/IntMap")
local JavaString = require("../java/JavaString")
local LCategory = require("./LCategory")
local ObjectMap = require("../arc/struct/ObjectMap")
local StringBuilder = require("../java/StringBuilder")
local Strings = require("../arc/util/Strings")

local LStatement: { [string]: any } = { simpleName = "LStatement" }
LStatement.__index = LStatement

export type LStatement = any

local function notPorted(what: string): never
	error(`LStatement: not yet ported ({what})`, 3)
end

LStatement.nameToAlign = ObjectMap.of(
	"center",
	Align.center,
	"top",
	Align.top,
	"bottom",
	Align.bottom,
	"left",
	Align.left,
	"right",
	Align.right,
	"topLeft",
	Align.topLeft,
	"topRight",
	Align.topRight,
	"bottomLeft",
	Align.bottomLeft,
	"bottomRight",
	Align.bottomRight
)
LStatement.alignToName = IntMap.new()

LStatement.nameToAlign:each(function(k, v)
	LStatement.alignToName:put(v, k)
end)

function LStatement.buildTable(_self: LStatement, _table: any)
	notPorted("the logic editor, M16")
end

function LStatement.build(self: LStatement, _builder: any): any
	error(`AbstractMethodError: {self.simpleName}.build`, 2)
end

function LStatement.category(_self: LStatement): any
	return LCategory.unknown
end

function LStatement.copy(self: LStatement): LStatement?
	local build = StringBuilder.new()
	self:write(build)
	--assume privileged when copying, because there's no way privileged instructions can appear here anyway, and the instructions get validated on load anyway
	local LAssembler = (require :: any)("./LAssembler")
	local read = LAssembler.read(build:toString(), true)
	return if read.size == 0 then nil else read:first()
end

function LStatement.useWrapping(_self: LStatement): boolean
	return true
end

function LStatement.hidden(_self: LStatement): boolean
	return false
end

-- Privileged instructions are only allowed in world processors.
function LStatement.privileged(_self: LStatement): boolean
	return false
end

-- If true, this statement is considered useless with privileged processors and is not allowed in them.
function LStatement.nonPrivileged(_self: LStatement): boolean
	return false
end

local NEWLINE, TAB, SPACE, QUOTE, HASH, SEMICOLON, BACKSLASH = 10, 9, 32, 34, 35, 59, 92
local LOWER_N, LOWER_U, LOWER_S, UNDERSCORE, APOSTROPHE = 110, 117, 115, 95, 39

-- True if the 4 characters at value[from..from+3] are all hex digits.
local function isHex(chars: buffer, from: number): boolean
	for i = from, from + 3 do
		if Character.digit(buffer.readu16(chars, 2 * i), 16) == -1 then
			return false
		end
	end
	return true
end

-- Sanitizes variable input strings from text fields into values that will not break logic parsing.
function LStatement.sanitize(value: string): string
	local chars, length = JavaString.toChars(value)
	local function at(i: number): number
		return buffer.readu16(chars, 2 * i)
	end
	if length == 0 then
		return "null"
	elseif length == 1 then
		local c = at(0)
		if c == QUOTE or c == SEMICOLON or c == SPACE or c == NEWLINE or c == TAB or c == HASH then
			return "invalid"
		end
		return value
	end

	local res = StringBuilder.new(length)
	if at(0) == QUOTE and at(length - 1) == QUOTE then
		res:appendChar(QUOTE)
		--escape characters that would otherwise break out of the string or corrupt it.
		local i = 1
		while i < length - 1 do
			local c = at(i)
			--exception: allow escape sequences in strings: \n, \", \\, uXXXX
			if c == BACKSLASH and i + 1 < length - 1 then
				local next = at(i + 1)
				if next == QUOTE or next == BACKSLASH or next == LOWER_N then
					res:appendChar(c):appendChar(next)
					i += 2 --consumed the escape target too
					continue
				elseif next == LOWER_U and i + 5 < length - 1 and isHex(chars, i + 2) then
					res:append(value, i, i + 6)
					i += 6 --consumed u and the 4 hex digits too
					continue
				end
			end
			if c == QUOTE then
				res:append('\\"')
			elseif c == BACKSLASH then
				res:append("\\\\")
			elseif c == NEWLINE then
				res:append("\\n")
			else
				res:appendChar(c)
			end
			i += 1
		end
		res:appendChar(QUOTE)
	else
		--otherwise, strip out/replace anything the tokenizer would treat as a delimiter or
		--comment start for an unquoted token: semicolons, spaces, quotes, tabs, newlines and '#'
		for i = 0, length - 1 do
			local c = at(i)
			if c == SEMICOLON then
				c = LOWER_S
			elseif c == QUOTE then
				c = APOSTROPHE
			elseif c == SPACE or c == TAB or c == NEWLINE or c == HASH then
				c = UNDERSCORE
			end
			res:appendChar(c)
		end
	end
	return res:toString()
end

function LStatement.bundle(_key: any): string
	return notPorted("Core.bundle")
end

function LStatement.afterRead(_self: LStatement) end

function LStatement.write(self: LStatement, builder: StringBuilder.StringBuilder)
	local LogicIO = (require :: any)("./LogicIO")
	LogicIO.write(self, builder)
end

function LStatement.setupUI(_self: LStatement) end

function LStatement.saveUI(_self: LStatement) end

-- The class names are ASCII, so Java's toLowerCase(Locale.ROOT) of one is string.lower.
function LStatement.typeName(self: LStatement): string
	return (string.gsub(self.simpleName, "Statement", ""))
end

function LStatement.statementKey(self: LStatement): string
	return string.lower(self:typeName())
end

function LStatement.localizedName(_self: LStatement): string
	return notPorted("Core.bundle")
end

function LStatement.name(self: LStatement): string
	return Strings.insertSpaces(self:typeName())
end

return LStatement
