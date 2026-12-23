--!strict
-- Rodustry: original file (GPL-3.0).
-- java.text.MessageFormat, as Arc's TextFormatter uses it: applyPattern reads a pattern as Java's does (its quoting, its
-- braces and its errors), and format puts each argument in its place: text as it is, "null" for nil, a number as the
-- locale's NumberFormat writes it, and anything else by Java's toString (Obj). An index past the arguments stays as
-- "{3}". An element with a type ("{0,number}", "{0,choice,...}") errors "not yet ported": none of upstream's bundles has
-- one.
--
-- The arguments are a Luau array, whose n, if set, counts trailing nils.
local Integer = require("./Integer")
local Locale = require("./Locale")
local NumberFormat = require("./NumberFormat")
local Obj = require("./Obj")

local MessageFormat = {}
MessageFormat.__index = MessageFormat

type Fields = {
	locale: Locale.Locale,
	-- The text around the elements: literals[i] comes before argument indices[i], and the last after them all.
	literals: { string },
	indices: { number },
}
export type MessageFormat = typeof(setmetatable({} :: Fields, MessageFormat))

function MessageFormat.new(pattern: string, locale: Locale.Locale?): MessageFormat
	local self =
		setmetatable({ locale = locale or Locale.getDefault(), literals = { "" }, indices = {} }, MessageFormat)
	self:applyPattern(pattern)
	return self
end

-- The argument's index, from the text between "{" and "}", which has no type.
local function argumentIndex(segment: string): number
	local ok, index = pcall(Integer.parseInt, segment)
	if not ok then
		error(`IllegalArgumentException: can't parse argument number: {segment}`, 0)
	elseif index < 0 then
		error(`IllegalArgumentException: negative argument number: {segment}`, 0)
	end
	return index
end

function MessageFormat.applyPattern(self: MessageFormat, pattern: string)
	local literals: { string } = {}
	local indices: { number } = {}
	local raw: { string } = {}
	local segment: { string } = {}
	-- The part of an element the scan is in: 0 outside one, then its index (1), type (2) and style (3).
	local part = 0
	local inQuote = false
	local braceStack = 0
	local n = #pattern
	local i = 1
	-- The characters that mean something here are ASCII, so reading bytes reads what Java's chars would give.
	while i <= n do
		local ch = string.sub(pattern, i, i)
		if part == 0 then
			if ch == "'" then
				if string.sub(pattern, i + 1, i + 1) == "'" then
					table.insert(raw, ch)
					i += 1
				else
					inQuote = not inQuote
				end
			elseif ch == "{" and not inQuote then
				part = 1
				table.clear(segment)
			else
				table.insert(raw, ch)
			end
		elseif inQuote then
			table.insert(segment, ch)
			if ch == "'" then
				inQuote = false
			end
		elseif ch == "}" and braceStack == 0 then
			local index = argumentIndex(table.concat(segment))
			if part > 1 then
				error("Not yet ported: a MessageFormat element with a type", 0)
			end
			part = 0
			table.insert(literals, table.concat(raw))
			table.clear(raw)
			table.insert(indices, index)
		else
			if ch == "," and part < 3 then
				part += 1
			elseif part == 1 then
				table.insert(segment, ch)
			end
			if ch == "{" then
				braceStack += 1
			elseif ch == "}" then
				braceStack -= 1
			elseif ch == "'" then
				inQuote = true
			end
		end
		i += 1
	end
	if braceStack == 0 and part ~= 0 then
		error("IllegalArgumentException: Unmatched braces in the pattern.", 0)
	end
	table.insert(literals, table.concat(raw))
	self.literals = literals
	self.indices = indices
end

function MessageFormat.format(self: MessageFormat, args: { any }): string
	local count = (args :: any).n or #args
	local out = {}
	for i, index in self.indices do
		table.insert(out, self.literals[i])
		if index >= count then
			table.insert(out, `\{{index}\}`)
			continue
		end
		local arg = args[index + 1]
		if type(arg) == "number" then
			table.insert(out, NumberFormat.getInstance(self.locale):format(arg))
		else
			table.insert(out, Obj.toString(arg))
		end
	end
	table.insert(out, self.literals[#self.literals])
	return table.concat(out)
end

return MessageFormat
