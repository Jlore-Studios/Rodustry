--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays data/upstream/vectors/io.json, tools/extract/Vectors.java's io(), against the port's streams (src/core/java)
-- and Arc's io classes (src/core/arc/util/io). The specs of Writes, Reads, the zlib streams and Streams share it.
-- - A write script runs its calls on a Writes over a DataOutputStream over a ReusableByteOutStream. After each call,
--   the stream's size(), the byte count and the capacity must be Java's, and so must the error a call raised. At the
--   end the bytes must be Java's (their SHA-256, for many).
-- - A read script runs its calls on a Reads over a DataInputStream over a CounterInputStream over a
--   ReusableByteInStream. Each result or error must be Java's, and after each call so must the counter's count, the
--   bytes left and the position. A zlib script reads through an InflaterInputStream instead; there the count is
--   checked until the first error, as Java's stream hands out what it inflated before the bad bytes and the port's
--   inflates all at once, and a ZipException's message is Zlib's own.
-- An error must be Java's exception and message, exactly; where Reads or Writes wrapped an IOException, the
-- IOException's (Vectors.java's ioErr). Every Java result is encoded as Vectors.java wrote it: a long and a double as
-- 16 hex digits, a float as its bits, bytes as hex. NaNs match any NaN.

local fs = require("@lune/fs")
local calls = require("./calls")
local json = require("../tools/json")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local CounterInputStream = require("../src/core/arc/util/io/CounterInputStream")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local InflaterInputStream = require("../src/core/java/InflaterInputStream")
local Long = require("../src/core/java/Long")
local Reads = require("../src/core/arc/util/io/Reads")
local ReusableByteInStream = require("../src/core/arc/util/io/ReusableByteInStream")
local ReusableByteOutStream = require("../src/core/arc/util/io/ReusableByteOutStream")
local Streams = require("../src/core/arc/util/io/Streams")
local Writes = require("../src/core/arc/util/io/Writes")

local io = {}

io.vectors = json.decode(fs.readFile("data/upstream/vectors/io.json"))

local scratch = buffer.create(8)

