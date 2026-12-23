--!strict
-- Rodustry: original file (GPL-3.0).
-- The words in a processor's code, for the text filter: whoever opens the processor reads its code, and what the code
-- prints shows in the world. A processor is set to its code and links as LogicBlock.compress writes them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local java = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("java")
local Zlib = require(java:WaitForChild("Zlib")) :: any

local Code = {}

-- LogicBlock's maxByteLen, and room for as many links as it takes (6,000, of a name and two shorts), which a player's
-- intent can't fill anyway.
local MOST_CODE = 1024 * 100
local MOST_BYTES = MOST_CODE + 6000 * 40

-- The code in a config of bytes, or nil if it holds none, as a canvas's. Then whether it holds more than a processor
-- takes, which the game would inflate in full before it says so. Then how many bytes were inflated here.
function Code.of(config: buffer): (string?, boolean, number)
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
	return buffer.readstring(bytes, 5, length), false, size
end

-- What a player wrote in code in words of their own: its texts, comments and names, each once, a line for each, and last
-- all its texts in a row, since a processor can print one after another. Numbers and colors (%ff0000) aren't words. As
-- LParser divides code, but it takes code that LParser won't.
function Code.words(code: string): string
	local lines: { string }, seen: { [string]: boolean } = {}, {}
	local texts: { string } = {}
	local function add(word: string)
		if not seen[word] and string.find(word, "%S") ~= nil then
			seen[word] = true
			table.insert(lines, word)
		end
	end
	code = string.gsub(code, "\r", "\n")
	local at = 1
	while at <= #code do
		local first = string.sub(code, at, at)
		if first == "#" then
			local stop = string.find(code, "\n", at, true) or #code + 1
			add(string.sub(code, at + 1, stop - 1))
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
			add(text)
			table.insert(texts, text)
			at = stop + 1
		else
			local word = string.match(code, '^[^%s;#"]+', at)
			if word == nil then
				at += 1
			else
				if tonumber(word) == nil and string.match(word, "^%%%x+$") == nil then
					add(word)
				end
				at += #word
			end
		end
	end
	if #texts > 1 then
		add(table.concat(texts))
	end
	return table.concat(lines, "\n")
end

return Code
