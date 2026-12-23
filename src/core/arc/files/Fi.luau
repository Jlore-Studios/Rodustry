--!strict
-- Rodustry: derived from Arc arc-core/src/arc/files/Fi.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: files are java/File's, on a host's file system.

-- Represents a file or directory on the filesystem, classpath, Android SD card, or Android assets directory. FileHandles
-- are created via a Files instance.
-- @author mzechner
-- @author Nathan Sweet
--
-- The translation:
-- - A java.io.File is src/core/java/File.luau's, on the files a host gives (FileSystem.luau). A byte[] is a buffer, a long
--   a number, and the streams are src/core/java's. list() is a Luau array.
-- - Java's fields file and type are fileField and typeField, beside the methods.
-- - new(fileName, type?) and new(file, type?) are one function; the type is absolute by default.
-- - The overloads by arity are one method each: read(bufferSize?), reader(bufferSize?, charset?) or reader(charset),
--   readString(charset?), writer(append, charset?), writeString(string, append?, charset?), emptyDirectory(preserveTree?),
--   findAll(test?). write(append?, bufferSize?) and write(input, append) are told apart by the first argument;
--   writeBytes(bytes, append?) and writeBytes(bytes, offset, length, append), and readBytes() and readBytes(bytes, offset,
--   size), by how many there are. list(), list(suffix) and list(FileFilter), a function of a File, are one method, and
--   list(FilenameFilter), a function of the directory's File and the name, is listFilenameFilter.
-- - Buffered streams are the plain ones: a FileInputStream has the file's bytes in memory, and a FileOutputStream writes
--   the file when it's flushed or closed.
-- - map() is a buffer of the file's bytes, for the one mode it's called with, reading.
-- - The class loader Java finds classpath files with is FileSystem.current.resource.
-- - Windows' several roots, which parent() lists, have no part in FileSystem's paths, so every path is under one root.
-- - An ArcRuntimeException is an error, "ArcRuntimeException: message", or a Throwable where it has a cause.
local ByteArrayInputStream = require("../../java/ByteArrayInputStream")
local BufferedReader = require("../../java/BufferedReader")
local DataInputStream = require("../../java/DataInputStream")
local DataOutputStream = require("../../java/DataOutputStream")
local DeflaterOutputStream = require("../../java/DeflaterOutputStream")
local File = require("../../java/File")
local FileInputStream = require("../../java/FileInputStream")
local FileOutputStream = require("../../java/FileOutputStream")
local FileSystem = require("../../java/FileSystem")
local Files = require("../Files")
local InflaterInputStream = require("../../java/InflaterInputStream")
local InputStreamReader = require("../../java/InputStreamReader")
local JavaString = require("../../java/JavaString")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local OutputStreamWriter = require("../../java/OutputStreamWriter")
local Reads = require("../util/io/Reads")
local Seq = require("../struct/Seq")
local Streams = require("../util/io/Streams")
local Throwable = require("../../java/Throwable")
local Time = require("../util/Time")
local Writes = require("../util/io/Writes")

local FileType = Files.FileType

FileSystem.clock = Time.millis

local Fi = {}
Fi.__index = Fi

export type Fi = any

local Core: any -- it requires what this module's users do, so on first use

-- thrown: its cause, as pcall caught it, if it has one.
local function arcError(message: string, thrown: any?): never
	if thrown ~= nil then
		return error(Throwable.new("arc.util.ArcRuntimeException", message, Throwable.of(thrown)), 0)
	end
	return error(`ArcRuntimeException: {message}`, 0)
end

-- Java's catch(IOException): anything else goes on as it is.
local function ioError(message: string, thrown: any): never
	if not Throwable.isIOException(thrown) then
		return error(thrown, 0)
	end
	return arcError(message, thrown)
end

function Fi.new(file: any, type_: any?): Fi
	return setmetatable({
		fileField = if type(file) == "string" then File.new(file) else file,
		typeField = type_ or FileType.absolute,
	}, Fi) :: any
