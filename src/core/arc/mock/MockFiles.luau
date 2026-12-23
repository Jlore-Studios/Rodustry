--!strict
-- Rodustry: derived from Arc arc-core/src/arc/mock/MockFiles.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a class whose metatable is Files.

-- Files whose paths are opened as they are, whatever their type.
local Fi = require("../files/Fi")
local File = require("../../java/File")
local Files = require("../Files")
local OS = require("../util/OS")

local MockFiles: any = setmetatable({}, Files :: any)
MockFiles.__index = MockFiles

function MockFiles.new(): any
	return setmetatable({}, MockFiles)
end

function MockFiles.get(_self: any, fileName: string, type_: any): Fi.Fi
	return Fi.new(fileName, type_)
end

function MockFiles.getExternalStoragePath(_self: any): string
	return (OS.userHome or "null") .. File.separator
end

function MockFiles.isExternalStorageAvailable(_self: any): boolean
	return true
end

function MockFiles.getLocalStoragePath(_self: any): string
	return File.new(""):getAbsolutePath() .. File.separator
end

function MockFiles.isLocalStorageAvailable(_self: any): boolean
	return true
end

return MockFiles
