--!strict
-- Rodustry: original file (GPL-3.0).
-- ZipOutputStream's bytes and errors against Java's: data/upstream/vectors/zipwrites.json, from tools/extract/VectorsArcZip.java,
-- whose header says what a step is.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local File = require("../../../src/core/java/File")
local FileOutputStream = require("../../../src/core/java/FileOutputStream")
local FileSystem = require("../../../src/core/java/FileSystem")
local Time = require("../../../src/core/arc/util/Time")
local ZipFile = require("../../../src/core/java/ZipFile")
local ZipOutputStream = require("../../../src/core/java/ZipOutputStream")

local null = {}
local vectors = json.decode(fs.readFile("data/upstream/vectors/zipwrites.json"), { null = null })

local function hex(bytes: buffer): string
	return (string.gsub(buffer.tostring(bytes), ".", function(ch)
		return string.format("%02x", string.byte(ch))
	end))
end

local STEPS: { [string]: (zip: any, a: any, b: any) -> () } = {
	put = function(zip, name, time)
		local entry = ZipFile.ZipEntry.new(name)
		entry:setTime(time)
		zip:putNextEntry(entry)
	end,
	write = function(zip, text, times)
		zip:write(buffer.fromstring(string.rep(text, times)))
	end,
	byte = function(zip, number)
		zip:write(number)
	end,
	close = function(zip)
		zip:closeEntry()
	end,
	finish = function(zip)
		zip:finish()
	end,
	["end"] = function(zip)
		zip:close()
	end,
}

return {
	["a zip is Java's to the byte, and so are its errors"] = function()
		assert.equal(#vectors, 300)
		for n, case in vectors do
			local out = ByteArrayOutputStream.new()
			local zip = ZipOutputStream.new(out)
			for i, step in case[1] do
				local ok, e = pcall(STEPS[step[1]], zip, step[2], step[3])
				local want = case[2][i]
				assert.equal(if ok then nil else e, if want == null then nil else want, `zip {n}, step {i}: {step[1]}`)
			end
			assert.equal(hex(out:toByteArray()), case[3], `zip {n}`)
		end
	end,
	["ZipFile reads what it writes, at the time it is unless told"] = function()
		local system = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local ok, e = pcall(function()
			local file = File.new("/a.zip")
			local zip = ZipOutputStream.new(FileOutputStream.new(file))
			local entry = ZipFile.ZipEntry.new("b/c")
			zip:putNextEntry(entry)
			assert.equal(entry.time, Time.millis())
			zip:write(buffer.fromstring("xabcx"), 1, 3)
			zip:close()
			local read = ZipFile.new(file)
			local entries = read:entries()
			assert.equal(#entries, 1)
			assert.equal(entries[1]:getName(), "b/c")
			assert.equal(entries[1]:getSize(), 3)
			assert.equal(buffer.tostring(read:getInputStream(entries[1]):readAllBytes()), "abc")
		end)
		FileSystem.current = system
		if not ok then
			error(e, 0)
		end
	end,
	["an offset without a length writes it all"] = function()
		local out = ByteArrayOutputStream.new()
		local zip = ZipOutputStream.new(out)
		zip:putNextEntry(ZipFile.ZipEntry.new("a"));
		(zip :: any):write(buffer.fromstring("abc"), 1)
		zip:close()
		local all = ByteArrayOutputStream.new()
		zip = ZipOutputStream.new(all)
		zip:putNextEntry(ZipFile.ZipEntry.new("a"))
		zip:write(buffer.fromstring("abc"))
		zip:close()
		assert.equal(hex(out:toByteArray()), hex(all:toByteArray()))
	end,
	["a range outside the bytes, and a time past 2099, error"] = function()
		local zip = ZipOutputStream.new(ByteArrayOutputStream.new())
		for _, range in { { 2, 2 }, { -1, 2 }, { 2, -1 }, { 0, 4 } } do
			assert.errors(function()
				zip:write(buffer.create(3), range[1], range[2])
			end, "IndexOutOfBoundsException")
		end
		assert.errors(function()
			local entry = ZipFile.ZipEntry.new("a")
			entry:setTime(4102444800000)
			zip:putNextEntry(entry)
		end, "not yet ported")
	end,
}