-- The bytes of a hex string.
function io.unhex(h: string): buffer
	local b = buffer.create(#h // 2)
	for i = 0, #h // 2 - 1 do
		buffer.writeu8(b, i, tonumber(string.sub(h, 2 * i + 1, 2 * i + 2), 16) :: number)
	end
	return b
end

-- A buffer's bytes as hex.
function io.hex(b: buffer): string
	local parts = table.create(buffer.len(b))
	for i = 0, buffer.len(b) - 1 do
		parts[i + 1] = string.format("%02x", buffer.readu8(b, i))
	end
	return table.concat(parts)
end

local function double(hex: string): number
	local hi, lo = Long.fromHex(hex)
	buffer.writeu32(scratch, 0, lo)
	buffer.writeu32(scratch, 4, hi)
	return buffer.readf64(scratch, 0)
end

local function floatBits(f: number): number
	buffer.writef32(scratch, 0, f)
	return buffer.readu32(scratch, 0)
end

local function doubleHex(d: number): string
	buffer.writef64(scratch, 0, d)
	return Long.toHex(buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

-- A call's string argument: "s", or "parts" (runs of one char), or nil for Java's null.
function io.str(op: any): string?
	if op.parts then
		local pieces = {}
		for _, part in op.parts do
			table.insert(pieces, string.rep(part[1], part[2]))
		end
		return table.concat(pieces)
	end
	return op.s
end

-- What each write call does, by name: on the Writes w, the DataOutputStream dos, or the stream out.
local WRITES: { [string]: (w: any, dos: any, out: any, op: any) -> () } = {
	i = function(w, _, _, op)
		w:i(op.i)
	end,
	s = function(w, _, _, op)
		w:s(op.i)
	end,
	b = function(w, _, _, op)
		w:b(op.i)
	end,
	l = function(w, _, _, op)
		w:l(Long.fromHex(op.j))
	end,
	f = function(w, _, _, op)
		w:f(calls.float(op.f))
	end,
	d = function(w, _, _, op)
		w:d(double(op.d))
	end,
	bool = function(w, _, _, op)
		w:bool(op.z)
	end,
	str = function(w, _, _, op)
		w:str(io.str(op))
	end,
	bArray = function(w, _, _, op)
		w:b(io.unhex(op.hex))
	end,
	bRange = function(w, _, _, op)
		w:b(io.unhex(op.hex), op.off, op.len)
	end,
	write = function(_, dos, _, op)
		dos:write(op.i)
	end,
	writeArray = function(_, dos, _, op)
		dos:write(io.unhex(op.hex))
	end,
	writeRange = function(_, dos, _, op)
		dos:write(io.unhex(op.hex), op.off, op.len)
	end,
	writeBoolean = function(_, dos, _, op)
		dos:writeBoolean(op.z)
	end,
	writeByte = function(_, dos, _, op)
		dos:writeByte(op.i)
	end,
	writeShort = function(_, dos, _, op)
		dos:writeShort(op.i)
	end,
	writeChar = function(_, dos, _, op)
		dos:writeChar(op.i)
	end,
	writeInt = function(_, dos, _, op)
		dos:writeInt(op.i)
	end,
	writeLong = function(_, dos, _, op)
		dos:writeLong(Long.fromHex(op.j))
	end,
	writeFloat = function(_, dos, _, op)
		dos:writeFloat(calls.float(op.f))
	end,
	writeDouble = function(_, dos, _, op)
		dos:writeDouble(double(op.d))
	end,
	writeBytes = function(_, dos, _, op)
		dos:writeBytes(io.str(op))
	end,
	writeChars = function(_, dos, _, op)
		dos:writeChars(io.str(op))
	end,
	writeUTF = function(_, dos, _, op)
		dos:writeUTF(io.str(op))
	end,
	flush = function(_, dos, _, _)
		dos:flush()
	end,
	reset = function(_, _, out, _)
		out:reset()
	end,
}

-- The Writes and DataOutputStream methods the write calls reach.
io.writesCovered = { "new", "i", "s", "b", "l", "f", "d", "bool", "str" }

local function errorText(err: any): string
	return if type(err) == "string" then err else tostring(err)
end

-- Checks a call's outcome against Java's: the error it raised, or none.
local function checkError(
	where: string,
	ok: boolean,
	err: any,
	want: string?,
	failures: { string },
	classOnly: boolean?
)
	if want == nil then
		if not ok then
			table.insert(failures, `{where}: raised {errorText(err)}, Java's didn't`)
		end
	elseif ok then
		table.insert(failures, `{where}: raised nothing, Java's raised {want}`)
	else
		local got = errorText(err)
		if classOnly then
			got = string.match(got, "^[%w]+") or got
			want = string.match(want, "^[%w]+") or want
		end
		if got ~= want then
			table.insert(failures, `{where}: raised {got}, Java's raised {want}`)
		end
	end
end

-- Replays one write script; returns the stream it wrote into, and adds what differs to failures.
function io.replayWrite(script: any, label: string, failures: { string }): any
	local out = ReusableByteOutStream.new(if script.capacity < 0 then nil else script.capacity)
	local dos = DataOutputStream.new(out)
	local w = Writes.new(dos)
	for k, op in script.ops do
		local where = `{label} op {k} ({op.op})`
		local ok, err = pcall(WRITES[op.op], w, dos, out, op)
		checkError(where, ok, err, op.error, failures)
		if dos:size() ~= op.size or out:size() ~= op.count or buffer.len(out:getBytes()) ~= op.cap then
			table.insert(
				failures,
				`{where}: size {dos:size()}, count {out:size()}, capacity {buffer.len(out:getBytes())}; Java's {op.size}, {op.count}, {op.cap}`
			)
		end
	end
	local bytes = out:toByteArray()
	if script.hex then
		if io.hex(bytes) ~= script.hex then
			table.insert(failures, `{label}: wrote {io.hex(bytes)}, Java's wrote {script.hex}`)
		end
	elseif buffer.len(bytes) ~= script.length or io.hex(Streams.sha256(bytes)) ~= script.sha256 then
		table.insert(failures, `{label}: wrote {buffer.len(bytes)} bytes unlike Java's {script.length}`)
	end
	return out
end

local function bytesOut(b: buffer): string
	return io.hex(b)
end

-- What each read call does, by name, on the Reads r and the DataInputStream dis: its result, encoded as Java's.
local READS: { [string]: (r: any, dis: any, op: any) -> any } = {
	checkEOF = function(r)
		return r:checkEOF()
	end,
	l = function(r)
		return Long.toHex(r:l())
	end,
	i = function(r)
		return r:i()
	end,
	s = function(r)
		return r:s()
	end,
	us = function(r)
		return r:us()
	end,
	b = function(r)
		return r:b()
	end,
	bLen = function(r, _, op)
		return bytesOut(r:b(op.n))
	end,
	bArr = function(r, _, op)
		local array = buffer.create(op.n)
		local got = r:b(array)
		assert(rawequal(got, array), "b(array) returns the array")
		return bytesOut(got)
	end,
	bRange = function(r, _, op)
		local array = buffer.create(op.n)
		local got = r:b(array, op.off, op.len)
		assert(rawequal(got, array), "b(array, offset, length) returns the array")
		return bytesOut(got)
	end,
	ub = function(r)
		return r:ub()
	end,
	bool = function(r)
		return r:bool()
	end,
	f = function(r)
		return r:f()
	end,
	d = function(r)
		return r:d()
	end,
	str = function(r)
		return r:str()
	end,
	strMax = function(r, _, op)
		return r:str(op.n)
	end,
	skip = function(r, _, op)
		r:skip(op.n)
		return nil
	end,
	read = function(_, dis)
		return dis:read()
	end,
	readArr = function(_, dis, op)
		local array = buffer.create(op.n)
		local got = dis:read(array)
		return { got, bytesOut(array) }
	end,
	readRange = function(_, dis, op)
		local array = buffer.create(op.n)
		local got = dis:read(array, op.off, op.len)
		return { got, bytesOut(array) }
	end,
	readFully = function(_, dis, op)
		local array = buffer.create(op.n)
		dis:readFully(array)
		return bytesOut(array)
	end,
	readFullyRange = function(_, dis, op)
		local array = buffer.create(op.n)
		dis:readFully(array, op.off, op.len)
		return bytesOut(array)
	end,
	skipBytes = function(_, dis, op)
		return dis:skipBytes(op.n)
	end,
	skipStream = function(_, dis, op)
		return dis:skip(op.n)
	end,
	readBoolean = function(_, dis)
		return dis:readBoolean()
	end,
	readByte = function(_, dis)
		return dis:readByte()
	end,
	readUnsignedByte = function(_, dis)
		return dis:readUnsignedByte()
	end,
	readShort = function(_, dis)
		return dis:readShort()
	end,
	readUnsignedShort = function(_, dis)
		return dis:readUnsignedShort()
	end,
	readChar = function(_, dis)
		return dis:readChar()
	end,
	readInt = function(_, dis)
		return dis:readInt()
	end,
	readLong = function(_, dis)
		return Long.toHex(dis:readLong())
	end,
	readFloat = function(_, dis)
		return dis:readFloat()
	end,
	readDouble = function(_, dis)
		return dis:readDouble()
	end,
	readUTF = function(_, dis)
		return dis:readUTF()
	end,
	available = function(_, dis)
		return dis:available()
	end,
	mark = function(_, dis)
		dis:mark(100)
		return nil
	end,
	reset = function(_, dis)
		dis:reset()
		return nil
	end,
}

-- The Reads methods the read calls reach.
io.readsCovered = { "new", "checkEOF", "l", "i", "s", "us", "b", "ub", "bool", "f", "d", "str", "skip" }

local FLOAT_OPS = { f = true, readFloat = true }
local DOUBLE_OPS = { d = true, readDouble = true }

-- Whether a read's result is Java's.
local function sameResult(name: string, got: any, want: any): boolean
	if FLOAT_OPS[name] then
		local value = calls.float(want)
		return type(got) == "number" and calls.same(got, value) and (value ~= value or floatBits(got) == want)
	elseif DOUBLE_OPS[name] then
		local value = double(want)
		return type(got) == "number" and calls.same(got, value) and (value ~= value or doubleHex(got) == want)
	elseif type(want) == "number" then
		return type(got) == "number" and calls.same(got, want) and (want ~= 0 or 1 / got > 0)
	elseif type(want) == "table" then
		return type(got) == "table" and got[1] == want[1] and got[2] == want[2]
	end
	return got == want
end

local function show(x: any): string
	if type(x) == "table" then
		return `[{tostring(x[1])}, {tostring(x[2])}]`
	elseif type(x) == "string" then
		return string.format("%q", x)
	end
	return tostring(x)
end

-- Replays one read script's calls on the streams given; adds what differs to failures. `bytes` is the
-- ReusableByteInStream under them, whose available() and position() are checked, or nil for a zlib script.
local function replayReads(ops: { any }, label: string, failures: { string }, counter: any, bytes: any, zlib: boolean)
	local dis = DataInputStream.new(counter)
	local r = Reads.new(dis)
	local failed = false
	for k, op in ops do
		local where = `{label} op {k} ({op.op})`
		local ok, got = pcall(READS[op.op], r, dis, op)
		checkError(
			where,
			ok,
			got,
			op.error,
			failures,
			zlib and op.error ~= nil and string.find(op.error, "^ZipException") ~= nil
		)
		if ok and op.error == nil and not sameResult(op.op, got, op.out) then
			table.insert(failures, `{where}: got {show(got)}, Java's got {show(op.out)}`)
		end
		failed = failed or op.error ~= nil
		if not (zlib and failed) and counter.count ~= op.count then
			table.insert(failures, `{where}: count {counter.count}, Java's {op.count}`)
		end
		if bytes ~= nil and (bytes:available() ~= op.left or bytes:position() ~= op.pos) then
			table.insert(
				failures,
				`{where}: {bytes:available()} left at {bytes:position()}, Java's {op.left} at {op.pos}`
			)
		end
	end
end

-- Replays one read script of bytes.
function io.replayRead(script: any, label: string, failures: { string })
	local data = io.unhex(script.hex)
	local input = ReusableByteInStream.new()
	if script.off ~= nil then
		input:setBytes(data, script.off, script.len)
	else
		input:setBytes(data)
	end
	replayReads(script.ops, label, failures, CounterInputStream.new(input), input, false)
end

-- Replays one zlib script: its reads through an InflaterInputStream over the zlib stream.
function io.replayZlib(script: any, label: string, failures: { string })
	local input = InflaterInputStream.new(ByteArrayInputStream.new(io.unhex(script.hex)))
	replayReads(script.ops, label, failures, CounterInputStream.new(input), nil, true)
end

-- fn errors with exactly `message`: a Java exception is raised at level 0, so no position comes before it.
function io.raises(fn: () -> (), message: string, label: string?)
	local ok, err = pcall(fn)
	if ok then
		error(`{label or "call"}: expected the error {message}, but it returned`, 2)
	end
	if err ~= message then
		error(`{label or "call"}: expected the error {message}, got {tostring(err)}`, 2)
	end
end

-- fn errors with a message that ends in `ending`: what isn't ported errors at its caller's position, then this.
function io.raisesEnding(fn: () -> (), ending: string, label: string?)
	local ok, err = pcall(fn)
	local text = tostring(err)
	if ok or string.sub(text, -#ending) ~= ending then
		error(`{label or "call"}: expected an error ending {ending}, got {if ok then "none" else text}`, 2)
	end
end

-- At most `limit` failures, and how many there were.
function io.summary(failures: { string }, limit: number?): string
	return calls.summary(failures, limit)
end

return io
