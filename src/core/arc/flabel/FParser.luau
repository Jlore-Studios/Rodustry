--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/FParser.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a text is a string, whose indices count UTF-16 units.

-- Utility class to parse tokens from a FLabel.
local FConfig = require("./FConfig")
local JavaEnum = require("../../java/JavaEnum")
local JavaString = require("../../java/JavaString")
local Num = require("../../java/Num")
local Pattern = require("../../java/Pattern")
local Seq = require("../struct/Seq")
local Strings = require("../util/Strings")

local f32 = Num.f32

local FParser = {}

local resetReplacement: string? = nil
-- Handles separating the parameters from the effect name
local parameterParser = Pattern.compile("(\\w+)(?:=([;:?=^_ #-'*-..\\w]+))?", Pattern.CASE_INSENSITIVE)

local TokenCategory = table.freeze({
	wait = JavaEnum.value("wait", 0),
	speed = JavaEnum.value("speed", 1),
	color = JavaEnum.value("color", 2),
	variable = JavaEnum.value("variable", 3),
	event = JavaEnum.value("event", 4),
	reset = JavaEnum.value("reset", 5),
	skip = JavaEnum.value("skip", 6),
	effectStart = JavaEnum.value("effectStart", 7),
	effectEnd = JavaEnum.value("effectEnd", 8),
})
FParser.TokenCategory = TokenCategory

-- The enum InternalToken, whose constants a name finds: its name, then its category.
local INTERNAL_TOKENS = {
	{ "wait", TokenCategory.wait },
	{ "speed", TokenCategory.speed },
	{ "slower", TokenCategory.speed },
	{ "slow", TokenCategory.speed },
	{ "normal", TokenCategory.speed },
	{ "fast", TokenCategory.speed },
	{ "faster", TokenCategory.speed },
	{ "color", TokenCategory.color },
	{ "clearcolor", TokenCategory.color },
	{ "endcolor", TokenCategory.color },
	{ "var", TokenCategory.variable },
	{ "event", TokenCategory.event },
	{ "reset", TokenCategory.reset },
	{ "skip", TokenCategory.skip },
} :: { { any } }

-- InternalToken.fromName(name).category, or nil.
local function internalCategory(name: string): any
	for _, token in INTERNAL_TOKENS do
		if JavaString.equalsIgnoreCase(name, token[1]) then
			return token[2]
		end
	end
	return nil
end

-- Container representing a token, parsed parameters and its position in text.
local TokenEntry = {}
TokenEntry.__index = TokenEntry
FParser.TokenEntry = TokenEntry

export type TokenEntry = any

function TokenEntry.new(
	token: string,
	category: any,
	index: number,
	floatValue: number,
	stringValue: string?
): TokenEntry
	return setmetatable({
		token = token,
		category = category,
		index = index,
		floatValue = floatValue,
		stringValue = stringValue,
		effect = nil :: any,
	}, TokenEntry)
end

function TokenEntry.compareTo(self: TokenEntry, o: TokenEntry): number
	return if self.index < o.index then -1 elseif self.index > o.index then 1 else 0
end

local OPEN, CLOSE = string.byte("{"), string.byte("}")
local SQUARE_OPEN, SQUARE_CLOSE = string.byte("["), string.byte("]")
local BACKSLASH = string.byte("\\")

-- s.split(";"): the parts, without the empty ones at the end.
local function split(s: string): { string }
	local parts = string.split(s, ";")
	while #parts > 0 and parts[#parts] == "" do
		table.remove(parts)
	end
	return parts
end

-- s.split(";")[0]
local function firstOf(s: string): string
	local parts = split(s)
	if #parts == 0 then
		error("ArrayIndexOutOfBoundsException: Index 0 out of bounds for length 0", 0)
	end
	return parts[1]
end

-- text.indexOf('=') as the length of what comes before it.
local function beforeEquals(text: string): string
	return string.sub(text, 1, (string.find(text, "=", 1, true) :: number) - 1)
end

-- Calls handler(from, to) for every token of the text's units, which is between from and to.
local function parseAllTokens(units: buffer, length: number, handler: (number, number) -> ())
	local i = 0
	while i < length do
		local c = buffer.readu16(units, i * 2)
		if c == BACKSLASH then
			-- escaped token, skip and continue
			i += 2
			continue
		end

		local stop = if c == SQUARE_OPEN then SQUARE_CLOSE elseif c == OPEN then CLOSE else nil
		if stop ~= nil then
			for j = i + 1, length - 1 do
				local other = buffer.readu16(units, j * 2)
				-- nested tokens, do not parse
				if other == c then
					break
				elseif other == stop then
					-- found token end!
					handler(i + 1, j)
					i = j
					break
				end
			end
		end
		i += 1
	end
end

-- replacer(token, position) gives what a token in braces becomes, or nil to leave it.
local function baseParse(label: any, replacer: (string, number) -> string?)
	-- toChars gives a buffer that the next call may use again
	local chars, length = JavaString.toChars(label:getText())
	local units = buffer.create(length * 2)
	buffer.copy(units, 0, chars, 0, length * 2)
	local result: { string } = {}

	local lastIndex = 0
	local afterIndex = 0

	-- TODO this is broken with nested tokens, e.g. {[red]death}
	parseAllTokens(units, length, function(from, to)
		local text = JavaString.fromChars(units, from, to - from)
		local replacement = if buffer.readu16(units, (from - 1) * 2) == OPEN
			then replacer(text, from + afterIndex)
			else "[" .. text .. "]"
		afterIndex -= (to - from + 2)

		-- append prev text
		table.insert(result, JavaString.fromChars(units, lastIndex, from - 1 - lastIndex))

		if replacement == nil then
			-- no variable or text with this name, just append everything
			table.insert(result, "{" .. text .. "}")
		else
			-- otherwise append the replaced text
			table.insert(result, replacement)
		end

		lastIndex = to + 1
	end)

	-- append remaining text
	table.insert(result, JavaString.fromChars(units, lastIndex, length - lastIndex))

	-- update label text
	label:setText(table.concat(result))
