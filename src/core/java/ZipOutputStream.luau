--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.zip.ZipOutputStream, to write a zip: new(out), then for each file putNextEntry(ZipEntry.new(name)), write(...)
-- and closeEntry(), and close(). The bytes are Java's: every entry is deflated at the default level, its sizes and checksum
-- follow it, and its name is UTF-8.
--
-- An entry has a time, in milliseconds as Java counts them: the one setTime gave it, or else Time.millis() as it's put. A zip
-- keeps a local time, which is UTC here. Not here, since Mindustry doesn't call them: comments, levels, stored entries and
-- extra fields. A time past 2099 and a zip64 archive (over 65535 files or 4 GB) aren't ported, and error.
local CRC32 = require("./CRC32")
local FilterOutputStream = require("./FilterOutputStream")
local JavaString = require("./JavaString")
local Num = require("./Num")
local ZipFile = require("./ZipFile")
local Zlib = require("./Zlib")

local ZipOutputStream = setmetatable({}, FilterOutputStream)
ZipOutputStream.__index = ZipOutputStream

export type ZipOutputStream = any

local ZipEntry = ZipFile.ZipEntry

local DEFAULT_LEVEL = 6
-- Deflated entries need version 2.0 to read. The flags say that sizes follow the data, and that names are UTF-8.
local VERSION, FLAGS, DEFLATED = 20, 0x808, 8
local LOC_SIGNATURE, EXT_SIGNATURE, CEN_SIGNATURE, END_SIGNATURE = 0x04034b50, 0x08074b50, 0x02014b50, 0x06054b50
-- Info-ZIP's extended timestamp, which holds a time that DOS's can't.
local EXTENDED_TIME, HAS_MODIFIED = 0x5455, 1
local DAY = 86400000
-- 1980-01-01 as DOS writes it, which any time before it is too.
local BEFORE_1980 = 0x210000

function ZipOutputStream.new(out: any): ZipOutputStream
	local self: any = setmetatable({}, ZipOutputStream)
	self.out = out
	self.closed = false
	self.finished = false
	-- The entry that is open, and what was written of it.
	self.current = nil
	self.input = nil
	self.entries = {}
	self.names = {}
	-- How many bytes went out.
	self.written = 0
	return self
end

-- The year, month and day of a day counted from 1970-01-01.
local function civil(days: number): (number, number, number)
	local z = days + 719468
	local era = z // 146097
	local doe = z - era * 146097
	local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
	local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
	local mp = (5 * doy + 2) // 153
	local month = if mp < 10 then mp + 3 else mp - 9
	return yoe + era * 400 + (if month <= 2 then 1 else 0), month, doy - (153 * mp + 2) // 5 + 1
end

