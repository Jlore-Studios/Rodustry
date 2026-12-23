--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.files.ZipFi and java.util.zip.ZipFile: zips Java made, whole and damaged, with every file ZipFi finds in each, in
-- order, or the error it raises (data/upstream/vectors/zips.json, from tools/extract/VectorsArc.java).
local fs = require("@lune/fs")
local assert = require("../../../assert")
local io = require("../../../io")
local json = require("../../../../tools/json")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local ZipFi = require("../../../../src/core/arc/files/ZipFi")

local vectors = json.decode(fs.readFile("data/upstream/vectors/zips.json"))

-- Runs f on a file system of its own.
local function isolated(f: () -> ())
	local before = FileSystem.current
	FileSystem.current = FileSystem.memory()
	local ok, e = pcall(f :: () -> any)
	FileSystem.current = before
	if not ok then
		error(e, 0)
	end
end

-- An error without the packages of the classes it names.
local function short(text: any): string
	return (string.gsub(tostring(text), "%l+%.%l[%l.]*%.(%u)", "%1"))
end

-- What VectorsArc.java's zipDump writes.
local function dump(zip: any): ({ any }, { any })
	local all, todo, seen = {}, { zip }, { [zip] = true }
	local i = 1
	while i <= #todo do
		local f = todo[i]
		i += 1
		local children = {}
		for _, child in f:list() do
			table.insert(children, child:path())
			if not seen[child] then
				seen[child] = true
				table.insert(todo, child)
			end
		end
		local parent = f:parent()
		local ok, text = pcall(f.readString, f)
		table.insert(all, {
			f:path(),
			f:name(),
			f:toString(),
			f:extension(),
			f:isDirectory(),
			f:length(),
			if parent then parent:path() else "null",
			children,
			if ok then text else "!" .. short(text),
		})
	end
	local found, none = zip:child("a.txt"), zip:child("nothing")
	return all, { found:path(), found:exists(), none:path(), none:exists(), zip:findAll().size, zip:delete() }
end

return {
	["every zip's files, or its error, are Java's"] = function()
		local errors = 0
		for i, case in vectors do
			isolated(function()
				local file = Fi.new("/tmp/z")
				file:writeBytes(io.unhex(case.zip))
				local ok, all, rest = pcall(function()
					return dump(ZipFi.new(file))
				end)
				if case.error ~= nil then
					assert.equal(if ok then "none" else short(all), short(case.error), `zip {i}`)
					errors += 1
					return
				end
				if not ok then
					error(`zip {i}: {all}`, 0)
				end
				for j, row in case.files do
					row[7] = if type(row[7]) == "string" then row[7] else "null"
					row[9] = short(row[9])
					assert.equal(all[j], row, `zip {i}, file {j}`)
				end
				assert.equal(#all, #case.files, `zip {i}`)
				assert.equal(rest, case.rest, `zip {i}`)
			end)
		end
		assert.truthy(errors >= 8, "errors")
	end,

	["a filtered list, a missing zip, a folder, and a closed one"] = function()
		isolated(function()
			local file = Fi.new("/tmp/z")
			assert.errors(function()
				ZipFi.new(file)
			end, "NoSuchFileException: /tmp/z")
			file:mkdirs()
			assert.errors(function()
				ZipFi.new(file)
			end, "ArcRuntimeException: ")
			file:delete()
			file:writeBytes(io.unhex(vectors[2].zip))
			local zip = ZipFi.new(file)
			-- as Java's: only list() is ZipFi's own, and the others look for the folder on the disk
			assert.equal(#zip:list(".txt"), 0)
			assert.truthy(zip:exists() and Fi.instanceOf(zip))
			assert.equal(zip:child("d"):child("b.txt"):parent(), zip:child("d"))
			local a = zip:child("a.txt")
			zip:delete()
			assert.errors(function()
				a:read()
			end, "IllegalStateException: zip file closed")
			assert.truthy(file:exists(), "delete only closes it")
		end)
	end,

	["a zip64 archive isn't ported"] = function()
		isolated(function()
			local bytes = io.unhex(vectors[2].zip)
			local at = buffer.len(bytes) - 22
			while buffer.readu32(bytes, at) ~= 0x06054b50 do
				at -= 1
			end
			buffer.writeu16(bytes, at + 10, 0xffff)
			local file = Fi.new("/tmp/z")
			file:writeBytes(bytes)
			assert.errors(function()
				ZipFi.new(file)
			end, "Not yet ported: a zip64 archive")
		end)
	end,
}
