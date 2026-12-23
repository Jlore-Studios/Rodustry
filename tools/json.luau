--!strict
-- Rodustry: original file (GPL-3.0).
-- A JSON decoder whose numbers are exact. Lune's serde.decode("json") can read a double one unit in the last place off
-- (it reads "0.9108003665388011" as 0.9108003665388013), and the port is checked against Java's numbers to the bit.
-- Here a number of up to 15 digits goes to Luau's tonumber, and a longer one to the port's own parser, since Windows'
-- tonumber can be a unit off too (FloatingDecimal says how). Use this, not serde, for any JSON whose numbers
-- a test compares: data/upstream, parity/. tests/Json.spec.luau holds the case serde gets wrong.
--
-- Objects decode to tables with string keys, arrays to arrays, and null to nil (inside an array too, so an array with
-- a null has a hole: avoid them where it matters). options.null, if given, is what null decodes to instead, and
-- options.number, if given, decodes each number from its text (tools/content keeps a float's text to read it exact).

local FloatingDecimal = require("../src/core/java/FloatingDecimal")

local json = {}

export type Options = {
	null: any?,
	number: ((text: string) -> any)?,
}

local ESCAPES: { [string]: string } = {
	['"'] = '"',
	["\\"] = "\\",
	["/"] = "/",
	b = "\b",
	f = "\f",
	n = "\n",
	r = "\r",
	t = "\t",
}

function json.decode(text: string, options: Options?): any
	local pos = 1
	local null = options and options.null
	local numberOf = options and options.number

	local function fail(what: string): never
		error(`json: {what} at byte {pos}`, 0)
	end

	-- Past white space, which most places have none of.
	local function skip()
		local byte = string.byte(text, pos)
		if byte == 32 or byte == 10 or byte == 13 or byte == 9 then
			pos = string.find(text, "[^ \t\r\n]", pos) or #text + 1
		end
	end

	local value: () -> any

	local function str(): string
		-- pos is at the opening quote.
		local i = pos + 1
		local first = string.find(text, '["\\]', i)
		if first ~= nil and string.byte(text, first) == 34 then
			-- No escapes, as in nearly all of them.
			pos = first + 1
			return string.sub(text, i, first - 1)
		end
		local parts = {}
		while true do
			local stop = string.find(text, '["\\]', i)
			if stop == nil then
				return fail("unterminated string")
			end
			table.insert(parts, string.sub(text, i, stop - 1))
			if string.sub(text, stop, stop) == '"' then
				pos = stop + 1
				return table.concat(parts)
			end
			local esc = string.sub(text, stop + 1, stop + 1)
			if esc == "u" then
				local code = tonumber(string.sub(text, stop + 2, stop + 5), 16)
				if code == nil then
					return fail("bad \\u escape")
				end
				local nextAt = stop + 6
				if code >= 0xd800 and code <= 0xdbff and string.sub(text, nextAt, nextAt + 1) == "\\u" then
					local low = tonumber(string.sub(text, nextAt + 2, nextAt + 5), 16)
					if low and low >= 0xdc00 and low <= 0xdfff then
						code = 0x10000 + (code - 0xd800) * 0x400 + (low - 0xdc00)
						nextAt += 6
					end
				end
				table.insert(parts, utf8.char(code))
				i = nextAt
			else
				local ch = ESCAPES[esc]
				if ch == nil then
					return fail("bad escape")
				end
				table.insert(parts, ch)
				i = stop + 2
			end
		end
	end

	value = function(): any
		skip()
		local c = string.byte(text, pos)
		if c == 34 then -- "
			return str()
		elseif c == 123 then -- {
			pos += 1
			local out = {}
			skip()
			if string.byte(text, pos) == 125 then -- }
				pos += 1
				return out
			end
			while true do
				skip()
				if string.byte(text, pos) ~= 34 then
					return fail("expected a key")
				end
				local key = str()
				skip()
				if string.byte(text, pos) ~= 58 then -- :
					return fail("expected ':'")
				end
				pos += 1
				out[key] = value()
				skip()
				local sep = string.byte(text, pos)
				pos += 1
				if sep == 125 then
					return out
				elseif sep ~= 44 then -- ,
					return fail("expected ',' or '}'")
				end
			end
		elseif c == 91 then -- [
			pos += 1
			local out = {}
			local n = 0
			skip()
			if string.byte(text, pos) == 93 then -- ]
				pos += 1
				return out
			end
			while true do
				n += 1
				out[n] = value()
				skip()
				local sep = string.byte(text, pos)
				pos += 1
				if sep == 93 then
					return out
				elseif sep ~= 44 then
					return fail("expected ',' or ']'")
				end
			end
		elseif c == 116 and string.sub(text, pos, pos + 3) == "true" then
			pos += 4
			return true
		elseif c == 102 and string.sub(text, pos, pos + 4) == "false" then
			pos += 5
			return false
		elseif c == 110 and string.sub(text, pos, pos + 3) == "null" then
			pos += 4
			return null
		end
		local token = string.match(text, "^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
		local number = token and tonumber(token)
		if number ~= nil and #(token :: string) > 15 then
			number = FloatingDecimal.parseDouble(token :: string)
		end
		if token == nil or number == nil then
			return fail("unexpected input")
		end
		pos += #token
		if numberOf then
			return numberOf(token)
		end
		return number
	end

	local result = value()
	skip()
	if pos <= #text then
		fail("trailing input")
	end
	return result
end

return table.freeze(json)