-- A time as DOS writes it, and what the extended timestamp says besides, or nil if it needs none.
local function dosTime(millis: number): (number, number?)
	local year, month, day = civil(millis // DAY)
	if year < 1980 then
		return BEFORE_1980, Num.toInt(millis / 1000) % 4294967296
	elseif year > 2099 then
		error("ZipOutputStream: not yet ported (a time past 2099)", 0)
	end
	local seconds = millis % DAY // 1000
	return (year - 1980) * 33554432
		+ month * 2097152
		+ day * 65536
		+ seconds // 3600 * 2048
		+ seconds // 60 % 60 * 32
		+ seconds % 60 // 2,
		nil
end

local function emit(self: ZipOutputStream, bytes: buffer)
	self.out:write(bytes, 0, buffer.len(bytes))
	self.written += buffer.len(bytes)
end

-- Writes these numbers, each of so many bytes: { size, number, size, number, ... }.
local function numbers(self: ZipOutputStream, fields: { number })
	local size = 0
	for i = 1, #fields, 2 do
		size += fields[i]
	end
	local bytes = buffer.create(size)
	local at = 0
	for i = 1, #fields, 2 do
		if fields[i] == 2 then
			buffer.writeu16(bytes, at, fields[i + 1])
		else
			buffer.writeu32(bytes, at, fields[i + 1])
		end
		at += fields[i]
	end
	emit(self, bytes)
end

-- An entry's name, then its extended timestamp if it has one.
local function nameAndTime(self: ZipOutputStream, entry: any)
	emit(self, buffer.fromstring(entry.bytes))
	if entry.unixTime ~= nil then
		local bytes = buffer.create(9)
		buffer.writeu16(bytes, 0, EXTENDED_TIME)
		buffer.writeu16(bytes, 2, 5)
		buffer.writeu8(bytes, 4, HAS_MODIFIED)
		buffer.writeu32(bytes, 5, entry.unixTime)
		emit(self, bytes)
	end
end

local function ensureOpen(self: ZipOutputStream)
	if self.closed then
		error("IOException: Stream closed", 0)
	end
end

-- Begins a file, and ends the one before it.
function ZipOutputStream.putNextEntry(self: ZipOutputStream, e: ZipFile.ZipEntry)
	ensureOpen(self)
	if self.current ~= nil then
		self:closeEntry()
	end
	local millis = e.time or (require :: any)("../arc/util/Time").millis() :: number
	e.time = millis
	if self.names[e.name] then
		error(`ZipException: duplicate entry: {e.name}`, 0)
	end
	self.names[e.name] = true
	if #self.entries == 0xfffe then
		error("ZipOutputStream: not yet ported (a zip64 archive)", 0)
	end
	local dos, unix = dosTime(millis)
	local entry: any = {
		bytes = JavaString.getBytes(e.name),
		dosTime = dos,
		unixTime = unix,
		offset = self.written,
	}
	table.insert(self.entries, entry)
	self.current = entry
	self.input = buffer.create(512)
	self.inputSize = 0
	numbers(self, {
		4,
		LOC_SIGNATURE,
		2,
		VERSION,
		2,
		FLAGS,
		2,
		DEFLATED,
		4,
		dos,
		4,
		0,
		4,
		0,
		4,
		0,
		2,
		#entry.bytes,
		2,
		if unix ~= nil then 9 else 0,
	})
	nameAndTime(self, entry)
end

-- write(int) writes the number's low 8 bits; write(b) all of the buffer b, and write(b, off, len) b[off, off + len).
function ZipOutputStream.write(self: ZipOutputStream, b: number | buffer, off: number?, len: number?)
	if type(b) == "number" then
		local one = buffer.create(1)
		buffer.writeu8(one, 0, b % 256)
		self:write(one, 0, 1)
		return
	end
	if off == nil or len == nil then
		self:write(b, 0, buffer.len(b))
		return
	end
	ensureOpen(self)
	if off < 0 or len < 0 or off > buffer.len(b) - len then
		error("IndexOutOfBoundsException", 0)
	elseif len == 0 then
		return
	end
	if self.current == nil then
		error("ZipException: no current ZIP entry", 0)
	end
	local size = self.inputSize + len
	if size > buffer.len(self.input) then
		local grown = buffer.create(math.max(size, 2 * buffer.len(self.input)))
		buffer.copy(grown, 0, self.input, 0, self.inputSize)
		self.input = grown
	end
	buffer.copy(self.input, self.inputSize, b, off, len)
	self.inputSize = size
end

-- Ends the file that is open, if one is.
function ZipOutputStream.closeEntry(self: ZipOutputStream)
	ensureOpen(self)
	local entry = self.current
	if entry == nil then
		return
	end
	local data = buffer.create(self.inputSize)
	buffer.copy(data, 0, self.input, 0, self.inputSize)
	-- A zip has the deflate stream alone, without zlib's two bytes before it and its checksum after.
	local stream = Zlib.deflate(data, DEFAULT_LEVEL)
	local bytes = buffer.create(buffer.len(stream) - 6)
	buffer.copy(bytes, 0, stream, 2, buffer.len(bytes))
	entry.size, entry.compressedSize, entry.crc = self.inputSize, buffer.len(bytes), CRC32.of(data)
	emit(self, bytes)
	numbers(self, { 4, EXT_SIGNATURE, 4, entry.crc, 4, entry.compressedSize, 4, entry.size })
	self.current, self.input, self.inputSize = nil, nil, 0
end

-- Ends the zip with its directory, without closing the stream it's written to. Once only.
function ZipOutputStream.finish(self: ZipOutputStream)
	ensureOpen(self)
	if self.finished then
		return
	end
	if self.current ~= nil then
		self:closeEntry()
	end
	local start = self.written
	for _, entry in self.entries do
		numbers(self, {
			4,
			CEN_SIGNATURE,
			2,
			VERSION,
			2,
			VERSION,
			2,
			FLAGS,
			2,
			DEFLATED,
			4,
			entry.dosTime,
			4,
			entry.crc,
			4,
			entry.compressedSize,
			4,
			entry.size,
			2,
			#entry.bytes,
			2,
			if entry.unixTime ~= nil then 9 else 0,
			2,
			0,
			2,
			0,
			2,
			0,
			4,
			0,
			4,
			entry.offset,
		})
		nameAndTime(self, entry)
	end
	local count = #self.entries
	numbers(self, { 4, END_SIGNATURE, 2, 0, 2, 0, 2, count, 2, count, 4, self.written - start, 4, start, 2, 0 })
	self.finished = true
end

-- Finishes, then closes the stream it's written to, once.
function ZipOutputStream.close(self: ZipOutputStream)
	if not self.closed then
		self:finish()
		self.out:close()
		self.closed = true
	end
end

ZipOutputStream.ZipEntry = ZipEntry

return ZipOutputStream
