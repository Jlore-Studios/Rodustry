--!strict
-- Rodustry: derived from Arc arc-core/src/arc/files/ZipFi.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the zip is java/ZipFile's; a subclass's metatable is Fi.

-- A FileHandle meant for easily representing and reading the contents of a zip/jar file.
--
-- ZipFi.new(zipFileLoc) is the zip's root; its children are ZipFis too. Java's fields children, parent and path are
-- childrenField, parentField and pathField, beside the methods. Paths are read by Java's chars where that shows: a slash
-- is one byte either way.
local ArcSeq = require("../struct/Seq")
local Fi = require("./Fi")
local File = require("../../java/File")
local FileType = require("../Files").FileType
local ObjectMap = require("../struct/ObjectMap")
local ObjectSet = require("../struct/ObjectSet")
local Throwable = require("../../java/Throwable")
local ZipFile = require("../../java/ZipFile")

local ZipFi: any = setmetatable({}, Fi)
ZipFi.__index = ZipFi

export type ZipFi = any

local function make(name: string, entry: any, zip: ZipFile.ZipFile, allFiles: any, allDirectories: any): ZipFi
	local self: any = Fi.new(File.new(name), FileType.absolute)
	self.childrenField = nil
	self.parentField = nil
	self.pathField = string.gsub(name, "\\", "/")
	self.allFiles = allFiles
	self.allDirectories = allDirectories
	self.entry = entry
	self.zip = zip
	return setmetatable(self, ZipFi)
end

function ZipFi.new(zipFileLoc: Fi.Fi): ZipFi
	local ok, zip = pcall(ZipFile.new, zipFileLoc:file())
	if not ok then
		local cause = Throwable.of(zip)
		error(Throwable.new("arc.util.ArcRuntimeException", cause:toString(), cause), 0)
	end
	local self = make("", nil, zip, ArcSeq.new(), ArcSeq.new())

	local byName = ObjectMap.new()
	local paths = ObjectSet.new()
	for _, e in zip:entries() do
		byName:put(e:getName(), e)
	end

	for _, e in zip:entries() do
		local path = string.gsub(e:getName(), "\\", "/")
		paths:add(path)
		while string.find(path, "/", 1, true) and path ~= "/" and string.find(string.sub(path, 1, -2), "/", 1, true) do
			-- up to the last slash that isn't at the end
			path = string.match(path, "^(.*)/[^/]*$") :: string
			if string.sub(path, -1) ~= "/" then
				paths:add(path .. "/")
			else
				paths:add(path)
			end
		end
	end

	if paths:contains("/") then
		self.fileField = File.new("/")
		paths:remove("/")
	end

	for _, s in paths do
		local entry = byName:get(s)
		local file = make(s, entry, zip, self.allFiles, self.allDirectories)
		self.allFiles:add(file)

		if file:isDirectory() then
			self.allDirectories:add(file)
		end
	end

	self.allFiles:add(self)
	self.allDirectories:add(self)
	return self
end

function ZipFi.delete(self: ZipFi): boolean
	self.zip:close()
	return true
end

function ZipFi.exists(_self: ZipFi): boolean
	return true
end

function ZipFi.child(self: ZipFi, name: string): Fi.Fi
	for _, child in self:list() do
		if child:name() == name then
			return child
		end
	end

	local missing = Fi.new(File.new(self.fileField, name))
	missing.exists = function(): boolean
		return false
	end
	return missing
end

function ZipFi.name(self: ZipFi): string
	return self.fileField:getName()
end

function ZipFi.path(self: ZipFi): string
	return self.pathField
end

local function isChild(file: ZipFi, dir: ZipFi): boolean
	local path, dirPath = file:path(), dir:path()
	if dir == file or string.sub(path, 1, #dirPath) ~= dirPath then
		return false
	end
	local rest = string.sub(path, #dirPath + 2)
	local _, slashes = string.gsub(rest, "/", "")
	return slashes == 0 -- do not allow extra slashes in the path
		or (string.sub(path, -1) == "/" and slashes == 1)
end

function ZipFi.parent(self: ZipFi): Fi.Fi?
	-- root
	if self.pathField == "" then
		return nil
	end

	if self.parentField == nil then
		self.parentField = self.allDirectories:find(function(other)
			return isChild(self, other)
		end)
	end

	return self.parentField
end

function ZipFi.list(self: ZipFi, filter: any): { Fi.Fi }
	if filter ~= nil then
		return Fi.list(self, filter)
	end
	if self.childrenField == nil then
		self.childrenField = self.allFiles
			:select(function(f)
				return f.parentField == self or isChild(f, self)
			end)
			:toArray()
	end

	return self.childrenField
end

function ZipFi.isDirectory(self: ZipFi): boolean
	return self.entry == nil or self.entry:isDirectory()
end

function ZipFi.read(self: ZipFi, _bufferSize: number?): any
	if self.entry == nil then
		error("RuntimeException: Not permitted.", 0)
	end
	local ok, input = pcall(self.zip.getInputStream, self.zip, self.entry)
	if not ok then
		-- Java wraps an IOException; a closed zip's error is its own
		error(
			if string.find(tostring(input), "IllegalStateException", 1, true)
				then input
				else `RuntimeException: {Throwable.of(input):toString()}`,
			0
		)
	end
	return input
end

function ZipFi.length(self: ZipFi): number
	return if self:isDirectory() then 0 else self.entry:getSize()
end

function ZipFi.toString(self: ZipFi): string
	return self:path()
end

return ZipFi
