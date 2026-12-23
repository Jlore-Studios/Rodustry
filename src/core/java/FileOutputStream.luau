--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.FileOutputStream: writes a file (File, or its path), from its start or, with append, on from its end.
-- InputStream's header says how the stream modules translate Java. Opening it makes or empties the file, as Java's does,
-- and errors as Java's does on Linux ("FileNotFoundException: a/b (No such file or directory)").
--
-- What's written reaches the file at flush() and close(), as it does through the BufferedOutputStream Java's code puts
-- around one: a reader sees nothing of it before then.
local ByteArrayOutputStream = require("./ByteArrayOutputStream")
local File = require("./File")
local FileSystem = require("./FileSystem")
local OutputStream = require("./OutputStream")

local FileOutputStream = setmetatable({}, OutputStream)
FileOutputStream.__index = FileOutputStream

export type FileOutputStream = any

function FileOutputStream.new(file: File.File | string, append: boolean?): FileOutputStream
	local f: File.File = if type(file) == "string" then File.new(file) else file
	local parent = f:getCanonicalFile():getParentFile()
	if f:isDirectory() then
		error(`FileNotFoundException: {f.path} (Is a directory)`, 0)
	elseif f.path == "" or (parent ~= nil and not parent:isDirectory()) then
		error(`FileNotFoundException: {f.path} ({File.whyMissing(f)})`, 0)
	end
	local self: any = setmetatable({}, FileOutputStream)
	self.path = f:getCanonicalPath()
	self.bytes = ByteArrayOutputStream.new()
	self.closed = false
	if append and f:exists() then
		self.bytes:write(FileSystem.current.read(self.path))
		self.dirty = false
	else
		self.dirty = true
		self:flush()
	end
	return self
end

function FileOutputStream.write(self: FileOutputStream, b: number | buffer, off: number?, len: number?)
	if self.closed then
		error("IOException: Stream Closed", 0)
	end
	if type(b) == "buffer" and off ~= nil and len ~= nil then
		if off < 0 or len < 0 or off + len > buffer.len(b) then
			error("IndexOutOfBoundsException", 0) -- its native write gives no message
		end
	end
	self.bytes:write(b, off, len)
	self.dirty = true
end

function FileOutputStream.flush(self: FileOutputStream)
	if self.dirty and not self.closed then
		self.dirty = false
		FileSystem.current.write(self.path, self.bytes:toByteArray())
	end
end

function FileOutputStream.close(self: FileOutputStream)
	self:flush()
	self.closed = true
end

return FileOutputStream
