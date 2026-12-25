--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/Writes.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: b's forms are one method; errors aren't wrapped; see below.
--
-- A wrapper for DataOutput with more concise method names and no IOExceptions.
--
-- The translation:
-- - output is any DataOutput: a DataOutputStream (src/core/java), or an object with its methods.
-- - b(int), b(byte[]) and b(byte[], offset, length) are one method, b(x, offset?, length?), that tells a number (a
--   byte: its low 8 bits are written) from a buffer (a byte[], as src/core/java/InputStream.luau's header says).
-- - l takes a long as hi, lo (Long.luau). f takes a float (the number is rounded to one) and d a double.
-- - str takes a Luau string (src/core/java/JavaString.luau says how it is read as Java's chars); nil errors
--   NullPointerException, as Java's does.
-- - Java catches each IOException and throws a RuntimeException around it. Luau's errors aren't checked, so the
--   output's error passes through as it is ("UTFDataFormatException: ..."), without the wrapper.
-- - close() closes output if it has a close method, Java's `instanceof Closeable`.
local Writes = {}
Writes.__index = Writes

export type Writes = typeof(setmetatable({} :: { output: any }, Writes))

function Writes.new(output: any): Writes
	return setmetatable({ output = output }, Writes)
end

-- Deprecated: use the constructor instead.
function Writes.get(output: any): Writes
	return Writes.new(output)
end

-- Writes a long, as hi, lo.
function Writes.l(self: Writes, hi: number, lo: number)
	self.output:writeLong(hi, lo)
end

-- Writes an int.
@native
function Writes.i(self: Writes, i: number)
	self.output:writeInt(i)
end

-- b(i) writes a byte; b(array) writes the bytes of a buffer, and b(array, offset, length) length of them from offset.
@native
function Writes.b(self: Writes, i: number | buffer, offset: number?, length: number?)
	if type(i) == "number" then
		self.output:writeByte(i)
		return
	end
	self.output:write(i, offset or 0, length or buffer.len(i))
end

-- Writes a boolean, as a byte.
@native
function Writes.bool(self: Writes, b: boolean)
	self:b(if b then 1 else 0)
end

-- Writes a short.
@native
function Writes.s(self: Writes, i: number)
	self.output:writeShort(i)
end

-- Writes a float.
@native
function Writes.f(self: Writes, f: number)
	self.output:writeFloat(f)
end

-- Writes a double.
function Writes.d(self: Writes, d: number)
	self.output:writeDouble(d)
end

-- Writes a string (UTF).
function Writes.str(self: Writes, str: string?)
	self.output:writeUTF(str)
end

function Writes.close(self: Writes)
	local output = self.output
	if type(output) == "table" and type(output.close) == "function" then
		output:close()
	end
end

return Writes
