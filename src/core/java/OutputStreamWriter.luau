--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.OutputStreamWriter: a Writer that writes text to a byte stream in a charset, UTF-8 by default. Reader's header
-- says how the character streams translate Java. A char the charset hasn't is "?", as in Java, and so is half of a
-- surrogate pair. The charsets are InputStreamReader's.
--
-- Each string is encoded as it's written, so a surrogate pair written in two halves comes out as "??", where Java's joins
-- them.
local InputStreamReader = require("./InputStreamReader")
local JavaString = require("./JavaString")
local Writer = require("./Writer")

local OutputStreamWriter: any = setmetatable({}, Writer)
OutputStreamWriter.__index = OutputStreamWriter

export type OutputStreamWriter = any

-- Text as bytes with one byte a char, those past max as "?".
local function single(s: string, max: number): string
	return (
		string.gsub(JavaString.getBytes(s), "[\194-\244][\128-\191]*", function(c)
			local code = utf8.codepoint(c)
			-- a char past U+FFFF is two of Java's but one "?"
			return if code <= max then string.char(code) else "?"
		end)
	)
end

local encoders: { [string]: (string) -> string } = {
	["UTF-8"] = JavaString.getBytes,
	["US-ASCII"] = function(s)
		return single(s, 127)
	end,
	["ISO-8859-1"] = function(s)
		return single(s, 255)
	end,
}

function OutputStreamWriter.new(out: any, charset: string?): OutputStreamWriter
	return setmetatable({
		out = out,
		encode = encoders[InputStreamReader.canonicalName(charset)],
		closed = false,
	}, OutputStreamWriter)
end

function OutputStreamWriter.writeString(self: OutputStreamWriter, s: string)
	if self.closed then
		error("IOException: Stream closed", 0)
	end
	if s ~= "" then
		self.out:write(buffer.fromstring(self.encode(s)))
	end
end

function OutputStreamWriter.flush(self: OutputStreamWriter)
	self.out:flush()
end

function OutputStreamWriter.close(self: OutputStreamWriter)
	if not self.closed then
		self.closed = true
		self.out:close()
	end
end

return OutputStreamWriter
