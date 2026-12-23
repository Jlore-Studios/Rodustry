--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.Settings against Java's (data/upstream/vectors/settings.json, from tools/extract/VectorsArc.java): the same puts
-- give the same file, byte for byte; what loading a good, a damaged or a missing file with its backups leaves; and the
-- error each damaged file gives. The getters, autosave, the backups and JSON by hand, from the Java.
local fs = require("@lune/fs")
local assert = require("../../assert")
local io = require("../../io")
local json = require("../../../tools/json")
local Core = require("../../../src/core/arc/Core")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem")
local JavaNumber = require("../../../src/core/java/JavaNumber")
local Log = require("../../../src/core/arc/util/Log")
local Long = require("../../../src/core/java/Long")
local MockFiles = require("../../../src/core/arc/mock/MockFiles")
local MockSettings = require("../../../src/core/arc/mock/MockSettings")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Time = require("../../../src/core/arc/util/Time")

local vectors = json.decode(fs.readFile("data/upstream/vectors/settings.json"))

local scratch = buffer.create(4)

local function float(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

-- Runs f with the log off, on a file system of its own, whose clock is `clock` (0).
local function isolated(f: ({ string }) -> (), clock: (() -> number)?)
	local system, files, logger = FileSystem.current, Core.files, Log.logger
	local lines = {}
	FileSystem.current = FileSystem.memory(clock)
	Core.files = MockFiles.new()
	Log.logger = function(_, text)
		table.insert(lines, text)
	end
	local ok, e = pcall(f :: (...any) -> any, lines)
	FileSystem.current, Core.files, Log.logger = system, files, logger
	if not ok then
		error(e, 0)
	end
end

local function new(): any
	local s = Settings.new()
	s:setDataDirectory(Fi.new("/data"))
	return s
end

-- A value VectorsArc.java wrote, as put takes it, and as get gives it.
local function decode(v: { any }): (any, any)
	local kind, x = v[1], v[2]
	if kind == "Float" then
		return JavaNumber.float(float(x)), float(x)
	elseif kind == "Long" then
		local hi, lo = Long.fromHex(x)
		return JavaNumber.long(hi, lo), Long.toNumber(hi, lo)
	elseif kind == "byte[]" then
		return io.unhex(x), x
	end
	return x, x
end

-- Checks the names, in order, and the values.
local function check(s: any, want: { any }, at: string)
	local keys = s:keys()
	assert.equal(#keys, #want, at)
	for i, row in want do
		assert.equal(keys[i], row[1], `{at}, key {i}`)
		local got = s:get(row[1])
		local _, expected = decode(row[2])
		assert.equal(if type(got) == "buffer" then io.hex(got) else got, expected, `{at}, {row[1]}`)
	end
end

local function short(text: any): string
	return (string.gsub(tostring(text), "%l+%.%l[%l.]*%.(%u)", "%1"))
end

-- Whether a table of rows' third column (a value) is there: json.null, for Java's null, is no table.
local function given(x: any): any
	return if type(x) == "string" then x else nil
end

return {
	["the same puts save the same file"] = function()
		for i, case in vectors.saves do
			isolated(function()
				local s = new()
				s:setCompressed(case.compressed)
				s:load()
				for _, row in case.puts do
					if type(row[2]) ~= "table" or #row[2] == 0 then
						s:remove(row[1])
					elseif row[2][1] == "Integer" then
						s:putInt(row[1], row[2][2])
					else
						local value = decode(row[2])
						s:put(row[1], value)
					end
				end
				check(s, case.keys, `save {i}`)
				assert.equal(s:keySize(), #case.keys)
				s:forceSave()
				assert.equal(io.hex(s:getSettingsFile():readBytes()), case.data, `save {i}`)

				-- and read back and saved again, though the order can change with the table's size
				local t = new()
				t:setCompressed(case.compressed)
				if #case.keys > 0 then
					t:load()
					for _, row in case.keys do
						local _, expected = decode(row[2])
						local got = t:get(row[1])
						assert.equal(if type(got) == "buffer" then io.hex(got) else got, expected, `load {i}, {row[1]}`)
					end
					assert.equal(t:keySize(), #case.keys)
				end
			end)
		end
	end,

	["loading takes the file, or the newest backup that can be read"] = function()
		for i, case in vectors.loads do
			local now = 0
			isolated(function()
				local s = new()
				s:getDataDirectory():mkdirs()
				if given(case.older) then
					now = 1
					s:getBackupFolder():child("1.bin"):writeBytes(io.unhex(case.older))
				end
				if given(case.backup) then
					now = 2
					s:getBackupSettingsFile():writeBytes(io.unhex(case.backup))
				end
				now = 3
				if given(case.base) then
					s:getSettingsFile():writeBytes(io.unhex(case.base))
				end
				local errors = {}
				s:setErrorHandler(function(e)
					table.insert(errors, e:toString())
				end)
				s:load()
				check(s, case.values, `load {i}`)
				assert.equal(errors, case.errors, `load {i}`)
				local file = s:getSettingsFile()
				assert.equal(if file:exists() then io.hex(file:readBytes()) else nil, given(case.after), `load {i}`)
				assert.equal(s:getBackupSettingsFile():exists(), case.backed, `load {i}`)
			end, function()
				return now
			end)
		end
	end,

	["a damaged file's error, and what was read before it, are Java's"] = function()
		for i, row in vectors.bad do
			isolated(function()
				local file = Fi.new("/bad")
				file:writeBytes(io.unhex(row[1]))
				local s = Settings.new()
				local ok, e = pcall(s.loadValues, s, file)
				local want = given(row[2])
				if want ~= nil and string.find(want, "ZipException", 1, true) then
					-- the port's Zlib has its own words for a stream it can't read
					assert.truthy(not ok and string.find(tostring(e), "ZipException", 1, true), `bad {i}: {e}`)
				else
					assert.equal(if ok then nil else short(e), if want then short(want) else nil, `bad {i}`)
				end
				check(s, row[3], `bad {i}`)
			end)
		end
	end,

	["a number keeps the type its setting has"] = function()
		isolated(function()
			local function typeOf(s: any): number
				s.loaded = true
				s:forceSave()
				-- the count, the name "x" and then the type
				return buffer.readu8(s:getSettingsFile():readBytes(), 7)
			end
			local cases: { { any } } = {
				{ { 5 }, 1, 5 },
				{ { 2 ^ 31 }, 2, 2 ^ 31 },
				{ { -(2 ^ 31) }, 1, -(2 ^ 31) },
				{ { 0.1 }, 3, float(0x3dcccccd) },
				{ { 1e30 }, 3, float(0x7149f2ca) },
				{ { JavaNumber.float(5), 6 }, 3, 6 },
				{ { JavaNumber.float(5), 2 ^ 31 }, 3, 2 ^ 31 },
				{ { JavaNumber.long(0, 5), 6 }, 2, 6 },
				{ { JavaNumber.long(0, 5), 6.5 }, 3, 6.5 },
				{ { 5, 6.5 }, 3, 6.5 },
				{ { 5, 2 ^ 40 }, 2, 2 ^ 40 },
				{ { JavaNumber.float(5), "text", 6 }, 1, 6 },
				{ { JavaNumber.long(0x7fffffff, 0xffffffff), 7 }, 2, 7 },
			}
			for i, case in cases do
				local s = new()
				for _, value in case[1] do
					s:put("x", value)
				end
				assert.equal(typeOf(s), case[2], `case {i}`)
				assert.equal(s:getFloat("x"), case[3], `case {i}`)
			end
			local s = new()
			s:putFloat("x", 5)
			assert.equal(typeOf(s), 3)
			s:putInt("x", 5)
			assert.equal(typeOf(s), 1)
			s:putFloat("x", 5)
			s:remove("x")
			s:put("x", 5)
			assert.equal(typeOf(s), 1, "removed")
			s:putFloat("x", 5)
			s:clear()
			s:put("x", 5)
			assert.equal(typeOf(s), 1, "cleared")
			-- a long no number holds saves as it was, until it's put again
			s:put("x", JavaNumber.long(0x7fffffff, 0xfffffffe))
			assert.equal(typeOf(s), 2)
			assert.equal(string.sub(io.hex(s:getSettingsFile():readBytes()), 17), "7ffffffffffffffe")
			for _, bad in { {}, JavaNumber.double(0.1), function() end } :: { any } do
				assert.errors(function()
					s:put("x", bad)
				end, "IllegalArgumentException: Invalid object stored: ")
			end
			assert.errors(function()
				s:put("x", nil)
			end, "IllegalArgumentException: Invalid object stored: null.")
		end)
	end,

	["a getter gives the setting, the default it's given, or the one set before"] = function()
		local s = Settings.new()
		s:defaults({ "i", 3, "f", 0.5, "b", true, "s", "d", "y", buffer.fromstring("z") })
		assert.equal({ s:getInt("i"), s:getInt("i", 4), s:getInt("none"), s:getInt("none", 4) }, { 3, 4, 0, 4 })
		assert.equal({ s:getFloat("f"), s:getFloat("f", 0.25), s:getFloat("none") }, { 0.5, 0.25, 0 })
		assert.equal({ s:getBool("b"), s:getBool("b", false), s:getBool("none") }, { true, false, false })
		assert.equal(s:getString("s"), "d")
		assert.equal(s:getString("s", "e"), "e")
		assert.equal(s:getString("none"), nil)
		assert.equal(buffer.tostring(s:getBytes("y")), "z")
		assert.equal({ s:getLong("i"), s:getLong("i", 9) }, { 0, 9 }, "a long's has no defaults")
		assert.equal(s:getDefault("i"), 3)
		assert.equal(s:get("i", "def"), "def")
		assert.truthy(not s:has("i") and not s:isModified())
		s:put("b", false)
		s:put("i", 8)
		assert.equal(s:getBool("b"), false)
		assert.equal(s:getInt("i", 4), 8)
		assert.equal(s:getLong("i", 4), 8)
		assert.equal(s:getBool("i", true), true, "not a boolean")
		assert.truthy(s:has("i") and s:modified())
		s:toggle("b")
		assert.equal(s:getBool("b"), true)
		assert.errors(function()
			s:getInt("b")
		end, "ClassCastException")
		assert.errors(function()
			s:getString("i")
		end, "ClassCastException")
		local runs = 0
		for _ = 1, 2 do
			s:getBoolOnce("once", function()
				runs += 1
			end)
		end
		assert.equal(runs, 1)
		assert.equal({ s:getBoolOnce("again"), s:getBoolOnce("again") }, { true, false })
		s.modifiedField = false
		s:getBoolOnce("again")
		assert.truthy(s:modified(), "it's put again")
		local map = ObjectMap.new()
		map:put("p", 1)
		map:put("q", "two")
		s:putAll(map)
		assert.equal({ s:getInt("p"), s:getString("q") } :: { any }, { 1, "two" } :: { any })
	end,

	["nothing saves before a load, and autosave only after a change"] = function()
		isolated(function()
			local s = new()
			s:put("a", 1)
			s:forceSave()
			s:manualSave()
			assert.truthy(not s:getSettingsFile():exists() and s:modified())
			s:load()
			assert.truthy(s:has("a"), "no file to load")
			s:autosave()
			assert.truthy(s:getSettingsFile():exists() and not s:modified())
			s:getSettingsFile():delete()
			s:autosave()
			assert.truthy(not s:getSettingsFile():exists())
			s:setAutosave(false)
			s:remove("a")
			s:put("b", 1)
			s:autosave()
			assert.truthy(not s:getSettingsFile():exists() and s:modified())
			s:manualSave()
			assert.truthy(s:getSettingsFile():exists() and not s:modified())
		end)
	end,

	["an error goes to the handler, once, or on to the caller"] = function()
		isolated(function(lines)
			Fi.new("/data/settings.bin"):writeBytes(buffer.create(4))
			-- the bad file is no error: there's no backup, and it goes on with nothing loaded
			local s = new()
			s:load()
			assert.truthy(
				string.find(lines[1], "Failed to load base settings file, attempting to load backup.", 1, true)
			)
			assert.truthy(string.find(lines[1], "java.io.IOException: 0 values are not allowed.", 1, true), lines[1])
			-- a value that can't be written takes the file with it
			local long = new()
			long.loaded = true
			long:put("a", string.rep("x", 65536))
			assert.errors(function()
				long:forceSave()
			end, "UTFDataFormatException")
			assert.truthy(not Fi.new("/data/settings.bin"):exists())
			Fi.new("/data/settings.bin"):writeString("")
			-- a folder in the file's place can't be written
			Fi.new("/data/settings.bin"):delete()
			Fi.new("/data/settings.bin/x"):mkdirs()
			s:put("a", 1)
			assert.errors(function()
				s:forceSave()
			end, "RuntimeException: Error writing preferences: /data/settings.bin")
			assert.truthy(s:modified())
			local errors = {}
			s:setErrorHandler(function(e)
				table.insert(errors, e:getMessage())
			end)
			s:forceSave()
			s:forceSave()
			assert.equal(#errors, 1)
			assert.truthy(string.find(errors[1], "Error writing preferences: /data/settings.bin", 1, true))
			assert.truthy(not s:modified())
		end)
	end,

	["a backup every two minutes, ten at most"] = function()
		isolated(function()
			local s = new()
			s:load()
			local function save()
				s:put("n", s:getInt("n") + 1)
				s:forceSave()
			end
			local function minutes(count: number)
				for _ = 1, count * 60 * 60 do
					Time.updateGlobal()
				end
			end
			local folder = s:getBackupFolder()
			save()
			local first = folder:list()
			assert.equal(#first, 1, "the first save")
			assert.equal(first[1]:name(), `{Time.millis()}.bin`)
			minutes(2)
			save()
			assert.equal(#folder:list(), 1, "two minutes, not more")
			Time.updateGlobal()
			save()
			assert.equal(#folder:list(), 2)
			for _ = 1, 10 do
				minutes(3)
				save()
			end
			assert.equal(#folder:list(), 10)
			assert.truthy(not first[1]:exists(), "the oldest goes")
			local t = Settings.new()
			t:loadValues(folder:child(`{Time.millis()}.bin`))
			assert.equal(t:getInt("n"), 13)
		end, Time.millis)
	end,

	["JSON: what's put comes back, and a default without it or for one it can't read"] = function()
		isolated(function(lines)
			local s = Settings.new()
			local function none(): any
				return "none"
			end
			assert.equal(s:getJson("seq", "Seq", none), "none")
			s:putJson("seq", "int", Seq.with(1, 2, 3))
			assert.equal(s:getJson("seq", "Seq", "int", none):toString(), "[1, 2, 3]")
			s:putJson("text", "hello")
			assert.equal(s:getJson("text", "string", none), "hello")
			s:put("seq", buffer.fromstring("?"))
			assert.equal(#lines, 0)
			assert.equal(s:getJson("seq", "Seq", none), "none")
			assert.truthy(string.find(lines[1], "Error reading JSON with key 'seq'", 1, true))
		end)
	end,

	["the data folder is the app's, and MockSettings touches no file"] = function()
		isolated(function()
			local s = Settings.new()
			s:setAppName("name")
			assert.equal(s:getAppName(), "name")
			assert.equal(s:getDataDirectory():name(), "name")
			local mock = MockSettings.new()
			mock:setDataDirectory(Fi.new("/data"))
			mock:load()
			mock:put("a", 1)
			mock:forceSave()
			mock:manualSave()
			assert.equal(mock:getInt("a"), 1)
			assert.truthy(not Fi.new("/data"):exists())
		end)
	end,
}
