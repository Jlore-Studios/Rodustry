--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.Writer: the base of the port's character output streams. Reader's header says how the character streams
-- translate Java. write(int), write(String), write(String, off, len) and write(char[], off, len) are one method that
-- tells a number (a char), a string and a buffer apart; a subclass defines writeString(s), which they all come to.
local JavaString = require("./JavaString")

local Writer = {}
Writer.__index = Writer

export type Writer = any

-- Whether x is a Writer, or of a subclass of it: Java's instanceof.
function Writer.instanceOf(x: any): boolean
	local class = if type(x) == "table" then getmetatable(x) else nil
	while type(class) == "table" do
		if rawequal(class, Writer) then
			return true
		end
		class = getmetatable(class :: any)
	end
	return false
end

function Writer.writeString(_self: Writer, _s: string)
	error("AbstractMethodError: Writer.writeString", 0)
end

function Writer.write(self: Writer, x: number | string | buffer, off: number?, len: number?)
	if type(x) == "number" then
		local one = buffer.create(2)
		buffer.writeu16(one, 0, x % 0x10000)
		self:writeString(JavaString.fromChars(one, 0, 1))
	elseif type(x) == "string" then
		if off ~= nil and len ~= nil then
			local chars = JavaString.toChars(x)
			x = JavaString.fromChars(chars, off, len)
		end
		self:writeString(x :: string)
	else
		self:writeString(JavaString.fromChars(x, off or 0, len or buffer.len(x) // 2))
	end
end

-- append(CharSequence), which returns the writer.
function Writer.append(self: Writer, s: string): Writer
	self:write(s)
	return self
end

function Writer.flush(_self: Writer) end

function Writer.close(_self: Writer) end

return Writer