end

-- Whether x is a Fi, or of a subclass: Java's instanceof.
function Fi.instanceOf(x: any): boolean
	local class = if type(x) == "table" then getmetatable(x) else nil
	while class ~= nil do
		if class == Fi then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

function Fi.get(path: string): Fi
	return Fi.new(path)
end

function Fi.tempFile(prefix: string): Fi
	local ok, file = pcall(File.createTempFile, prefix)
	if not ok then
		if string.find(tostring(file), "IllegalArgumentException", 1, true) then
			error(file, 0)
		end
		return arcError("Unable to create temp file.", file)
	end
	return Fi.new(file)
end

function Fi.tempDirectory(prefix: string): Fi
	local fi = Fi.tempFile(prefix)
	fi.fileField:delete()
	fi.fileField:mkdir()
	return fi
end

local deleteDirectory: (file: File.File) -> boolean

local function emptyDirectory(file: File.File, preserveTree: boolean)
	local files: { File.File } = file:listFiles() or {}
	for _, value in files do
		if not value:isDirectory() then
			value:delete()
		elseif preserveTree then
			emptyDirectory(value, true)
		else
			deleteDirectory(value)
		end
	end
end

function deleteDirectory(file: File.File): boolean
	emptyDirectory(file, false)
	return file:delete()
end

local function where(fi: Fi): string
	return `{fi.fileField:toString()} ({fi.typeField.name})`
end

local function copyFile(source: Fi, dest: Fi)
	local ok, e = (pcall :: any)(function()
		dest:write(source:read(), false)
	end)
	if not ok then
		arcError(`Error copying source file: {where(source)}\nTo destination: {where(dest)}`, e)
	end
end

local function copyDirectory(sourceDir: Fi, destDir: Fi)
	destDir:mkdirs()
	for _, srcFile in sourceDir:list() do
		local destFile = destDir:child(srcFile:name())
		if srcFile:isDirectory() then
			copyDirectory(srcFile, destFile)
		else
			copyFile(srcFile, destFile)
		end
	end
end

local function forward(path: string): string
	return (string.gsub(path, "\\", "/"))
end

-- What's after the last dot, and what's before it: nil and the whole without a dot.
local function splitExtension(name: string): (string?, string)
	local before, after = string.match(name, "^(.*)%.([^.]*)$")
	return after, before or name
end

-- The path of the file as specified on construction. Backward slashes will be replaced by forward slashes.
function Fi.path(self: Fi): string
	return forward(self.fileField:getPath())
end

-- The absolute path to this file without backslashes.
function Fi.absolutePath(self: Fi): string
	return forward(self.fileField:getAbsolutePath())
end

-- The name of the file, without any parent paths.
function Fi.name(self: Fi): string
	local name = self.fileField:getName()
	return if name == "" then self.fileField:getPath() else name
end

-- Whether this file's extension is equal to the specified string.
function Fi.extEquals(self: Fi, ext: string): boolean
	local extension = self:extension()
	return extension == ext or JavaString.equalsIgnoreCase(extension, ext)
end

-- Returns the file extension (without the dot) or an empty string if the file name doesn't contain a dot.
function Fi.extension(self: Fi): string
	return (splitExtension(self.fileField:getName())) or ""
end

-- The name of the file, without parent paths or the extension.
function Fi.nameWithoutExtension(self: Fi): string
	local _, before = splitExtension(self.fileField:getName())
	return before
end

-- The path and filename without the extension, e.g. dir/dir2/file.png -> dir/dir2/file. Backward slashes will be
-- returned as forward slashes.
function Fi.pathWithoutExtension(self: Fi): string
	local _, before = splitExtension(forward(self.fileField:getPath()))
	return before
end

function Fi.type(self: Fi): any
	return self.typeField
end

-- Returns a File that represents this file handle. Note the returned file will only be usable for absolute and external
-- file handles.
function Fi.file(self: Fi): File.File
	if self.typeField == FileType.external then
		Core = Core or (require :: any)("../Core")
		return File.new(Core.files:getExternalStoragePath(), self.fileField:getPath())
	end
	return self.fileField
