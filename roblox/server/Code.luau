--!strict
-- Rodustry: original file (GPL-3.0).
-- The words in a processor's code, for the text filter: whoever opens the processor reads its code, and what the code
-- prints shows in the world, as its links' names do. A processor is set to its code and links as LogicBlock.compress
-- writes them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local logic = core:WaitForChild("logic")
local JavaEnum = require(core:WaitForChild("java"):WaitForChild("JavaEnum")) :: any
local LogicBlock =
	require(core:WaitForChild("world"):WaitForChild("blocks"):WaitForChild("logic"):WaitForChild("LogicBlock")) :: any
local StringBuilder = require(core:WaitForChild("java"):WaitForChild("StringBuilder")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Zlib = require(core:WaitForChild("java"):WaitForChild("Zlib")) :: any

local Code = {}

-- LogicBlock's maxByteLen and maxLinks, and room for as many links (of a name and two shorts), which a player's intent
-- can't fill anyway.
local MOST_CODE, MOST_LINKS = 1024 * 100, 6000
local MOST_BYTES = MOST_CODE + MOST_LINKS * 40

-- The enums that a statement's fields have (LogicIO).
local ENUMS = {
	"ConditionOp",
	"CutsceneAction",
	"FetchType",
	"LAccess",
	"LLocate",
	"LMarkerControl",
	"LUnitControl",
	"LogicOp",
	"LogicRule",
	"MessageType",
	"QueryShape",
	"RadarSort",
	"RadarTarget",
	"TileLayer",
}

-- The names of the links after the code, as far as there are any whole ones: LogicBuild reads them so. Nil for none.
local function linksOf(bytes: buffer, at: number): { string }?
	local size = buffer.len(bytes)
	if at + 4 > size then
		return nil
	end
	local names: { string } = {}
	local count = math.min(bit32.byteswap(buffer.readu32(bytes, at)), MOST_LINKS)
	at += 4
	while #names < count and at + 2 <= size do
		local length = buffer.readu8(bytes, at) * 256 + buffer.readu8(bytes, at + 1)
		if at + 2 + length + 4 > size then
			break
		end
		table.insert(names, buffer.readstring(bytes, at + 2, length))
		at += 2 + length + 4
	end
	return if #names > 0 then names else nil
end

-- The code in a config of bytes, or nil if it holds none, as a canvas's. Then whether it holds more than a processor
-- takes, which the game would inflate in full before it says so. Then how many bytes were inflated here. Then its links'
-- names, if it has links.
function Code.of(config: buffer): (string?, boolean, number, { string }?)
	local bytes, problem = Zlib.inflatePrefix(config, nil, nil, MOST_BYTES)
	local size = buffer.len(bytes)
	if problem == "too large" then
		return nil, true, size
	elseif size < 5 then
		return nil, false, size
	end
	-- A version, u8, then the code's length, an int as Java writes it, and the code. LogicBuild reads what there is of a
	-- damaged stream too, so its checksum doesn't matter here either.
	local length = bit32.byteswap(buffer.readu32(bytes, 1))
	if length > MOST_CODE then
		return nil, true, size
	elseif 5 + length > size then
		return nil, false, size
	end
	return buffer.readstring(bytes, 5, length), false, size, linksOf(bytes, 5 + length)
end

-- The language's own words but for its variables: the instructions, their operators and options, and the names that a
-- statement has in it when the editor adds it ("result", "x").
local language: { [string]: boolean }? = nil

local function languageOf(): { [string]: boolean }
	local known = language
	if known ~= nil then
		return known
	end
	local words: { [string]: boolean } = {
		-- What LAssembler gives each processor. The other variables are GlobalVars'.
		["@counter"] = true,
		["@ipt"] = true,
		["@links"] = true,
		["@this"] = true,
		["@thisx"] = true,
		["@thisy"] = true,
		["@unit"] = true,
		-- QueryType's, which has more than constants.
		unit = true,
		building = true,
		bullet = true,
	}
	local LogicIO = require(logic:WaitForChild("LogicIO")) :: any
	for _, make in LogicIO.allStatements do
		local out = StringBuilder.new()
		LogicIO.write(make(), out)
		-- Not what a printed text is until the player writes their own.
		for word in string.gmatch((string.gsub(out:toString(), '"[^"]*"', "")), "%S+") do
			words[word] = true
		end
	end
	local display = core:WaitForChild("world"):WaitForChild("blocks"):WaitForChild("logic"):WaitForChild("LogicDisplay")
	local enums: { any } = {
		(require(core:WaitForChild("world"):WaitForChild("meta"):WaitForChild("BlockFlag")) :: any).all,
		(require(core:WaitForChild("ctype"):WaitForChild("ContentType")) :: any).all,
		(require(display) :: any).GraphicsType.all,
	}
	for _, name in ENUMS do
		local enum = require(logic:WaitForChild(name)) :: any
		table.insert(enums, enum.all or JavaEnum.values(enum))
	end
	for _, values in enums do
		for _, value in values do
			words[value.name] = true
		end
	end
	language = words
	return words
end

-- What a link to each block is called, without its number ("message"), and the content it is of.
local linked: { [string]: boolean } = {}
local linkedOf: any, linkedCount: number = nil, 0

local function isLink(word: string): boolean
	local base, number = string.match(word, "^(.-)([1-9]%d*)$")
	if base == nil or number == nil or tonumber(number) :: number > MOST_LINKS or Vars.content == nil then
		return false
	end
	local blocks = Vars.content:blocks()
	if linkedOf ~= Vars.content or linkedCount ~= blocks.size then
		linked, linkedOf, linkedCount = {}, Vars.content, blocks.size
		for _, block in blocks do
			linked[LogicBlock.getLinkName(block)] = true
		end
	end
	return linked[base] == true
end

-- Whether a word outside of texts and comments is one that the language gives, or the game to a link. No @word that isn't
-- there is.
local function given(word: string): boolean
	return languageOf()[word] == true
		or (Vars.logicVars ~= nil and Vars.logicVars.vars:get(word) ~= nil)
		or isLink(word)
end

-- A config with this one's code and other links (LogicBuild.relativeConnections), or nil if it has no code.
function Code.relink(config: buffer, links: any): buffer?
	local code = Code.of(config)
	return if code == nil then nil else LogicBlock.compress(buffer.fromstring(code), links)
end

-- What a player wrote in code in words of their own: its texts, comments and names, each once, a line for each, and last
-- all its texts in a row, since a processor can print one after another. Numbers and colors (%ff0000) aren't words. As
-- LParser divides code, but it takes code that LParser won't. After them the names of its links, which show in the world:
-- a client can give a link any name that begins as the game's does.
--
-- Then the same without the words that the language gives, and the game to links. All words are for the filter to see,
-- and these say whether there is anything new of the player's own among them. What a text or a comment says is always
-- their own.
function Code.words(code: string, links: { string }?): (string, string)
	local lines: { string }, seen: { [string]: boolean } = {}, {}
	local own: { string }, seenOwn: { [string]: boolean } = {}, {}
	local texts: { string } = {}
	local function add(word: string, theirs: boolean)
		if string.find(word, "%S") == nil then
			return
		end
		if not seen[word] then
			seen[word] = true
			table.insert(lines, word)
		end
		if theirs and not seenOwn[word] then
			seenOwn[word] = true
			table.insert(own, word)
		end
	end
	code = string.gsub(code, "\r", "\n")
	local at = 1
	while at <= #code do
		local first = string.sub(code, at, at)
		if first == "#" then
			local stop = string.find(code, "\n", at, true) or #code + 1
			add(string.sub(code, at + 1, stop - 1), true)
			at = stop
		elseif first == '"' then
			-- To the quote that no backslash is before, or the line's end.
			local stop = at + 1
			while stop <= #code do
				local char = string.sub(code, stop, stop)
				if char == '"' or char == "\n" then
					break
				end
				stop += if char == "\\" then 2 else 1
			end
			local text = string.sub(code, at + 1, stop - 1)
			-- A character by its number: \u0041.
			text = string.gsub(text, "\\u(%x%x%x%x)", function(hex: string): string
				local char = tonumber(hex, 16) :: number
				return if char >= 0xd800 and char <= 0xdfff then "?" else utf8.char(char)
			end)
			text = string.gsub(text, "\\n", "\n")
			text = string.gsub(text, '\\(["\\])', "%1")
			add(text, true)
			table.insert(texts, text)
			at = stop + 1
		else
			local word = string.match(code, '^[^%s;#"]+', at)
			if word == nil then
				at += 1
			else
				if tonumber(word) == nil and string.match(word, "^%%%x+$") == nil then
					add(word, not given(word))
				end
				at += #word
			end
		end
	end
	if #texts > 1 then
		add(table.concat(texts), true)
	end
	for _, name in links or ({} :: { string }) do
		if not isLink(name) then
			add(name, true)
		end
	end
	return table.concat(lines, "\n"), table.concat(own, "\n")
end

return Code
