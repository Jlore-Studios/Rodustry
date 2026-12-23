--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.File, a path and what's there, on the files FileSystem.current holds. Paths are Linux's, as in Java on a server:
-- "/" separates names, and there is one root.
--
-- new(pathname), new(parent, child) and new(parentFile, child) are one function. The methods answer as Java's do on
-- Linux: false or nil where they can't do what they're asked, no error. The list is in the file system's order, where
-- Java's is in any order. A canonical path only drops ".", ".." and double slashes, since there are no links.
local FileSystem = require("./FileSystem")
local Num = require("./Num")
local Obj = require("./Obj")

local File = {}
File.__index = File

export type File = typeof(setmetatable({} :: { path: string }, File))

File.separator = "/"

-- UnixFileSystem.normalize: no double slashes, and none at the end.
local function normalize(path: string): string
	path = string.gsub(path, "/+", "/")
	if #path > 1 and string.sub(path, -1) == "/" then
		path = string.sub(path, 1, -2)
	end
	return path
end

-- UnixFileSystem.resolve(parent, child).
local function resolve(parent: string, child: string): string
	if child == "" or child == "/" then
		return parent
	elseif string.sub(child, 1, 1) == "/" then
		return if parent == "/" then child else parent .. child
	end
	return if parent == "/" then parent .. child else parent .. "/" .. child
end

local function make(path: string): File
	return setmetatable({ path = path }, File)
end

function File.new(parent: any, child: string?): File
	if child == nil then
		if type(parent) ~= "string" then
			error("NullPointerException", 0)
		end
		return make(normalize(parent))
	elseif parent == nil then
		return make(normalize(child))
	end
	local parentPath = if type(parent) == "string" then normalize(parent) else (parent :: File).path
	-- an empty parent is the root, as Java's getDefaultParent
	return make(resolve(if parentPath == "" then "/" else parentPath, normalize(child)))
end

function File.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == File
end

function File.getPath(self: File): string
	return self.path
end

function File.getName(self: File): string
	return string.match(self.path, "[^/]*$") :: string
end

function File.getParent(self: File): string?
	local path = self.path
	local parent = string.match(path, "^(.*)/[^/]*$")
	if parent == nil or path == "/" then
		return nil
	end
	return if parent == "" then "/" else parent
end

function File.getParentFile(self: File): File?
	local parent = self:getParent()
	return if parent == nil then nil else make(parent)
end

function File.isAbsolute(self: File): boolean
	return string.sub(self.path, 1, 1) == "/"
end

function File.getAbsolutePath(self: File): string
	return if self:isAbsolute() then self.path else resolve(FileSystem.current.workingDirectory, self.path)
end

function File.getAbsoluteFile(self: File): File
	return make(self:getAbsolutePath())
end

-- The absolute path without "." and "..", which is what the file system knows.
function File.getCanonicalPath(self: File): string
	local names = {}
	for name in string.gmatch(self:getAbsolutePath(), "[^/]+") do
		if name == ".." then
			table.remove(names)
		elseif name ~= "." then
			table.insert(names, name)
		end
	end
	return "/" .. table.concat(names, "/")
end

function File.getCanonicalFile(self: File): File
	return make(self:getCanonicalPath())
end

-- What's there: Java's stat of an empty path finds nothing.
local function stat(self: File): (string?, number, number)
	if self.path == "" then
		return nil, 0, 0
	end
	return FileSystem.current.stat(self:getCanonicalPath())
end

local function kindOf(self: File): string?
	return (stat(self))
end

function File.exists(self: File): boolean
	return kindOf(self) ~= nil
end

function File.isDirectory(self: File): boolean
	return kindOf(self) == "directory"
end

function File.isFile(self: File): boolean
	return kindOf(self) == "file"
end

-- A file's length in bytes. A directory's is unspecified in Java; here it is 0.
function File.length(self: File): number
	local _, length = stat(self)
	return length
