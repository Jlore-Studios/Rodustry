--!strict
-- Rodustry: original file (GPL-3.0).
-- A file in memory, with the methods of Arc's Fi that Mindustry's mod code calls: the port has no file system. Files
-- made from one another (child, parent) share one tree, as files on one disk do: MemoryFi.new("") is a new, empty one.
--
-- A byte[] is a buffer (src/core/java/InputStream.luau), read and written as a copy. A directory exists while a file
-- is in it. A read of a missing file errors as Fi's does.
local JavaString = require("../../java/JavaString")
local Streams = require("../../arc/util/io/Streams")
local StringReader = require("../../java/StringReader")
local Strings = require("../../arc/util/Strings")
local Seq = require("../../arc/struct/Seq")

local MemoryFi = {}
MemoryFi.__index = MemoryFi

export type MemoryFi = typeof(setmetatable(
	{} :: {
		-- Every file of the tree, by path.
		files: { [string]: buffer },
		filePath: string,
	},
	MemoryFi
))

local function copy(bytes: buffer): buffer
	local out = buffer.create(buffer.len(bytes))
	buffer.copy(out, 0, bytes)
	return out
end

-- A file at the path, in the tree of `within` or a tree of its own.
function MemoryFi.new(path: string, within: MemoryFi?): MemoryFi
	local clean = string.gsub(string.gsub(path, "\\", "/"), "/+$", "")
	return setmetatable({ files = if within ~= nil then within.files else {}, filePath = clean }, MemoryFi)
end

-- A file that holds this text or these bytes, in a tree of its own.
function MemoryFi.of(path: string, contents: string | buffer): MemoryFi
	local file = MemoryFi.new(path)
	file.files[file.filePath] = if type(contents) == "string" then buffer.fromstring(contents) else copy(contents)
	return file
end

function MemoryFi.path(self: MemoryFi): string
	return self.filePath
end

function MemoryFi.name(self: MemoryFi): string
	return Strings.getFileName(self.filePath)
end

-- What follows the name's last ".", or "".
function MemoryFi.extension(self: MemoryFi): string
	return string.match(self:name(), "%.([^.]*)$") or ""
end

function MemoryFi.nameWithoutExtension(self: MemoryFi): string
	return Strings.getFileNameWithoutExtension(self.filePath)
end

function MemoryFi.child(self: MemoryFi, name: string): MemoryFi
	return MemoryFi.new(if self.filePath == "" then name else `{self.filePath}/{name}`, self)
end

function MemoryFi.parent(self: MemoryFi): MemoryFi
	return MemoryFi.new(string.match(self.filePath, "^(.*)/[^/]*$") or "", self)
end

function MemoryFi.isDirectory(self: MemoryFi): boolean
	local prefix = if self.filePath == "" then "" else self.filePath .. "/"
	for path in self.files do
		if string.sub(path, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

function MemoryFi.exists(self: MemoryFi): boolean
	return self.files[self.filePath] ~= nil or self:isDirectory()
end

-- The files and directories right inside this directory, by name.
function MemoryFi.list(self: MemoryFi): Seq.Seq
	local prefix = if self.filePath == "" then "" else self.filePath .. "/"
	local names, seen = {}, {}
	for path in self.files do
		if string.sub(path, 1, #prefix) == prefix then
			local name = string.match(path, "^[^/]*", #prefix + 1) :: string
			if not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	local out = Seq.new()
	for _, name in names do
		out:add(self:child(name))
	end
	return out
end

-- The size in bytes, or 0 for a file there isn't.
function MemoryFi.length(self: MemoryFi): number
	local bytes = self.files[self.filePath]
	return if bytes == nil then 0 else buffer.len(bytes)
end

function MemoryFi.readBytes(self: MemoryFi): buffer
	local bytes = self.files[self.filePath]
	if bytes == nil then
		error(`ArcRuntimeException: File not found: {self.filePath}`, 0)
	end
	return copy(bytes)
end

function MemoryFi.readString(self: MemoryFi): string
	return JavaString.decodeUtf8(buffer.tostring(self:readBytes()))
end

-- Java's reader(charset?), which is UTF-8's.
function MemoryFi.reader(self: MemoryFi): StringReader.StringReader
	return StringReader.new(self:readString())
end

function MemoryFi.writeBytes(self: MemoryFi, bytes: buffer)
	self.files[self.filePath] = copy(bytes)
end

function MemoryFi.writeString(self: MemoryFi, text: string)
	self.files[self.filePath] = buffer.fromstring(JavaString.getBytes(text))
end

function MemoryFi.delete(self: MemoryFi): boolean
	local had = self.files[self.filePath] ~= nil
	self.files[self.filePath] = nil
	return had
end

function MemoryFi.sha256(self: MemoryFi): buffer
	return Streams.sha256(self:readBytes())
end

function MemoryFi.toString(self: MemoryFi): string
	return self.filePath
end

MemoryFi.__tostring = MemoryFi.toString

return table.freeze(MemoryFi)
