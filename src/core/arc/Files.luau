--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Files.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's default methods, to inherit.

-- Provides standard access to the filesystem, classpath, Android SD card, and Android assets directory.
--
-- A host's class has this one as its metatable and defines the abstract methods, or takes MockFiles, which opens paths as
-- they are:
--   get(path, type): Fi              a handle for a file or directory; the type says how the path is resolved
--   getExternalStoragePath(): string the SD card on Android, the user's home directory on the desktop
--   isExternalStorageAvailable(): boolean
--   getLocalStoragePath(): string    the private files directory on Android, the jar's on the desktop
--   isLocalStorageAvailable(): boolean
-- @author mzechner
-- @author Nathan Sweet
local JavaEnum = require("../java/JavaEnum")

local Files = {}
Files.__index = Files

-- Indicates how to resolve a path to a file.
local FileType = table.freeze({
	-- Path relative to the root of the classpath. Classpath files are always readonly. Here the classpath is what the
	-- host's FileSystem.resource finds.
	classpath = JavaEnum.value("classpath", 0),
	-- Path relative to the asset directory on Android and to the application's root directory on the desktop. If the file
	-- is not found, then the classpath is checked. Internal files are always readonly.
	internal = JavaEnum.value("internal", 1),
	-- Path relative to the root of the SD card on Android and to the home directory of the current user on the desktop.
	external = JavaEnum.value("external", 2),
	-- Path that is a fully qualified, absolute filesystem path.
	absolute = JavaEnum.value("absolute", 3),
	-- Path relative to the private files directory on Android and to the application's root directory on the desktop.
	local_ = JavaEnum.value("local", 4),
})
Files.FileType = FileType

function Files.classpath(self: any, path: string): any
	return self:get(path, FileType.classpath)
end

function Files.internal(self: any, path: string): any
	return self:get(path, FileType.internal)
end

function Files.external(self: any, path: string): any
	return self:get(path, FileType.external)
end

function Files.absolute(self: any, path: string): any
	return self:get(path, FileType.absolute)
end

-- local(path): `local` is a Luau keyword.
function Files.localString(self: any, path: string): any
	return self:get(path, FileType.local_)
end

-- Convenience method that returns a cache file handle.
function Files.cache(self: any, path: string): any
	return self:get(self:getCachePath(), FileType.absolute):child(path)
end

-- Returns the absolute path to the cache directory.
function Files.getCachePath(self: any): string
	return self:localString("cache"):absolutePath()
end

-- Returns, on iOS, the internal path to the assets directory. Not used on other platforms.
function Files.getInternalStoragePath(_self: any): string
	return ""
end

return table.freeze(Files)