end

-- The sha256 hash of this file.
function Fi.sha256(self: Fi): buffer
	return Streams.sha256(self:readBytes())
end

-- Returns a stream for reading this file as bytes. Errors if the file handle represents a directory, doesn't exist, or
-- could not be read.
function Fi.read(self: Fi, _bufferSize: number?): any
	local type_ = self.typeField
	if
		type_ == FileType.classpath
		or ((type_ == FileType.internal or type_ == FileType.local_) and not self:file():exists())
	then
		local input = FileSystem.current.resource(forward(self.fileField:getPath()))
		if input == nil then
			return arcError(`File not found: {where(self)}`)
		end
		return ByteArrayInputStream.new(input)
	end
	local ok, input = pcall(FileInputStream.new, self:file())
	if not ok then
		if self:file():isDirectory() then
			return arcError(`Cannot open a stream to a directory: {where(self)}`, input)
		end
		return arcError(`Error reading file: {where(self)}`, input)
	end
	return input
end

-- Returns a reader for reading this file as characters. Errors if the file handle represents a directory, doesn't exist,
-- or could not be read.
function Fi.reader(self: Fi, a: (number | string)?, charset: string?): any
	local bufferSize: number? = nil
	if type(a) == "number" then
		bufferSize = a
	else
		charset = a
	end
	local stream = self:read()
	local ok, reader = pcall(InputStreamReader.new, stream, charset or "UTF-8")
	if not ok then
		Streams.close(stream)
		return ioError(`Error reading file: {self:toString()}`, reader)
	end
	return if bufferSize ~= nil then BufferedReader.new(reader, bufferSize) else reader
end

-- Reads the entire file into a string using the specified charset, UTF-8 by default. Errors if the file handle
-- represents a directory, doesn't exist, or could not be read.
function Fi.readString(self: Fi, charset: string?): string
	local input = self:read()
	local ok, text = pcall(function()
		return InputStreamReader.new(input, charset):readAll()
	end)
	Streams.close(input)
	if not ok then
		return ioError(`Error reading layout file: {self:toString()}`, text)
	end
	return text
end

local function estimateLength(self: Fi): number
	local length = Num.int32(self:length())
	return if length ~= 0 then length else 512
end