end

function File.lastModified(self: File): number
	local _, _, modified = stat(self)
	return modified
end

-- The names in this directory, a Luau array, or nil if it isn't one.
function File.list(self: File): { string }?
	if not self:isDirectory() then
		return nil
	end
	return FileSystem.current.list(self:getCanonicalPath())
end

function File.listFiles(self: File): { File }?
	local names = self:list()
	if names == nil then
		return nil
	end
	local files = {}
	for i, name in names do
		files[i] = File.new(self, name)
	end
	return files
end

-- Whether the directory this path is in exists. (The root is in itself.)
local function parentExists(canonical: string): boolean
	local parent = make(canonical):getParentFile()
	return parent == nil or parent:isDirectory()
end

-- Linux's words for a path that can't be opened: something on the way to it is a file, or isn't there.
function File.whyMissing(self: File): string
	local parent = if self.path == "" then nil else self:getCanonicalFile():getParentFile()
	while parent ~= nil do
		if parent:isFile() then
			return "Not a directory"
		end
		parent = parent:getParentFile()
	end
	return "No such file or directory"
end

function File.mkdir(self: File): boolean
	local path = self:getCanonicalPath()
	if self.path == "" or self:exists() or not parentExists(path) then
		return false
	end
	FileSystem.current.mkdir(path)
	return true
end

function File.mkdirs(self: File): boolean
	if self:exists() then
		return false
	end
	if self:mkdir() then
		return true
	end
	local canonical = self:getCanonicalFile()
	local parent = canonical:getParentFile()
	return parent ~= nil and (parent:mkdirs() or parent:exists()) and canonical:mkdir()
end

-- Deletes the file or empty directory. Returns whether it did.
function File.delete(self: File): boolean
	local kind = kindOf(self)
	local path = self:getCanonicalPath()
	if kind == nil or path == "/" then
		return false
	elseif kind == "directory" and #FileSystem.current.list(path) > 0 then
		return false
	end
	FileSystem.current.delete(path)
	return true
end

-- Linux's rename: over a file, or an empty directory by a directory. Returns whether it did.
function File.renameTo(self: File, dest: File): boolean
	local kind, destKind = kindOf(self), kindOf(dest)
	local from, to = self:getCanonicalPath(), dest:getCanonicalPath()
	if kind == nil or dest.path == "" or from == "/" or not parentExists(to) then
		return false
	elseif from == to then
		return true
	elseif string.sub(to, 1, #from + 1) == from .. "/" then
		return false -- into itself
	elseif destKind ~= nil then
		if destKind ~= kind or (destKind == "directory" and #FileSystem.current.list(to) > 0) then
			return false
		end
		FileSystem.current.delete(to)
	end
	FileSystem.current.rename(from, to)
	return true
end

-- Java picks a random number for the name; this picks the first that is free.
function File.createTempFile(prefix: string, suffix: string?, directory: File?): File
	if #prefix < 3 then
		error(`IllegalArgumentException: Prefix string "{prefix}" too short: length must be at least 3`, 0)
	end
	local dir = directory or File.new(FileSystem.current.temporaryDirectory)
	if not dir:isDirectory() then
		error("IOException: No such file or directory", 0)
	end
	local n = 0
	while true do
		local file = File.new(dir, `{prefix}{n}{suffix or ".tmp"}`)
		if not file:exists() then
			FileSystem.current.write(file:getCanonicalPath(), buffer.create(0))
			return file
		end
		n += 1
	end
end

function File.compareTo(self: File, other: File): number
	return Obj.compareTo(self.path, other.path)
end

function File.equals(self: File, other: any): boolean
	return File.instanceOf(other) and other.path == self.path
end

function File.hashCode(self: File): number
	return Num.int32(bit32.bxor(Obj.stringHashCode(self.path) % 4294967296, 1234321))
end

function File.toString(self: File): string
	return self.path
end

return table.freeze(File)
