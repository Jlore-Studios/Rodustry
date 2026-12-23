--!strict
-- Rodustry: original file (GPL-3.0).
-- A JSON decoder whose numbers are exact. Lune's serde.decode("json") can read a double one unit in the last place off
-- (it reads "0.9108003665388011" as 0.9108003665388013), and the port is checked against Java's numbers to the bit.
-- Here a number's text goes to Luau's tonumber, which rounds correctly. Use this, not serde, for any JSON whose numbers
-- a test compares: data/upstream, parity/. tests/Json.spec.luau holds the case serde gets wrong.
--
-- Objects decode to tables with string keys, arrays to arrays, and null to nil (inside an array too, so an array with
-- a null has a hole: avoid them where it matters). options.null, if given, is what null decodes to instead, and
-- options.number, if given, decodes each number from its text (tools/content keeps a float's text to read it exact).
-- options.order, if given, is filled with each object's keys in the order the text has them.

local json = {}

export type Options = {
	null: any?,
	number: ((text: string) -> any)?,
	order: { [any]: { string } }?,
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
	local order = options and options.order

	local function fail(what: string): never
		error(`json: {what} at byte {pos}`, 0)
	end

	local function skip()
		pos = string.find(text, "[^ \t\r\n]", pos) or #text + 1
	end

	local value: () -> any

	local function str(): string
		-- pos is at the opening quote.
		local parts = {}
		local i = pos + 1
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
		local c = string.sub(text, pos, pos)
		if c == "{" then
			pos += 1
			local out = {}
			skip()
			if string.sub(text, pos, pos) == "}" then
				pos += 1
				return out
			end
			while true do
				skip()
				if string.sub(text, pos, pos) ~= '"' then
					return fail("expected a key")
				end
				local key = str()
				skip()
				if string.sub(text, pos, pos) ~= ":" then
					return fail("expected ':'")
				end
				pos += 1
				out[key] = value()
				if order then
					order[out] = order[out] or {}
					table.insert(order[out], key)
				end
				skip()
				local sep = string.sub(text, pos, pos)
				pos += 1
				if sep == "}" then
					return out
				elseif sep ~= "," then
					return fail("expected ',' or '}'")
				end
			end
		elseif c == "[" then
			pos += 1
			local out = {}
			local n = 0
			skip()
			if string.sub(text, pos, pos) == "]" then
				pos += 1
				return out
			end
			while true do
				n += 1
				out[n] = value()
				skip()
				local sep = string.sub(text, pos, pos)
				pos += 1
				if sep == "]" then
					return out
				elseif sep ~= "," then
					return fail("expected ',' or ']'")
				end
			end
		elseif c == '"' then
			return str()
		elseif string.sub(text, pos, pos + 3) == "true" then
			pos += 4
			return true
		elseif string.sub(text, pos, pos + 4) == "false" then
			pos += 5
			return false
		elseif string.sub(text, pos, pos + 3) == "null" then
			pos += 4
			return null
		end
		local token = string.match(text, "^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
		local number = token and tonumber(token)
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