-- readBytes(): the entire file. readBytes(bytes, offset, size): reads up to size bytes of the file into bytes, which must
-- be big enough to hold them, from offset. Returns the number of bytes read, less offset (as upstream's does).
function Fi.readBytes(self: Fi, bytes: buffer?, offset: number?, size: number?): any
	local input = self:read()
	if bytes == nil then
		local ok, result = pcall(function()
			return Streams.copyBytes(input, estimateLength(self))
		end)
		Streams.close(input)
		if not ok then
			return ioError(`Error reading file: {self:toString()}`, result)
		end
		return result
	end
	local from, count = offset :: number, size :: number
	local position = 0
	local ok, e = pcall(function()
		while true do
			local n = input:read(bytes, from + position, count - position)
			if n <= 0 then
				break
			end
			position += n
		end
	end)
	Streams.close(input)
	if not ok then
		ioError(`Error reading file: {self:toString()}`, e)
	end
	return position - from
end

-- Returns a new ByteArrayInputStream containing all the bytes in this file.
function Fi.readByteStream(self: Fi): ByteArrayInputStream.ByteArrayInputStream
	return ByteArrayInputStream.new(self:readBytes())
end

-- The file's bytes, read only. Errors if this file handle represents a directory, doesn't exist, or could not be read,
-- or is a classpath file.
function Fi.map(self: Fi): buffer
	if self.typeField == FileType.classpath then
		return arcError(`Cannot map a classpath file: {self:toString()}`)
	end
	if not self.fileField:isFile() then
		return arcError(`Error memory mapping file: {self:toString()} ({self.typeField.name})`)
	end
	return FileSystem.current.read(self.fileField:getCanonicalPath())
end

function Fi.writes(self: Fi, append: boolean?): Writes.Writes
	return Writes.new(DataOutputStream.new(self:write(append == true, Streams.defaultBufferSize)))
end

function Fi.reads(self: Fi): Reads.Reads
	return Reads.new(DataInputStream.new(self:read(Streams.defaultBufferSize)))
end

function Fi.writesDeflate(self: Fi): Writes.Writes
	return Writes.new(DataOutputStream.new(DeflaterOutputStream.new(self:write(false, Streams.defaultBufferSize))))
end

function Fi.readsDeflate(self: Fi): Reads.Reads
	return Reads.new(DataInputStream.new(InflaterInputStream.new(self:read(Streams.defaultBufferSize))))
end

-- Errors for the types that can't be changed: "Cannot <what> a classpath file: ...".
local function checkWritable(self: Fi, what: string, internal: string?)
	if self.typeField == FileType.classpath then
		arcError(`Cannot {what} a classpath file: {self.fileField:toString()}`)
	elseif self.typeField == FileType.internal then
		arcError(`Cannot {internal or what} an internal file: {self.fileField:toString()}`)
	end
end

-- write(append?, bufferSize?): returns a stream for writing to this file. Parent directories will be created if
-- necessary. If append is false, as by default, this file will be overwritten if it exists, otherwise it will be appended.
-- Errors if this file handle represents a directory, if it is a classpath or internal file, or if it could not be written.
-- write(input, append): reads the remaining bytes from the stream and writes them to this file. The stream is closed.
function Fi.write(self: Fi, a: any, b: any): any
	if type(a) == "table" then
		local output: any = nil
		local ok, e = (pcall :: any)(function()
			output = self:write(b)
			Streams.copy(a, output)
		end)
		Streams.close(a)
		Streams.close(output)
		if not ok then
			arcError(`Error stream writing to file: {where(self)}`, e)
		end
		return nil
	end
	checkWritable(self, "write to")
	self:parent():mkdirs()
	local ok, output = pcall(FileOutputStream.new, self:file(), a == true)
	if not ok then
		if self:file():isDirectory() then
			return arcError(`Cannot open a stream to a directory: {where(self)}`, output)
		end
		return arcError(`Error writing file: {where(self)}`, output)
	end
	return output
end

-- Returns a writer for writing to this file, in UTF-8 by default. Parent directories will be created if necessary. If
-- append is false, this file will be overwritten if it exists, otherwise it will be appended. Errors as write does.
function Fi.writer(self: Fi, append: boolean, charset: string?): any
	local output = self:write(append)
	local ok, writer = pcall(OutputStreamWriter.new, output, charset)
	if not ok then
		return ioError(`Error writing file: {where(self)}`, writer)
	end
	return writer
end

-- See PixmapIO's writePng.
function Fi.writePng(self: Fi, pixmap: any)
	(require :: any)("../graphics/PixmapIO").writePng(self, pixmap)
end

-- Writes the string to the file using the specified charset. Parent directories will be created if necessary. Errors as
-- write does.
function Fi.writeString(self: Fi, text: string, append: boolean?, charset: string?)
	local writer: any = nil
	local ok, e = (pcall :: any)(function()
		writer = self:writer(append == true, charset)
		writer:write(text)
	end)
	Streams.close(writer)
	if not ok then
		arcError(`Error writing file: {where(self)}`, e)
	end
end

-- writeBytes(bytes, append?) and writeBytes(bytes, offset, length, append): writes the bytes to the file. Parent
-- directories will be created if necessary. Errors as write does.
function Fi.writeBytes(self: Fi, bytes: buffer, a: any, length: number?, append: boolean?)
	local part = type(a) == "number"
	local output = self:write(if part then append else a)
	local ok, e = pcall(function()
		if part then
			output:write(bytes, a, length)
		else
			output:write(bytes)
		end
	end)
	Streams.close(output)
	if not ok then
		ioError(`Error writing file: {where(self)}`, e)
	end
end

-- Recursively iterates through all files in this directory. Directories are not handled.
function Fi.walk(self: Fi, cons: (Fi) -> ())
	if self:isDirectory() then
		for _, file in self:list() do
			file:walk(cons)
		end
	else
		cons(self)
	end
end

-- Recursively iterates through all files in this directory and adds them, those that pass the test if there is one, to
-- a new Seq. Directories are not handled.
function Fi.findAll(self: Fi, test: ((Fi) -> boolean)?): Seq.Seq
	local out = Seq.new()
	self:walk(function(f)
		if test == nil or test(f) then
			out:add(f)
		end
	end)
	return out
end

-- Equivalent to list(), but returns a Seq.
function Fi.seq(self: Fi): Seq.Seq
	return Seq.with(table.unpack(self:list()))
end

-- Returns the paths to the children of this directory: all of them, those with a suffix, or those a function of a File
-- accepts. Returns an empty list if this file handle represents a file and not a directory. Errors if this file is a
-- classpath file.
function Fi.list(self: Fi, filter: (string | (File.File) -> boolean)?): { Fi }
	return self:listFilenameFilter(function(_: File.File, path: string): boolean
		if filter == nil then
			return true
		elseif type(filter) == "string" then
			return filter == "" or string.sub(path, -#filter) == filter
		end
		return filter(self:child(path):file())
	end)
end

-- list(FilenameFilter): the children whose directory and name the function accepts.
function Fi.listFilenameFilter(self: Fi, filter: (dir: File.File, name: string) -> boolean): { Fi }
	if self.typeField == FileType.classpath then
		return arcError(`Cannot list a classpath directory: {self.fileField:toString()}`)
	end
	local file = self:file()
	local handles = {}
	for _, path in file:list() or {} do
		if filter(file, path) then
			table.insert(handles, self:child(path))
		end
	end
	return handles
end

-- Returns true if this file is a directory. Always returns false for classpath files.
function Fi.isDirectory(self: Fi): boolean
	if self.typeField == FileType.classpath then
		return false
	end
	return self:file():isDirectory()
end

-- Returns a handle to the child with the specified name.
function Fi.child(self: Fi, name: string): Fi
	if self.fileField:getPath() == "" then
		return Fi.new(File.new(name), self.typeField)
	end
	return Fi.new(File.new(self.fileField, name), self.typeField)
end

-- Returns a handle to the sibling with the specified name. Errors if this file is the root.
function Fi.sibling(self: Fi, name: string): Fi
	if self.fileField:getPath() == "" then
		return arcError("Cannot get the sibling of the root.")
	end
	return Fi.new(File.new(self.fileField:getParent(), name), self.typeField)
end

function Fi.parent(self: Fi): Fi?
	local parent = self.fileField:getParentFile()
	if parent == nil then
		parent = File.new(if self.typeField == FileType.absolute then "/" else "")
	end
	return Fi.new(parent, self.typeField)
end

-- Errors if this file handle is a classpath or internal file.
function Fi.mkdirs(self: Fi): boolean
	checkWritable(self, "mkdirs with")
	return self:file():mkdirs()
end

-- Returns true if the file exists.
function Fi.exists(self: Fi): boolean
	local type_ = self.typeField
	if type_ == FileType.internal or type_ == FileType.classpath then
		if type_ == FileType.internal and self:file():exists() then
			return true
		end
		local path, has = forward(self.fileField:getPath()), FileSystem.current.hasResource
		return if has ~= nil then has(path) else FileSystem.current.resource(path) ~= nil
	end
	return self:file():exists()
end

-- Deletes this file or empty directory and returns success. Will not delete a directory that has children. Errors if
-- this file handle is a classpath or internal file.
function Fi.delete(self: Fi): boolean
	checkWritable(self, "delete")
	return self:file():delete()
end

-- Deletes this file or directory and all children, recursively. Errors if this file handle is a classpath or internal
-- file.
function Fi.deleteDirectory(self: Fi): boolean
	checkWritable(self, "delete")
	return deleteDirectory(self:file())
end

-- Deletes all children of this directory, recursively. Optionally preserving the folder structure. Errors if this file
-- handle is a classpath or internal file.
function Fi.emptyDirectory(self: Fi, preserveTree: boolean?)
	checkWritable(self, "delete")
	emptyDirectory(self:file(), preserveTree == true)
end

-- Copies this file or directory to the specified file or directory. If this handle is a file, then 1) if the destination
-- is a file, it is overwritten, or 2) if the destination is a directory, this file is copied into it, or 3) if the
-- destination doesn't exist, mkdirs() is called on the destination's parent and this file is copied into it with a new
-- name. If this handle is a directory, then 1) if the destination is a file, it errors, or 2) if the destination is a
-- directory, this directory is copied into it recursively, overwriting existing files, or 3) if the destination doesn't
-- exist, mkdirs() is called on the destination and this directory is copied into it recursively. Errors if the
-- destination file handle is a classpath or internal file, or copying failed.
function Fi.copyTo(self: Fi, dest: Fi)
	if not self:isDirectory() then
		if dest:isDirectory() then
			dest = dest:child(self:name())
		end
		copyFile(self, dest)
		return
	end
	if dest:exists() then
		if not dest:isDirectory() then
			arcError(`Destination exists but is not a directory: {dest:toString()}`)
		end
	else
		dest:mkdirs()
		if not dest:isDirectory() then
			arcError(`Destination directory cannot be created: {dest:toString()}`)
		end
	end
	copyDirectory(self, dest:child(self:name()))
