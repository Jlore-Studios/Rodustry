--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.files.Fi: scripts of calls on files, run in Java in a temporary folder and here in memory, with what each call
-- returned or raised and the files there were at the end; and the names of many paths
-- (data/upstream/vectors/files.json, from tools/extract/VectorsArc.java).
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local ByteArrayInputStream = require("../../../../src/core/java/ByteArrayInputStream")
local Core = require("../../../../src/core/arc/Core")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local Files = require("../../../../src/core/arc/Files")
local JavaEnum = require("../../../../src/core/java/JavaEnum")
local JavaString = require("../../../../src/core/java/JavaString")
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local Pixmap = require("../../../../src/core/arc/graphics/Pixmap")
local Throwable = require("../../../../src/core/java/Throwable")
local Time = require("../../../../src/core/arc/util/Time")

local vectors = json.decode(fs.readFile("data/upstream/vectors/files.json"))

-- The temporary folder a script's "$" stands for.
local ROOT = "/tmp/root"

local TYPES: { [string]: any } = {}
for _, type_ in JavaEnum.values(Files.FileType) do
	TYPES[type_.name] = type_
end

local function fi(type_: string, path: string): Fi.Fi
	return Fi.new(string.gsub(path, "^%$", ROOT), TYPES[type_])
end

local function clean(s: string): string
	return (string.gsub(s, "/tmp/root", "$"))
end

local function names(list: { Fi.Fi }): string
	local out = {}
	for i, f in list do
		out[i] = `{clean(f:toString())}:{f:type().name}`
	end
	table.sort(out)
	return table.concat(out, " ")
end

-- Bytes as text, a char each.
local function latin1(bytes: buffer): string
	local out = {}
	for i = 0, buffer.len(bytes) - 1 do
		out[i + 1] = utf8.char(buffer.readu8(bytes, i))
	end
	return table.concat(out)
end

local function utf8Bytes(s: string): buffer
	return buffer.fromstring(JavaString.getBytes(s))
end

-- VectorsArc.java's fileOp, call for call.
local calls: { [string]: (f: Fi.Fi, a: string, b: string) -> any } = {
	exists = function(f)
		return `{f:exists()} {f:isDirectory()}`
	end,
	length = function(f)
		return if f:isDirectory() then "directory" else tostring(f:length())
	end,
	lastModified = function(f)
		return tostring(f:lastModified() == 0)
	end,
	list = function(f)
		return names(f:list())
	end,
	listSuffix = function(f, a)
		return names(f:list(a))
	end,
	listFiles = function(f)
		return names(f:list(function(file)
			return file:isFile()
		end))
	end,
	listNames = function(f)
		return names(f:listFilenameFilter(function(folder, name)
			return #name == 1 and folder:isDirectory()
		end))
	end,
	seq = function(f)
		return tostring(f:seq().size)
	end,
	findAll = function(f)
		return names(f:findAll():toArray())
	end,
	findSuffix = function(f, a)
		return names(f:findAll(function(file)
			return file:extEquals(a)
		end):toArray())
	end,
	mkdirs = function(f)
		return tostring(f:mkdirs())
	end,
	fileMkdir = function(f)
		return tostring(f:file():mkdir())
	end,
	delete = function(f)
		return tostring(f:delete())
	end,
	deleteDirectory = function(f)
		return tostring(f:deleteDirectory())
	end,
	empty = function(f)
		f:emptyDirectory()
	end,
	emptyKeeping = function(f)
		f:emptyDirectory(true)
	end,
	write = function(f, a)
		f:writeString(a)
	end,
	append = function(f, a)
		f:writeString(a, true)
	end,
	writeCharset = function(f, a, b)
		f:writeString(a, false, b)
	end,
	writeBytes = function(f, a)
		f:writeBytes(utf8Bytes(a))
	end,
	appendBytes = function(f, a)
		f:writeBytes(utf8Bytes(a), true)
	end,
	writePart = function(f, a, b)
		f:writeBytes(utf8Bytes(a), 1, tonumber(b), true)
	end,
	writeStream = function(f, a, b)
		f:write(ByteArrayInputStream.new(utf8Bytes(a)), b ~= nil)
	end,
	read = function(f)
		return f:readString()
	end,
	readCharset = function(f, a)
		return f:readString(a)
	end,
	readBytes = function(f)
		return latin1(f:readBytes())
	end,
	readPart = function(f, a, b)
		local into = buffer.create(12)
		local n = f:readBytes(into, tonumber(a), tonumber(b))
		return `{n}:{latin1(into)}`
	end,
	readLine = function(f)
		return f:reader(16):readLine()
	end,
	sha256 = function(f)
		local hash = f:sha256()
		return `{buffer.len(hash)}:{buffer.readu8(hash, 0)}`
	end,
	copyTo = function(f, a, b)
		f:copyTo(fi(a, b))
	end,
	copyFilesTo = function(f, a, b)
		f:copyFilesTo(fi(a, b))
	end,
	moveTo = function(f, a, b)
		f:moveTo(fi(a, b))
	end,
	rename = function(f, a, b)
		return tostring(f:file():renameTo(fi(a, b):file()))
	end,
	deflate = function(f, a)
		local w = f:writesDeflate()
		w:str(a)
		w:i(7)
		w:close()
		local r = f:readsDeflate()
		return `{r:str()}{r:i()} {f:length()}`
	end,
	writes = function(f)
		local w = f:writes()
		w:i(3)
		w:close()
		w = f:writes(true)
		w:s(4)
		w:close()
		local r = f:reads()
		return `{r:i()} {r:s()} {f:length()}`
	end,
}

