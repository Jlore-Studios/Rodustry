--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.zip.ZipFile and ZipEntry, to read a zip: Arc's ZipFi lists one and opens its files. new(file) reads the
-- whole file and its central directory, and errors as Java's does for a file that isn't a zip ("ZipException: zip END
-- header not found"). entries() is a Luau array of the entries in the directory's order, which is Java's.
--
-- ZipOutputStream writes one, and an entry's setTime is for it.
--
-- An entry's bytes are stored or deflated, the two ways Java reads. As in Java, their CRC isn't checked. Zip64 archives
-- (over 65535 files or 4 GB) aren't ported, and error.
local File = require("./File")
local FileSystem = require("./FileSystem")
local JavaString = require("./JavaString")
local LazyInputStream = require("./LazyInputStream")
local Zlib = require("./Zlib")

local ZipFile = {}
ZipFile.__index = ZipFile

local ZipEntry = {}
ZipEntry.__index = ZipEntry
ZipFile.ZipEntry = ZipEntry

export type ZipEntry = typeof(setmetatable(
	{} :: { name: string, size: number, compressedSize: number, method: number, offset: number, time: number? },
	ZipEntry
))
export type ZipFile = typeof(setmetatable({} :: { data: buffer, list: { ZipEntry }, closed: boolean }, ZipFile))

local readu16, readu32 = buffer.readu16, buffer.readu32

local STORED, DEFLATED = 0, 8
-- The records' signatures and fixed sizes: the end of the directory, an entry in it, and a file's own header.
local END_SIGNATURE, END_SIZE = 0x06054b50, 22
local CEN_SIGNATURE, CEN_SIZE = 0x02014b50, 46
local LOC_SIGNATURE, LOC_SIZE = 0x04034b50, 30

local function zipError(message: string): never
	return error(`ZipException: {message}`, 0)
end

-- An entry to write (ZipOutputStream). A zip that is read makes its own.
function ZipEntry.new(name: string): ZipEntry
	return setmetatable({ name = name, size = -1, compressedSize = -1, method = -1, offset = 0 }, ZipEntry)
end

-- When it was last changed, in milliseconds as Java counts them, for a zip that is written.
function ZipEntry.setTime(self: ZipEntry, millis: number)
	self.time = millis
end

function ZipEntry.getName(self: ZipEntry): string
	return self.name
end

function ZipEntry.isDirectory(self: ZipEntry): boolean
	return string.sub(self.name, -1) == "/"
end

-- The length of its bytes, inflated.
function ZipEntry.getSize(self: ZipEntry): number
	return self.size
end

-- Where the end record starts: the last place that has its signature and whose comment runs to the file's end.
local function findEnd(data: buffer): number
	local length = buffer.len(data)
	for at = length - END_SIZE, math.max(0, length - END_SIZE - 0xffff), -1 do
		if readu32(data, at) == END_SIGNATURE and at + END_SIZE + readu16(data, at + 20) == length then
			return at
		end
	end
	return zipError("zip END header not found")
end

function ZipFile.new(file: File.File): ZipFile
	if not file:exists() then
		error(`NoSuchFileException: {file.path}`, 0)
	end
	local data = if file:isDirectory()
		then error(`IOException: Is a directory`, 0)
		else FileSystem.current.read(file:getCanonicalPath())
	if buffer.len(data) == 0 then
		zipError("zip file is empty")
	end
	local endAt = findEnd(data)
	local total, size, start = readu16(data, endAt + 10), readu32(data, endAt + 12), readu32(data, endAt + 16)
	if total == 0xffff or size == 0xffffffff or start == 0xffffffff then
		error("Not yet ported: a zip64 archive", 0)
	end
	if size > endAt then
		zipError("invalid END header (bad central directory size)")
	end
	-- a zip can have something before it, which every offset leaves out
	local directory = endAt - size
	local base = directory - start
	if base < 0 then
		zipError("invalid END header (bad central directory offset)")
	end

	local list: { ZipEntry } = {}
	local at = directory
	while at + CEN_SIZE <= endAt do
		if readu32(data, at) ~= CEN_SIGNATURE then
			zipError("invalid CEN header (bad signature)")
		end
		local method = readu16(data, at + 10)
		if bit32.band(readu16(data, at + 8), 1) ~= 0 then
			zipError("invalid CEN header (encrypted entry)")
		elseif method ~= STORED and method ~= DEFLATED then
			zipError(`invalid CEN header (bad compression method: {method})`)
		end
		local nameLength = readu16(data, at + 28)
		local after = at + CEN_SIZE + nameLength + readu16(data, at + 30) + readu16(data, at + 32)
		if after > endAt then
			zipError("invalid CEN header (bad header size)")
		end
		table.insert(
			list,
			setmetatable({
				name = JavaString.fromBytes(buffer.readstring(data, at + CEN_SIZE, nameLength)),
				method = method,
				compressedSize = readu32(data, at + 20),
				size = readu32(data, at + 24),
				offset = base + readu32(data, at + 42),
			}, ZipEntry)
		)
		at = after
	end
	if at ~= endAt then
		zipError("invalid CEN header (bad header size)")
	end
	return setmetatable({ data = data, list = list, closed = false }, ZipFile)
end

local function ensureOpen(self: ZipFile)
	if self.closed then
		error("IllegalStateException: zip file closed", 0)
	end
end

function ZipFile.entries(self: ZipFile): { ZipEntry }
	ensureOpen(self)
	return self.list
end

local function readEntry(data: buffer, entry: ZipEntry): buffer
	local at = entry.offset
	if at + LOC_SIZE > buffer.len(data) or readu32(data, at) ~= LOC_SIGNATURE then
		zipError("ZipFile invalid LOC header (bad signature)")
	end
	at += LOC_SIZE + readu16(data, at + 26) + readu16(data, at + 28)
	local size = entry.compressedSize
	if at + size > buffer.len(data) then
		error("EOFException: Unexpected end of ZLIB input stream", 0)
	end
	if entry.method == STORED then
		local bytes = buffer.create(size)
		buffer.copy(bytes, 0, data, at, size)
		return bytes
	end
	local bytes, _, problem = Zlib.inflateRaw(data, at, size)
	if problem == "unexpected end of stream" then
		error("EOFException: Unexpected end of ZLIB input stream", 0)
	elseif problem ~= nil then
		zipError(problem)
	end
	return bytes
end

-- A stream of an entry's bytes. A damaged entry errors at the first read, not as Java's does at the damage.
function ZipFile.getInputStream(self: ZipFile, entry: ZipEntry): LazyInputStream.LazyInputStream
	ensureOpen(self)
	return LazyInputStream.new(function()
		return readEntry(self.data, entry)
	end)
end

function ZipFile.close(self: ZipFile)
	self.closed = true
end

return table.freeze(ZipFile)