end

local function parseReplacements(label: any)
	baseParse(label, function(text): string?
		local replacement: string? = nil

		if JavaString.length(text) > 1 and JavaString.substring(text, 1, 2) == "$" then -- variable
			local varname = JavaString.substring(text, 1)
			if label:getTypingListener() ~= nil then
				replacement = label:getTypingListener():replaceVariable(varname)
			end

			-- If replacement is nil, get value from maps.
			if replacement == nil then
				replacement = label:getVariables():get(varname)
			end

			-- If replacement is still nil, get value from global scope
			if replacement == nil then
				replacement = FConfig.globalVars:get(varname)
			end
		elseif text == "/color" then -- end color
			replacement = "[#" .. label:getClearColor():toString() .. "]"
		elseif text == "reset" then -- reset
			replacement = (resetReplacement :: string) .. label:getDefaultToken()
		end

		return replacement
	end)
end

local function parseRegularTokens(label: any)
	baseParse(label, function(text, index): string?
		local floatValue = 0
		local stringValue: string? = nil
		local effect: any = nil
		local indexOffset = 0

		local params = parameterParser:matcher(text)
		local paramsString: string? = if params:find() then params:group(2) else nil
		local hasParams = paramsString ~= nil
		local textNoParams = if hasParams then beforeEquals(text) else text

		local tokenCategory = TokenCategory.event
		local internal = internalCategory(textNoParams)
		if internal == nil then
			if FConfig.effects:containsKey(textNoParams) then
				tokenCategory = TokenCategory.effectStart
			elseif textNoParams ~= "" and FConfig.effects:containsKey(JavaString.substring(textNoParams, 1)) then
				tokenCategory = TokenCategory.effectEnd
			end
		else
			tokenCategory = internal
		end

		local perChar = FConfig.defaultSpeedPerChar
		if tokenCategory == TokenCategory.wait then
			floatValue = if hasParams
				then Strings.parseFloat(firstOf(paramsString :: string), FConfig.defaultWaitValue)
				else FConfig.defaultWaitValue
		elseif tokenCategory == TokenCategory.event then
			-- use the entire parameter list as a string
			-- if there isn't any params, use the raw token text (usually {event})
			stringValue = if hasParams then paramsString else text
			indexOffset = -1
		elseif tokenCategory == TokenCategory.speed then
			if textNoParams == "speed" then
				floatValue =
					f32(perChar / (if hasParams then Strings.parseFloat(firstOf(paramsString :: string), 1) else 1))
			elseif textNoParams == "slower" then
				floatValue = f32(perChar / 0.5)
			elseif textNoParams == "slow" then
				floatValue = f32(perChar / f32(0.667))
			elseif textNoParams == "normal" then
				floatValue = perChar
			elseif textNoParams == "fast" then
				floatValue = f32(perChar / 2)
			elseif textNoParams == "faster" then
				floatValue = f32(perChar / 4)
			end
		elseif tokenCategory == TokenCategory.effectStart then
			effect = FConfig.effects:get(textNoParams)()
			if paramsString ~= nil then
				-- if parsing fails for a parameter, stop parsing entirely
				-- any parameters successfully parsed beforehand will stay
				pcall(effect.applyParams, effect, split(paramsString))
			end
			effect.endToken = "/" .. textNoParams
		end

		local entry = TokenEntry.new(textNoParams, tokenCategory, index + indexOffset - 1, floatValue, stringValue)
		entry.effect = effect
		label.tokenEntries:add(entry)

		return "{" .. text .. "}"
	end)
end

-- Java then goes through the square tokens too, and does nothing with them.
local function stripTokens(label: any)
	baseParse(label, function(): string?
		return ""
	end)
end

-- Returns the replacement string intended to be used on {RESET} tokens.
local function getResetReplacement(): string
	local tokens = Seq.new()
	FConfig.effects:keys():toSeq(tokens)
	tokens:replace(function(m: string): string
		return "/" .. m
	end)
	tokens:add("clear")
	tokens:add("normal")

	local sb = {}
	for _, token in tokens do
		table.insert(sb, "{" .. token .. "}")
	end
	return table.concat(sb)
end

-- Parses all tokens from the given FLabel.
function FParser.parseTokens(label: any)
	-- Compile patterns if necessary
	if resetReplacement == nil or FConfig.dirtyEffectMaps then
		resetReplacement = getResetReplacement()
		FConfig.dirtyEffectMaps = false
	end

	-- Adjust and check markup color
	if label.forceMarkupColor then
		label:getFontCache():getFont():getData().markupEnabled = true
	end

	-- Remove any previous entries
	label.tokenEntries:clear()

	-- Parse all tokens with text replacements, namely color and var.
	parseReplacements(label)

	-- wait / event / speed / effect start / effect end

	-- Parse all regular tokens and properly register them
	parseRegularTokens(label)

	-- remove everything

	-- Parse color markups and register SKIP tokens
	stripTokens(label)

	-- Sort token entries
	label.tokenEntries:sort()
	label.tokenEntries:reverse()
end

return table.freeze(FParser)
