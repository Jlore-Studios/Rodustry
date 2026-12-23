--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.FileInputStream: a file's bytes (File, or its path). InputStream's header says how the stream modules translate
-- Java. It errors as Java's does on Linux, "FileNotFoundException: a/b (No such file or directory)" and "(Is a
-- directory)". Unlike Java's it can also mark and reset, as the BufferedInputStream around one can.
--
-- The whole file is read at the first use, not as the stream opens: Java's sees what's written to the file in between,
-- so copying a file onto itself empties it. Java's also reads on from a file deleted after it opened; this errors.
local File = require("./File")
local FileSystem = require("./FileSystem")
local LazyInputStream = require("./LazyInputStream")

local FileInputStream = setmetatable({}, LazyInputStream)
FileInputStream.__index = FileInputStream

export type FileInputStream = any

function FileInputStream.new(file: File.File | string): FileInputStream
	local f: File.File = if type(file) == "string" then File.new(file) else file
	if not f:exists() then
		error(`FileNotFoundException: {f.path} ({File.whyMissing(f)})`, 0)
	elseif f:isDirectory() then
		error(`FileNotFoundException: {f.path} (Is a directory)`, 0)
	end
	local path = f:getCanonicalPath()
	local self: any = LazyInputStream.new(function(): buffer
		if FileSystem.current.stat(path) ~= "file" then
			error(`Not yet ported: reading {path}, deleted since it was opened`, 0)
		end
		return FileSystem.current.read(path)
	end)
	return setmetatable(self, FileInputStream)
end

return FileInputStream
