--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.File's paths, held to Java's over the paths of data/upstream/vectors/files.json (tools/extract/VectorsArc.java)
-- and every pair of them, and the in-memory FileSystem. What File does to files is in tests/core/arc/files/Fi.spec.luau.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local File = require("../../../src/core/java/File")
local FileInputStream = require("../../../src/core/java/FileInputStream")
local FileOutputStream = require("../../../src/core/java/FileOutputStream")
local FileSystem = require("../../../src/core/java/FileSystem")

local rows = json.decode(fs.readFile("data/upstream/vectors/files.json")).paths

local function orNil(x: any): any
	return if type(x) == "string" then x else nil
end

-- Runs f on a file system of its own.
local function fresh(f: () -> (), clock: (() -> number)?)
	local before = FileSystem.current
	FileSystem.current = FileSystem.memory(clock)
	local ok, e = pcall(f :: () -> any)
	FileSystem.current = before
	if not ok then
		error(e, 0)
	end
end

return {
	["a path's parts are Java's"] = function()
		for _, row in rows do
			local f = File.new(row[1])
			assert.equal(f:getPath(), row[2], row[1])
			assert.equal(f:toString(), row[2], row[1])
			assert.equal(f:getName(), row[3], row[1])
			assert.equal(f:getParent(), orNil(row[4]), row[1])
			local parent = f:getParentFile()
			assert.equal(if parent then parent:getPath() else nil, orNil(row[4]), row[1])
			assert.equal(f:isAbsolute(), row[5], row[1])
			if row[5] then
				assert.equal(f:getAbsolutePath(), row[6], row[1])
				assert.equal(f:getCanonicalPath(), row[7], row[1])
			end
			assert.equal(f:hashCode(), row[8], row[1])
		end
	end,

	["a pair of paths compares and joins as Java's do"] = function()
		for _, row in rows do
			local f = File.new(row[1])
			for i, other in rows do
				local at = `{row[1]} and {other[1]}`
				local g = File.new(other[1])
				assert.equal(math.sign(f:compareTo(g)), row[9][i], at)
				assert.equal(f:equals(g), row[9][i] == 0, at)
				assert.equal(File.new(row[1], other[1]):getPath(), row[10][i][1], at)
				assert.equal(File.new(f, other[1]):getPath(), row[10][i][2], at)
			end
		end
		assert.truthy(not File.new("a"):equals("a"))
		assert.equal(File.new(nil, "a"):getPath(), "a")
		assert.errors(function()
			File.new(nil)
		end, "NullPointerException")
	end,

	["a relative path starts at the working directory"] = function()
		fresh(function()
			assert.equal(File.new("a/../b"):getAbsolutePath(), "/a/../b")
			assert.equal(File.new("a/../b"):getCanonicalPath(), "/b")
			FileSystem.current.workingDirectory = "/home/x"
			assert.equal(File.new("a"):getAbsolutePath(), "/home/x/a")
			assert.equal(File.new(""):getAbsoluteFile():getPath(), "/home/x")
			assert.equal(File.new("../../../a"):getCanonicalPath(), "/a")
			-- "" isn't a file, though its absolute path may be one
			assert.truthy(File.new("home/x"):mkdirs() == true)
		end)
	end,

	["the root and the empty path can't be made, removed or moved"] = function()
		fresh(function()
			local rootFile, empty = File.new("/"), File.new("")
			assert.truthy(rootFile:isDirectory())
			assert.truthy(not empty:exists() and not empty:isDirectory())
			assert.truthy(not rootFile:mkdir() and not rootFile:mkdirs() and not empty:mkdir())
			assert.truthy(not rootFile:renameTo(File.new("/x")) and not File.new("/tmp"):renameTo(empty))
			assert.truthy(File.new("/tmp"):delete())
			assert.truthy(not rootFile:delete(), "even when it's empty")
			assert.equal(File.new("/none"):list(), nil)
			assert.equal(File.new("/none"):listFiles(), nil)
		end)
	end,

	["files and folders change at the clock's time"] = function()
		local now = 5
		fresh(function()
			local folder, file = File.new("/d"), File.new("/d/f")
			folder:mkdir()
			assert.equal(folder:lastModified(), 5)
			now = 6
			FileOutputStream.new(file):close()
			assert.equal(file:lastModified(), 6)
			assert.equal(folder:lastModified(), 6)
			now = 7
			local out = FileOutputStream.new(file, true)
			out:write(65)
			assert.equal(file:length(), 0, "written when it's flushed")
			out:flush()
			assert.equal(file:length(), 1)
			assert.equal(file:lastModified(), 7)
			now = 8
			out:close()
			assert.equal(file:lastModified(), 7, "nothing more to write")
			assert.equal(folder:lastModified(), 6)
			file:renameTo(File.new("/g"))
			assert.equal(File.new("/g"):lastModified(), 7)
			assert.equal(folder:lastModified(), 8)
			assert.equal(File.new("/none"):lastModified(), 0)
			now = 9
			assert.truthy(File.new("/g"):renameTo(File.new("/x/../g")))
			assert.equal(File.new("/g"):length(), 1, "moved onto itself, it stays")
			FileOutputStream.new("/g", true):close()
			assert.equal(File.new("/g"):lastModified(), 7, "nothing appended")
		end, function()
			return now
		end)
	end,

	["createTempFile makes a new file each time"] = function()
		fresh(function()
			local a, b = File.createTempFile("abc"), File.createTempFile("abc", ".x")
			local c = File.createTempFile("abc")
			assert.truthy(a:isFile() and b:isFile() and c:isFile())
			assert.truthy(not a:equals(c))
			assert.equal(a:getParent(), "/tmp")
			assert.equal(string.sub(b:getName(), -2), ".x")
			assert.errors(function()
				File.createTempFile("ab")
			end, 'IllegalArgumentException: Prefix string "ab" too short: length must be at least 3')
			assert.errors(function()
				File.createTempFile("abc", nil, File.new("/none"))
			end, "IOException: No such file or directory")
		end)
	end,

	["streams: Linux's reasons, a closed stream, and what's written since it opened"] = function()
		fresh(function()
			local function write(path: string, text: string)
				local out = FileOutputStream.new(path)
				out:write(buffer.fromstring(text))
				out:close()
			end
			write("/f", "abc")
			for path, why in
				{
					["/none"] = "No such file or directory",
					["/none/x"] = "No such file or directory",
					["/f/x"] = "Not a directory",
					["/f/x/y"] = "Not a directory",
					["/tmp"] = "Is a directory",
				}
			do
				assert.errors(function()
					FileInputStream.new(path)
				end, `FileNotFoundException: {path} ({why})`)
				if path ~= "/none" then
					assert.errors(function()
						FileOutputStream.new(path)
					end, `FileNotFoundException: {path} ({why})`)
				end
			end
			local input = FileInputStream.new("/f")
			write("/f", "changed")
			assert.equal(input:available(), 7)
			assert.equal(input:skip(2), 2)
			assert.equal(input:read(), string.byte("a"))
			assert.equal(buffer.tostring(input:readAllBytes()), "nged")
			assert.equal(input:read(buffer.create(3), 0, 0), 0)
			assert.equal(input:read(), -1)
			input:close()
			for _, method in { "read", "available", "readAllBytes" } do
				assert.errors(function()
					input[method](input)
				end, "IOException: Stream Closed")
			end
			local out = FileOutputStream.new("/f")
			assert.equal(File.new("/f"):length(), 0, "opening it empties it")
			out:close()
			out:close()
			assert.errors(function()
				out:write(1)
			end, "IOException: Stream Closed")
			local gone = FileInputStream.new("/f")
			File.new("/f"):delete()
			assert.errors(function()
				gone:read()
			end, "Not yet ported")
		end)
	end,

	["the memory file system's bytes are nobody else's"] = function()
		local data = buffer.fromstring("ab")
		local memory = FileSystem.memory(nil, { ["x/y"] = data })
		local copy = memory.resource("x/y") :: buffer
		buffer.writeu8(copy, 0, 0)
		assert.equal(buffer.tostring(memory.resource("x/y") :: buffer), "ab")
		assert.equal(memory.resource("x"), nil)
		memory.write("/f", buffer.fromstring("cd"))
		buffer.writeu8(memory.read("/f"), 0, 0)
		assert.equal(buffer.tostring(memory.read("/f")), "cd")
		memory.mkdir("/b")
		memory.mkdir("/a")
		assert.equal(memory.list("/"), { "a", "b", "f", "tmp" })
	end,
}