end

-- Copies the contents of this folder into another folder. Unlike copyTo, this only copies the *contents*, not this folder
-- itself. Errors if this or dest is not a valid directory, or copying fails.
function Fi.copyFilesTo(self: Fi, dest: Fi)
	if not self:isDirectory() then
		arcError(`Source folder must be a directory: {self:toString()}`)
	end
	if dest:exists() and not dest:isDirectory() then
		arcError(`Destination folder must be a directory: {dest:toString()}`)
	end

	dest:mkdirs()

	copyDirectory(self, dest)
end

-- Moves this file to the specified file, overwriting the file if it already exists. Errors if the source or destination
-- file handle is a classpath or internal file.
function Fi.moveTo(self: Fi, dest: Fi)
	checkWritable(self, "move")
	if self.typeField == FileType.absolute or self.typeField == FileType.external then
		-- Try rename for efficiency and to change case on case-insensitive file systems.
		if self:file():renameTo(dest:file()) then
			return
		end
	end
	self:copyTo(dest)
	self:delete()
	if self:exists() and self:isDirectory() then
		self:deleteDirectory()
	end
end

-- Returns the length in bytes of this file, or 0 if this file is a directory, does not exist, or the size cannot
-- otherwise be determined.
function Fi.length(self: Fi): number
	local type_ = self.typeField
	if type_ == FileType.classpath or (type_ == FileType.internal and not self.fileField:exists()) then
		return self:read():available()
	end
	return self:file():length()
end

-- Returns the last modified time in milliseconds for this file. Zero is returned if the file doesn't exist, and for
-- classpath files.
function Fi.lastModified(self: Fi): number
	return self:file():lastModified()
end

function Fi.equals(self: Fi, other: any): boolean
	return Fi.instanceOf(other) and self.typeField == other.typeField and self:path() == other:path()
end

-- Java's changes from run to run, as an enum constant's does.
function Fi.hashCode(self: Fi): number
	local hash = 37 + Obj.hashCode(self.typeField)
	return Num.int32(Num.int32(hash) * 67 + Obj.stringHashCode(self:path()))
end

function Fi.compareTo(self: Fi, fi: Fi): number
	return self.fileField:compareTo(fi.fileField)
end

function Fi.toString(self: Fi): string
	return forward(self.fileField:getPath())
end

return Fi
