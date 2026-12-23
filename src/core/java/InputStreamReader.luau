--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.InputStreamReader: a Reader of a byte stream's text. Reader's header says how the character streams translate
-- Java.
--
-- new(in, charset?) takes the charset's name, UTF-8 by default, as Java's is since 18. UTF-8 decodes as Java's does,
-- U+FFFD for each malformed sequence (JavaString.decodeUtf8); US-ASCII has U+FFFD for each byte past 127, and ISO-8859-1
-- each byte as its char. Another charset errors: "not yet ported" for the ones Java always has (the UTF-16s), and
-- Java's UnsupportedEncodingException for the rest.
--
-- The first read takes every byte the stream has. Java takes 8192 at a time, which shows only to code that goes on
-- reading the stream under a reader; upstream has none.
local JavaString = require("./JavaString")
local Reader = require("./Reader")
local StringReader = require("./StringReader")

local InputStreamReader = setmetatable({}, Reader)
InputStreamReader.__index = InputStreamReader

export type InputStreamReader = any

local decoders: { [string]: (string) -> string } = {
	["UTF-8"] = JavaString.decodeUtf8,
	["US-ASCII"] = function(bytes)
		return (string.gsub(bytes, "[\128-\255]", utf8.char(0xfffd)))
	end,
	["ISO-8859-1"] = function(bytes)
		return (string.gsub(bytes, "[\128-\255]", function(c)
			return utf8.char(string.byte(c))
		end))
	end,
}

-- Java's names for each charset beside its own, in capitals, since Java ignores their case.
local ALIASES: { [string]: string } = {}
local names: { [string]: string } = {
	["UTF-8"] = "UTF8 UNICODE-1-1-UTF-8",
	["US-ASCII"] = "IBM367 CSASCII ISO_646.IRV:1991 ISO646-US 646 US ANSI_X3.4-1986 CP367 ISO-IR-6 ASCII "
		.. "ISO_646.IRV:1983 ANSI_X3.4-1968 ASCII7",
	["ISO-8859-1"] = "8859_1 ISO_8859-1 L1 819 ISO8859_1 ISO_8859-1:1987 ISO-IR-100 ISO8859-1 LATIN1 IBM819 "
		.. "CSISOLATIN1 ISO_8859_1 CP819 IBM-819",
}
for name, aliases in names do
	for _, alias in string.split(aliases, " ") do
		ALIASES[alias] = name
	end
end

-- Java's name for a charset known by any of its names, UTF-8 for nil. Errors for one the port hasn't.
function InputStreamReader.canonicalName(charset: string?): string
	local name = string.upper(charset or "UTF-8")
	name = ALIASES[name] or name
	if decoders[name] == nil then
		if string.sub(name, 1, 4) == "UTF-" then
			error(`Not yet ported: the charset {charset}`, 0)
		end
		error(`UnsupportedEncodingException: {charset}`, 0)
	end
	return name
end

-- The bytes, a Luau string, as text in the charset: Java's new String(bytes, charset).
function InputStreamReader.decode(bytes: string, charset: string?): string
	return decoders[InputStreamReader.canonicalName(charset)](bytes)
end

function InputStreamReader.new(in_: any, charset: string?): InputStreamReader
	-- Java looks the charset up here.
	InputStreamReader.canonicalName(charset)
	return setmetatable({ in_ = in_, charset = charset, closed = false }, InputStreamReader) :: any
end

function InputStreamReader.read(self: InputStreamReader, cbuf: buffer?, off: number?, len: number?): number
	if self.closed then
		error("IOException: Stream closed", 0)
	end
	local text = self.text
	if text == nil then
		text = StringReader.new(InputStreamReader.decode(buffer.tostring(self.in_:readAllBytes()), self.charset))
		self.text = text
	end
	return text:read(cbuf, off, len)
end

function InputStreamReader.close(self: InputStreamReader)
	if not self.closed then
		self.closed = true
		self.in_:close()
	end
end

return InputStreamReader
