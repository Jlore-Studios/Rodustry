--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.FileInputStream: a file's bytes (File, or its path), all read when it opens. InputStream's header says how the
-- stream modules translate Java. It errors as Java's does on Linux, "FileNotFoundException: a/b (No such file or
-- directory)" and "(Is a directory)". Unlike Java's it can also mark and reset, as the BufferedInputStream around one can.
local ByteArrayInputStream = require("./ByteArrayInputStream")
local File = require("./File")
local FileSystem = require("./FileSystem")

local FileInputStream = setmetatable({}, ByteArrayInputStream)
FileInputStream.__index = FileInputStream

export type FileInputStream = any

function FileInputStream.new(file: File.File | string): FileInputStream
	local f = if type(file) == "string" then File.new(file) else file
	if not f:exists() then
		error(`FileNotFoundException: {f.path} ({File.whyMissing(f)})`, 0)
	elseif f:isDirectory() then
		error(`FileNotFoundException: {f.path} (Is a directory)`, 0)
	end
	local self: any = ByteArrayInputStream.new(FileSystem.current.read(f:getCanonicalPath()))
	self.closed = false
	return setmetatable(self, FileInputStream)
end

local function ensureOpen(self: FileInputStream)
	if self.closed then
		error("IOException: Stream Closed", 0)
	end
end

function FileInputStream.read(self: FileInputStream, b: buffer?, off: number?, len: number?): number
	ensureOpen(self)
	if b ~= nil and len == 0 then
		return 0 -- where a ByteArrayInputStream at its end gives -1
	end
	return ByteArrayInputStream.read(self, b, off, len)
end

function FileInputStream.available(self: FileInputStream): number
	ensureOpen(self)
	return ByteArrayInputStream.available(self)
end

function FileInputStream.close(self: FileInputStream)
	self.closed = true
end

return FileInputStream