-- An error's class, by its simple name, and message.
local function errorText(e: any): string
	return (string.gsub(Throwable.of(e):toString(), "^[%l.]+%.", ""))
end

local external: any = setmetatable({}, MockFiles)
external.__index = external
function external.getExternalStoragePath(): string
	return ROOT .. "/external/"
end

local function isolated(f: () -> ())
	local system, files = FileSystem.current, Core.files
	local ok, e = pcall(f :: () -> any)
	FileSystem.current, Core.files = system, files
	if not ok then
		error(e, 0)
	end
end

return {
	["every call of every script does what Java's does"] = function()
		isolated(function()
			Core.files = setmetatable({}, external)
			local count = 0
			for i, script in vectors.scripts do
				FileSystem.current = FileSystem.memory(function()
					return 1000
				end, { ["arc/Core.class"] = buffer.create(1) })
				Fi.new(ROOT):mkdirs()
				for j, row in script do
					local op, want = row[1], row[2]
					local at = `script {i}, call {j}: {table.concat(op, " ")}`
					local ok, got = pcall(calls[op[1]], fi(op[2], op[3]), op[4], op[5])
					if not ok then
						got = "!" .. clean(errorText(got))
						want = string.gsub(tostring(want), "^!([%l.]+)%.", "!")
					elseif got ~= nil then
						got = clean(got)
					end
					assert.equal(got, if type(want) == "string" then want else nil, at)
					count += 1
				end
			end
			assert.truthy(count > 2400, "calls")
		end)
	end,

	["a path's names are Java's"] = function()
		for i, row in vectors.paths do
			local f, internal = Fi.new(row[1]), Fi.new(row[1], Files.FileType.internal)
			local got: { any } = {
				f:path(),
				f:name(),
				f:extension(),
				f:nameWithoutExtension(),
				f:pathWithoutExtension(),
				f:parent():toString(),
				internal:parent():toString(),
				f:toString(),
			}
			for _, ext in { "txt", "PNG", "png", "", "i" .. utf8.char(0x307), "i", utf8.char(0xdf), "SS", "gZ" } do
				table.insert(got, f:extEquals(ext))
			end
			table.insert(got, f:equals(Fi.new(row[1] .. "/")))
			table.insert(got, f:equals(internal))
			assert.equal(got, row[12], row[1])
			for j, other in vectors.paths do
				local at = `{row[1]} and {other[1]}`
				assert.equal(f:child(other[1]):toString(), row[11][j][1], at)
				local ok, sibling = pcall(f.sibling, f, other[1])
				assert.equal(
					if ok then sibling:toString() else "!" .. errorText(sibling),
					(string.gsub(row[11][j][2], "^!([%l.]+)%.", "!")),
					at
				)
			end
			assert.equal(internal:child("x"):type(), Files.FileType.internal, `{i}`)
		end
	end,

	["equal files have one hash, and compare by their paths"] = function()
		assert.equal(Fi.new("a/b"):hashCode(), Fi.new("a//b"):hashCode())
		assert.truthy(Fi.new("a"):hashCode() ~= Fi.new("a", Files.FileType.internal):hashCode())
		assert.equal(Fi.new("a"):compareTo(Fi.new("b")), -1)
		assert.truthy(not Fi.new("a"):equals("a"))
		assert.truthy(Fi.instanceOf(Fi.new("a")) and not Fi.instanceOf({}) and not Fi.instanceOf("a"))
	end,

	["temporary files, map, streams and what isn't ported"] = function()
		isolated(function()
			FileSystem.current = FileSystem.memory()
			local file, folder = Fi.tempFile("abc"), Fi.tempDirectory("abc")
			assert.truthy(file:exists() and not file:isDirectory() and folder:isDirectory())
			file:writeString("abc")
			assert.equal(buffer.tostring(file:map()), "abc")
			assert.equal(file:lastModified(), Time.millis())
			assert.equal(buffer.tostring(file:readByteStream():readAllBytes()), "abc")
			assert.equal(buffer.len(file:sha256()), 32)
			assert.equal(buffer.readu8(file:sha256(), 0), 0xba)
			assert.equal(file:reader("US-ASCII"):read(), 97)
			assert.errors(function()
				folder:map()
			end, "ArcRuntimeException: Error memory mapping file: ")
			assert.errors(function()
				Fi.new("x", Files.FileType.classpath):map()
			end, "ArcRuntimeException: Cannot map a classpath file: x")
			assert.errors(function()
				Fi.tempFile("ab")
			end, "IllegalArgumentException")
			FileSystem.current.temporaryDirectory = "/none"
			assert.errors(function()
				Fi.tempFile("abc")
			end, "ArcRuntimeException: Unable to create temp file.")
			-- What went wrong is the cause.
			local _, thrown = pcall(folder.child, folder, "none")
			_, thrown = pcall(thrown.readBytes, thrown)
			assert.equal(thrown:getMessage(), `Error reading file: {folder:path()}/none (absolute)`)
			assert.equal(
				thrown:getCause():toString(),
				`java.io.FileNotFoundException: {folder:path()}/none (No such file or directory)`
			)
			local image = Fi.get(ROOT .. "/image.png")
			image:writePng(Pixmap.new(3, 2))
			assert.equal(Pixmap.new(image):toString(), "Pixmap:3x2")
			local writer = file:writer(true)
			writer:write("def")
			writer:close()
			writer:close()
			assert.equal(Fi.get(file:path()):readString(), "abcdef")
			assert.errors(function()
				writer:write("g")
			end, "IOException: Stream closed")
		end)
	end,

	["a classpath file is the host's resource"] = function()
		isolated(function()
			FileSystem.current = FileSystem.memory(nil, { ["a/b.txt"] = buffer.fromstring("asset") })
			for _, type_ in { Files.FileType.classpath, Files.FileType.internal, Files.FileType.local_ } do
				local f = Fi.new("a\\b.txt", type_)
				assert.equal(f:readString(), "asset", type_.name)
				-- Java's finds a missing local file's bytes, but not the file
				assert.equal(f:exists(), type_ ~= Files.FileType.local_, type_.name)
				assert.equal(f:length(), if type_ == Files.FileType.local_ then 0 else 5, type_.name)
				assert.truthy(not f:isDirectory())
			end
			Fi.new("a\\b.txt"):writeString("file")
			assert.equal(Fi.new("a\\b.txt", Files.FileType.internal):readString(), "file")
			assert.equal(Fi.new("a\\b.txt", Files.FileType.classpath):readString(), "asset")
		end)
	end,

	["Files' shorthands give each type, and MockFiles any path"] = function()
		isolated(function()
			local files = MockFiles.new()
			Core.files = files
			for name, f in
				{
					classpath = files:classpath("a"),
					internal = files:internal("a"),
					external = files:external("a"),
					absolute = files:absolute("a"),
					["local"] = files:localString("a"),
				}
			do
				assert.equal(f:type().name, name)
				assert.equal(f:path(), "a")
			end
			FileSystem.current = FileSystem.memory()
			FileSystem.current.workingDirectory = "/w"
			assert.equal(files:getCachePath(), "/w/cache")
			assert.equal(files:cache("x"):path(), "/w/cache/x")
			assert.equal(files:getLocalStoragePath(), "/w/")
			assert.equal(files:getInternalStoragePath(), "")
			assert.truthy(files:isExternalStorageAvailable() and files:isLocalStorageAvailable())
			assert.equal(string.sub(files:getExternalStoragePath(), -1), "/")
		end)
	end,
}
