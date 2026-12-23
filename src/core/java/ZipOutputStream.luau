--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.zip.ZipOutputStream, as Mindustry uses it: putNextEntry(name), what is written, closeEntry(), for each file
-- in turn, and close(). Every entry is deflated at the default level, its name in UTF-8.
--
-- - putNextEntry takes the name that Java's new ZipEntry(name) does.
-- - An entry's time is the earliest that a zip can hold, 1980-01-01, where Java's is the time it's written: the port has
--   no calendar. Everything else is Java's, byte for byte.
-- - write(b, off, len) keeps an entry's bytes until closeEntry(), and then deflates them at once, as DeflaterOutputStream
--   does.
-- - Files past 4 GB, comments, extra fields and stored entries aren't here.
local CRC32 = require("./CRC32")
local FilterOutputStream = require("./FilterOutputStream")
local JavaString = require("./JavaString")
local Zlib = require("./Zlib")

local ZipOutputStream = setmetatable({}, FilterOutputStream)
ZipOutputStream.__index = ZipOutputStream

export type ZipOutputStream = any

local writeu16, writeu32 = buffer.writeu16, buffer.writeu32

local LOCAL_HEADER, DATA_DESCRIPTOR, CENTRAL_HEADER, END_HEADER = 0x04034b50, 0x08074b50, 0x02014b50, 0x06054b50
-- The version that deflating needs, 2.0.
local VERSION = 20
-- The sizes follow the data (8), and names are UTF-8 (0x800).
local FLAGS = 0x808
local DEFLATED = 8
local TIME, DATE = 0, 0x21

-- An entry: its name's bytes, and what the central directory says of it.
type Entry = { name: buffer, crc: number, compressed: number, size: number, at: number }

function ZipOutputStream.new(out: any): ZipOutputStream
	local self: any = setmetatable({}, ZipOutputStream)
	self.out = out
	self.closed = false
	self.entries = {} :: { Entry }
	self.names = {} :: { [string]: boolean }
	self.current = nil :: Entry?
	self.pieces = {} :: { string }
	-- How many bytes the zip has so far.
	self.written = 0
	return self
end

local function ensureOpen(self: any)
	if self.closed then
		error("IOException: Stream closed", 0)
	end
end

local function emit(self: any, bytes: buffer)
	self.out:write(bytes, 0, buffer.len(bytes))
	self.written += buffer.len(bytes)
end

-- The fields a local header and a central one share, from the flags on.
local function describe(header: buffer, at: number, crc: number, compressed: number, size: number, name: buffer)
	writeu16(header, at, FLAGS)
	writeu16(header, at + 2, DEFLATED)
	writeu16(header, at + 4, TIME)
	writeu16(header, at + 6, DATE)
	writeu32(header, at + 8, crc)
	writeu32(header, at + 12, compressed)
	writeu32(header, at + 16, size)
	writeu16(header, at + 20, buffer.len(name))
end

function ZipOutputStream.putNextEntry(self: ZipOutputStream, name: string)
	ensureOpen(self)
	if self.current ~= nil then
		self:closeEntry()
	end
	if self.names[name] then
		error(`ZipException: duplicate entry: {name}`, 0)
	end
	self.names[name] = true
	local entry: Entry =
		{ name = buffer.fromstring(JavaString.getBytes(name)), crc = 0, compressed = 0, size = 0, at = self.written }
	self.current = entry
	table.insert(self.entries, entry)

	-- The checksum and the sizes come after the data, so they are 0 here.
	local header = buffer.create(30)
	writeu32(header, 0, LOCAL_HEADER)
	writeu16(header, 4, VERSION)
	describe(header, 6, 0, 0, 0, entry.name)
	emit(self, header)
	emit(self, entry.name)
end

function ZipOutputStream.write(self: ZipOutputStream, b: number | buffer, off: number?, len: number?)
	if type(b) == "number" then
		local one = buffer.create(1)
		buffer.writeu8(one, 0, b % 256)
		self:write(one, 0, 1)
		return
	end
	ensureOpen(self)
	local from = off or 0
	local size = len or buffer.len(b)
	if from < 0 or size < 0 or from + size > buffer.len(b) then
		error("IndexOutOfBoundsException", 0)
	elseif size == 0 then
		return
	end
	if self.current == nil then
		error("ZipException: no current ZIP entry", 0)
	end
	table.insert(self.pieces, buffer.readstring(b, from, size))
end

function ZipOutputStream.closeEntry(self: ZipOutputStream)
	ensureOpen(self)
	local entry: Entry? = self.current
	if entry == nil then
		return
	end
	local data = buffer.fromstring(table.concat(self.pieces))
	table.clear(self.pieces)
	self.current = nil

	-- Between zlib's two bytes of header and its checksum of four is what a zip holds.
	local stream = Zlib.deflate(data)
	local compressed = buffer.create(buffer.len(stream) - 6)
	buffer.copy(compressed, 0, stream, 2, buffer.len(compressed))
	emit(self, compressed)

	entry.crc, entry.compressed, entry.size = CRC32.of(data), buffer.len(compressed), buffer.len(data)
	local after = buffer.create(16)
	writeu32(after, 0, DATA_DESCRIPTOR)
	writeu32(after, 4, entry.crc)
	writeu32(after, 8, entry.compressed)
	writeu32(after, 12, entry.size)
	emit(self, after)
end

-- Closes the entry being written, and writes the central directory.
local function finish(self: any)
	self:closeEntry()
	local start = self.written
	for _, entry: Entry in self.entries do
		local header = buffer.create(46)
		writeu32(header, 0, CENTRAL_HEADER)
		writeu16(header, 4, VERSION)
		writeu16(header, 6, VERSION)
		describe(header, 8, entry.crc, entry.compressed, entry.size, entry.name)
		writeu32(header, 42, entry.at)
		emit(self, header)
		emit(self, entry.name)
	end
	local last = buffer.create(22)
	writeu32(last, 0, END_HEADER)
	writeu16(last, 8, #self.entries)
	writeu16(last, 10, #self.entries)
	writeu32(last, 12, self.written - start)
	writeu32(last, 16, start)
	emit(self, last)
end

-- Finishes the zip, then closes the stream it wraps. A second close does nothing.
function ZipOutputStream.close(self: ZipOutputStream)
	if self.closed then
		return
	end
	local ok, thrown = (pcall :: any)(finish, self)
	self.closed = true
	self.out:close()
	if not ok then
		error(thrown, 0)
	end
end

return ZipOutputStream
