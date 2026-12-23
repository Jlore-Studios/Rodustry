--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/TextFormatter.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: arguments are a Luau array; a MessageFormat stand-in.

-- Used by I18NBundle to replace a pattern's arguments: by java.text.MessageFormat's rules, numbers written for the locale
-- (src/core/java/MessageFormat.luau says what of it is here), or, without useMessageFormat, by a simple form with only
-- {0}, {1} and so on. In both a left brace is doubled to stand for itself, and a single quote is never special.
-- @author davebaol
--
-- The arguments are a Luau array, whose n, if set, counts trailing nils: Java's format(pattern, a, b) is
-- format(pattern, { a, b }).
local Locale = require("../../java/Locale")
local MessageFormat = require("../../java/MessageFormat")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local TextFormatter = {}
TextFormatter.__index = TextFormatter

export type TextFormatter = typeof(setmetatable({} :: { messageFormat: MessageFormat.MessageFormat? }, TextFormatter))

function TextFormatter.new(locale: Locale.Locale, useMessageFormat: boolean): TextFormatter
	return setmetatable(
		{ messageFormat = if useMessageFormat then MessageFormat.new("", locale) else nil },
		TextFormatter
	)
end

-- The pattern as MessageFormat reads it: each quote doubled, and each two braces in a row as one in quotes.
local function replaceEscapeChars(pattern: string): string
	local out = {}
	local i, n = 1, #pattern
	while i <= n do
		local ch = string.sub(pattern, i, i)
		if ch == "'" then
			table.insert(out, "''")
		elseif ch == "{" then
			local j = i + 1
			while j <= n and string.sub(pattern, j, j) == "{" do
				j += 1
			end
			local escaped = (j - i) // 2
			if escaped > 0 then
				table.insert(out, "'" .. string.rep("{", escaped) .. "'")
			end
			if (j - i) % 2 ~= 0 then
				table.insert(out, "{")
			end
			i = j - 1
		else
			table.insert(out, ch)
		end
		i += 1
	end
	return table.concat(out)
end

-- Java's char at byte i of a UTF-8 string, for an error's message.
local function charAt(s: string, i: number): string
	return string.match(s, "^[^\128-\191][\128-\191]*", i) or string.sub(s, i, i)
end

local function simpleFormat(pattern: string, args: { any }): string
	local count = (args :: any).n or #args
	local out = {}
	local placeholder = -1
	local n = #pattern
	local i = 1
	while i <= n do
		local ch = string.sub(pattern, i, i)
		if placeholder < 0 then -- processing constant part
			if ch ~= "{" then
				table.insert(out, ch)
			elseif string.sub(pattern, i + 1, i + 1) == "{" then
				table.insert(out, ch) -- handle escaped '{'
				i += 1
			else
				placeholder = 0 -- switch to placeholder part
			end
		elseif ch == "}" then
			if placeholder >= count then
				error(`IllegalArgumentException: Argument index out of bounds: {placeholder}`, 0)
			elseif string.sub(pattern, i - 1, i - 1) == "{" then
				error("IllegalArgumentException: Missing argument index after a left curly brace", 0)
			end
			table.insert(out, Obj.toString(args[placeholder + 1]))
			placeholder = -1 -- switch to constant part
		else
			local digit = string.byte(ch) - 48
			if digit < 0 or digit > 9 then
				error(`IllegalArgumentException: Unexpected '{charAt(pattern, i)}' while parsing argument index`, 0)
			end
			placeholder = Num.int32(placeholder * 10 + digit)
		end
		i += 1
	end
	if placeholder >= 0 then
		error("IllegalArgumentException: Unmatched braces in the pattern.", 0)
	end
	return table.concat(out)
end

function TextFormatter.format(self: TextFormatter, pattern: string, args: { any }): string
	local messageFormat = self.messageFormat
	if messageFormat ~= nil then
		messageFormat:applyPattern(replaceEscapeChars(pattern))
		return messageFormat:format(args)
	end
	return simpleFormat(pattern, args)
end

return TextFormatter
