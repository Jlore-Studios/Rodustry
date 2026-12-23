--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Settings.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a number's Java type is kept beside it; one thread.

-- Named values that last between sessions: booleans, numbers, strings and bytes, and any object as JSON. They're kept in
-- settings.bin in the data directory, in upstream's own format, so the two can read each other's.
--
-- The translation:
-- - Java's fields defaults and modified are defaultsField and modifiedField, beside the methods. A varargs of pairs is an
--   array: defaults({ "name1", default1, "name2", default2 }). A byte[] is a buffer.
-- - Java saves a value as its class, and a Luau number doesn't say which of an Integer, a Long and a Float it is. So:
--   putInt and putFloat say, and putLong, which upstream hasn't, for its put(name, long). put(name, number) keeps the
--   type the setting already has (as loaded, or put) if the number fits it. A new one is an Integer if it's whole and
--   fits one, a Long if it's whole and doesn't, and a Float otherwise. What reads a number back gets the same one
--   whatever its type; Java's would fail on the wrong one.
-- - A Long is a number. One past 2^53 that was loaded reads as the nearest number, and saves as it was.
-- - The overloads by arity are one method each: loadValues(file?), getX(name, def?), getBoolOnce(name, run?),
--   putJson(name, value) and putJson(name, elementType, value), getJson(name, type, def) and getJson(name, type,
--   elementType, def). Without a def, a value that has no default is Java's 0, false or null.
-- - The backups run as they're submitted (Threads), and Java's System.currentTimeMillis() is Time.millis().
-- - An error handler is given a Throwable. Java's synchronized has nothing to do in one thread.
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")
local Core: any -- it requires what this module's users do, so on first use
local DataInputStream = require("../java/DataInputStream")
local DataOutputStream = require("../java/DataOutputStream")
local FastDeflaterOutputStream = require("./util/io/FastDeflaterOutputStream")
local HashMap = require("../java/HashMap")
local InflaterInputStream = require("../java/InflaterInputStream")
local Json = require("./util/serialization/Json")
local Log = require("./util/Log")
local Long = require("../java/Long")
local Num = require("../java/Num")
local ObjectMap = require("./struct/ObjectMap")
local OS = require("./util/OS")
local ReusableByteInStream = require("./util/io/ReusableByteInStream")
local Streams = require("./util/io/Streams")
local Structs = require("./util/Structs")
local Threads = require("./util/Threads")
local Throwable = require("../java/Throwable")
local Time = require("./util/Time")
local UBJsonReader = require("./util/serialization/UBJsonReader")
local UBJsonWriter = require("./util/serialization/UBJsonWriter")

local Settings = {}
Settings.__index = Settings

export type Settings = any

local typeBool, typeInt, typeLong, typeFloat, typeString, typeBinary = 0, 1, 2, 3, 4, 5
local maxBackups, minBackupIntervalMs = 10, 1000 * 60 * 2

-- A number is exact as a Long up to here.
local MAX_EXACT = 2 ^ 53

function Settings.new(): Settings
	return setmetatable({
		-- general state data
		dataDirectory = nil,
		appName = "app",
		defaultsField = ObjectMap.new(),
		values = HashMap.new(),
		-- each number's type, and the longs no number holds, as { hi, lo }
		numberTypes = {},
		longs = {},
		modifiedField = false,
		errorHandler = nil,
		hasErrored = false,
		shouldAutosave = true,
		loaded = false,
		writeCompressed = false,
		lastBackupTime = 0,
		executor = Threads.executor("Settings Backup", 1),

		-- IO utility objects
		byteStream = ByteArrayOutputStream.new(32),
		byteInputStream = ReusableByteInStream.new(),
		ureader = UBJsonReader.new(),
		json = Json.new(),
	}, Settings) :: any
end

-- What a pcall caught, as Java's catch(Throwable) would have it.
local function caught(e: any): Throwable.Throwable
	if type(e) == "table" and e.printStackTrace ~= nil then
		return e
	end
	local text = tostring(e)
	local class, message = string.match(text, "^([%a_][%w_.]*Exception): (.*)$")
	if class == nil then
		return Throwable.new("java.lang.RuntimeException", text)
	end
	return Throwable.new(class, message)
end

function Settings.setJson(self: Settings, json: Json.Json)
	self.json = json
end

function Settings.setCompressed(self: Settings, compressed: boolean)
	self.writeCompressed = compressed
end

function Settings.getAppName(self: Settings): string
	return self.appName
end

function Settings.setAppName(self: Settings, name: string)
	self.appName = name
end

-- Sets the error handler function. This function gets called when forceSave or load fails. This can occur most often on
-- browsers, where extensions can block writing to local storage.
function Settings.setErrorHandler(self: Settings, handler: ((Throwable.Throwable) -> ())?)
	self.errorHandler = handler
end

-- Set whether the data should autosave immediately upon changing a value. Default value: true.
function Settings.setAutosave(self: Settings, autosave: boolean)
	self.shouldAutosave = autosave
end

function Settings.modified(self: Settings): boolean
	return self.modifiedField
end

-- Runs what loads or saves, and gives an error it raises to the handler, once.
local function guarded(self: Settings, message: string, run: () -> ())
	local ok, e = pcall(run :: () -> any)
	if ok then
		return
	end
	local err = caught(e)
	Log.errThrowable(message, err)
	if self.errorHandler ~= nil then
		if not self.hasErrored then
			self.errorHandler(err)
		end
	else
		error(e, 0)
	end
	self.hasErrored = true
end

-- Loads all values and keybinds.
function Settings.load(self: Settings)
	guarded(self, "Error loading settings", function()
		self:loadValues()
	end)
	-- if loading failed, it still counts
	self.loaded = true
end

-- Saves all values and keybinds.
function Settings.forceSave(self: Settings)
	-- never loaded, nothing to save
	if not self.loaded then
		return
	end
	guarded(self, "Error writing settings", function()
		self:saveValues()
	end)
	self.modifiedField = false
end

-- Manually save, if the settings have been loaded at some point.
function Settings.manualSave(self: Settings)
	if self.loaded then
		self:forceSave()
	end
end

-- Saves if any modifications were done.
function Settings.autosave(self: Settings)
	if self.modifiedField and self.shouldAutosave then
		self:forceSave()
		self.modifiedField = false
	end
end

local function byLatest(): (any, any) -> number
	return Structs.comparingLong(function(f)
		return -f:lastModified()
	end)
end

local function putNumber(self: Settings, name: string, value: number, type_: number)
	self.values:put(name, value)
	self.numberTypes[name] = type_
	self.longs[name] = nil
end

local function putOther(self: Settings, name: string, value: any)
	self.values:put(name, value)
	self.numberTypes[name] = nil
	self.longs[name] = nil
end

local function readValues(self: Settings, stream: DataInputStream.DataInputStream)
	local amount = stream:readInt()
	-- current theory: when corruptions happen, the only things written to the stream are a bunch of zeroes
	-- try to anticipate this case and throw an exception when 0 values are written
	if amount <= 0 then
		error("IOException: 0 values are not allowed.", 0)
	end
	for _ = 1, amount do
		local key = stream:readUTF()

		local type_ = stream:readByte()

		if type_ == typeBool then
			putOther(self, key, stream:readBoolean())
		elseif type_ == typeInt then
			putNumber(self, key, stream:readInt(), typeInt)
		elseif type_ == typeLong then
			local hi, lo = stream:readLong()
			local value = Long.toNumber(hi, lo)
			putNumber(self, key, value, typeLong)
			if math.abs(value) > MAX_EXACT then
				self.longs[key] = { hi, lo }
			end
		elseif type_ == typeFloat then
			putNumber(self, key, stream:readFloat(), typeFloat)
		elseif type_ == typeString then
			putOther(self, key, stream:readUTF())
		elseif type_ == typeBinary then
			local length = stream:readInt()
			if length < 0 then
				error(`NegativeArraySizeException: {length}`, 0)
			end
			local bytes = buffer.create(length)
			stream:readFully(bytes)
			putOther(self, key, bytes)
		else
			error(`IOException: Unknown key type: {type_}`, 0)
		end
	end
	-- make sure all data was read - this helps with potential corruption
	local end_ = stream:read()
	if end_ ~= -1 then
		error(`IOException: Trailing settings data; expected EOF, but got: {end_}`, 0)
	end
end

local function loadFile(self: Settings, file: any)
	-- read the first few bytes to check if it is compressed.
	local header = buffer.create(2)
	file:readBytes(header, 0, 2)
	local second = buffer.readu8(header, 1)
	local compressed = buffer.readu8(header, 0) == 0x78
		and (second == 0x01 or second == 0x5e or second == 0x9c or second == 0xda)

	local input = file:read(8192)
	local stream = DataInputStream.new(if compressed then InflaterInputStream.new(input) else input)
	local ok, e = pcall(readValues :: (...any) -> any, self, stream)
	Streams.close(stream)
	if not ok then
		error(e, 0)
	end
end

-- Loads a settings file into values: the one given, or the one the specified appName has, and failing that a backup.
function Settings.loadValues(self: Settings, file: any?)
	if file ~= nil then
		loadFile(self, file)
		return
	end

	-- don't load settings files if neither of them exist
	if not self:getSettingsFile():exists() and not self:getBackupSettingsFile():exists() then
		return
	end

	local ok, e = pcall(function()
		self:loadValues(self:getSettingsFile())

		-- back up the save file, as the values have now been loaded successfully
		self:getSettingsFile():copyTo(self:getBackupSettingsFile())
	end)
	if ok then
		return
	end
	Log.errThrowable("Failed to load base settings file, attempting to load backup.", caught(e))

	local attempts = self:getBackupFolder():seq():add(self:getBackupSettingsFile())
	-- sort with latest modified file first
	attempts:sort(byLatest())

	for _, attempt in attempts do
		local loaded, e3 = pcall(function()
			self:loadValues(attempt)
			attempt:copyTo(self:getSettingsFile())

			Log.info("Loaded backup settings file successfully!")
		end)
		if loaded then
			-- break out of loop, we're done here
			return
		end
		Log.errThrowable("Failed to load backup settings file.", caught(e3))
	end
end

-- Saves all entries from values into the correct location.
function Settings.saveValues(self: Settings)
	local file = self:getSettingsFile()

	local stream: any = nil
	local ok, e = pcall(function()
		local output = file:write(false, 8192)
		stream = DataOutputStream.new(if self.writeCompressed then FastDeflaterOutputStream.new(output) else output)
		stream:writeInt(self.values:size())

		for _, key, value in self.values do
			stream:writeUTF(key)

			if type(value) == "boolean" then
				stream:writeByte(typeBool)
				stream:writeBoolean(value)
			elseif type(value) == "number" then
				local type_ = self.numberTypes[key]
				stream:writeByte(type_)
				if type_ == typeInt then
					stream:writeInt(value)
				elseif type_ == typeLong then
					local bits = self.longs[key]
					if bits ~= nil then
						stream:writeLong(bits[1], bits[2])
					else
						stream:writeLong(Long.fromNumber(value))
					end
				else
					stream:writeFloat(value)
				end
			elseif type(value) == "string" then
				stream:writeByte(typeString)
				stream:writeUTF(value)
			else
				stream:writeByte(typeBinary)
				stream:writeInt(buffer.len(value))
				stream:write(value)
			end
		end
		stream:close()
	end)
	if not ok then
		Streams.close(stream)
		-- file is now corrupt, delete it
		file:delete()
		error(`RuntimeException: Error writing preferences: {file:toString()}: {e}`, 0)
	end

	if Time.timeSinceMillis(self.lastBackupTime) > minBackupIntervalMs then
		self.lastBackupTime = Time.millis()

		self.executor:submit(function()
			local backupFolder = self:getBackupFolder()

			local previous = backupFolder:seq()
			-- make sure first file is most recent, last is oldest
			previous:sort(byLatest())

			-- create new entry in the backup folder
			file:copyTo(backupFolder:child(`{Time.millis()}.bin`))

			-- delete older backups if they exceed the max backup count
			while previous.size >= maxBackups do
				previous:pop():delete()
			end
		end :: any)
	end
end

-- Returns the file used for writing settings to. Not available on all platforms!
function Settings.getSettingsFile(self: Settings): any
	return self:getDataDirectory():child("settings.bin")
end

function Settings.getBackupFolder(self: Settings): any
	return self:getDataDirectory():child("settings_backups")
end

function Settings.getBackupSettingsFile(self: Settings): any
	return self:getDataDirectory():child("settings_backup.bin")
end

-- Returns the directory where all settings and data is placed.
function Settings.getDataDirectory(self: Settings): any
	if self.dataDirectory ~= nil then
		return self.dataDirectory
	end
	Core = Core or (require :: any)("./Core")
	return Core.files:absolute(OS.getAppDataDirectoryString(self.appName))
end

-- Sets the settings file where everything is written to.
function Settings.setDataDirectory(self: Settings, file: any)
	self.dataDirectory = file
end

-- Set up a list of defaults values. Format: name1, default1, name2, default2, etc
function Settings.defaults(self: Settings, objects: { any })
	for i = 1, #objects, 2 do
		self.defaultsField:put(objects[i], objects[i + 1])
	end
end

-- Clears all preference values.
function Settings.clear(self: Settings)
	self.values:clear()
	self.numberTypes = {}
	self.longs = {}
end

function Settings.getDefault(self: Settings, name: string): any
	return self.defaultsField:get(name)
end

function Settings.has(self: Settings, name: string): boolean
	return self.values:containsKey(name)
end

function Settings.get(self: Settings, name: string, def: any): any
	if self.values:containsKey(name) then
		return self.values:get(name)
	end
	return def
end

function Settings.isModified(self: Settings): boolean
	return self.modifiedField
end

function Settings.putJson(self: Settings, name: string, ...: any)
	local elementType: any, value: any = nil, (...)
	if select("#", ...) > 1 then
		elementType, value = ...
	end
	self.byteStream:reset()

	self.json:setWriter(UBJsonWriter.new(self.byteStream))
	if elementType == nil then
		self.json:writeValue(value)
	else
		self.json:writeValue(value, Json.classOf(value), elementType)
	end

	self:put(name, self.byteStream:toByteArray())

	self.modifiedField = true
end

function Settings.getJson(self: Settings, name: string, type_: any, elementType: any, def: (() -> any)?): any
	if def == nil then
		def = elementType
		elementType = nil
	end
	local ok, result = pcall(function(): any
		if not self:has(name) then
			return (def :: () -> any)()
		end
		self.byteInputStream:setBytes(self:getBytes(name))
		return self.json:readValueElement(
			type_,
			elementType,
			self.ureader:parse(DataInputStream.new(self.byteInputStream))
		)
	end)
	if ok then
		return result
	end
	Log.errThrowable(`Error reading JSON with key '{name}'`, caught(result))
	return (def :: () -> any)()
end

-- Java's cast of a value to the class a getter returns.
local function cast(value: any, luaType: string): any
	if value ~= nil and type(value) ~= luaType then
		error(`ClassCastException: a setting is a {type(value)}, not a {luaType}`, 0)
	end
	return value
end

-- A getter's value: the setting, or def, or without one the setting's default, or zero.
local function value(self: Settings, name: string, def: any, luaType: string, zero: any): any
	if def == nil then
		def = cast(self.defaultsField:get(name, zero), luaType)
	end
	return cast(self:get(name, def), luaType)
end

function Settings.getFloat(self: Settings, name: string, def: number?): number
	return Num.f32(value(self, name, def, "number", 0))
end

-- A long's default is 0, whatever defaults says, as upstream's.
function Settings.getLong(self: Settings, name: string, def: number?): number
	return cast(self:get(name, def or 0), "number")
end

function Settings.getInt(self: Settings, name: string, def: number?): number
	return value(self, name, def, "number", 0)
end

function Settings.getBool(self: Settings, name: string, def: boolean?): boolean
	if def == nil then
		def = cast(self.defaultsField:get(name, false), "boolean")
	end
	local val = self:get(name, def)
	return if type(val) == "boolean" then val else def :: boolean
end

function Settings.getBytes(self: Settings, name: string, def: buffer?): buffer
	return value(self, name, def, "buffer", nil)
end

function Settings.getString(self: Settings, name: string, def: string?): string
	return value(self, name, def, "string", nil)
end

-- getBoolOnce(name, run): runs the specified code once, and never again. getBoolOnce(name): returns true once, and never
-- again.
function Settings.getBoolOnce(self: Settings, name: string, run: (() -> ())?): boolean
	local val = self:getBool(name, false)
	if run ~= nil and not val then
		run()
	end
	if run == nil or not val then
		self:put(name, true)
	end
	return not val
end

function Settings.putAll(self: Settings, map: ObjectMap.ObjectMap)
	for _, entry in map:entries() do
		self:put(entry.key, entry.value)
	end
end

-- Toggles a boolean value.
function Settings.toggle(self: Settings, name: string)
	self:put(name, not self:getBool(name))
end

function Settings.putInt(self: Settings, name: string, x: number)
	putNumber(self, name, Num.int32(x), typeInt)
	self.modifiedField = true
end

function Settings.putFloat(self: Settings, name: string, x: number)
	putNumber(self, name, Num.f32(x), typeFloat)
	self.modifiedField = true
end

-- put(name, long), which Luau can't tell from an int's. x is a whole number.
function Settings.putLong(self: Settings, name: string, x: number)
	putNumber(self, name, x, typeLong)
	self.modifiedField = true
end

-- Whether a number is one an Integer, or a Long, can be.
local function fits(x: number, type_: number): boolean
	if type_ == typeFloat then
		return true
	end
	local limit = if type_ == typeInt then 2 ^ 31 else 2 ^ 63
	return x == math.floor(x) and x >= -limit and x < limit
end

-- Stores an object in the preference map.
function Settings.put(self: Settings, name: string, object: any)
	local luaType = type(object)
	if luaType == "number" then
		local type_ = self.numberTypes[name]
		if type_ == nil or not fits(object, type_) then
			type_ = if fits(object, typeInt) then typeInt elseif fits(object, typeLong) then typeLong else typeFloat
		end
		putNumber(self, name, if type_ == typeFloat then Num.f32(object) else object, type_)
	elseif luaType == "boolean" or luaType == "string" or luaType == "buffer" then
		putOther(self, name, object)
	else
		error(`IllegalArgumentException: Invalid object stored: {if object == nil then "null" else luaType}.`, 0)
	end
	self.modifiedField = true
end

function Settings.remove(self: Settings, name: string)
	self.values:remove(name)
	self.numberTypes[name] = nil
	self.longs[name] = nil
	self.modifiedField = true
end

-- The names, an array in the order they're saved in.
function Settings.keys(self: Settings): { string }
	return self.values:keySet()
end

function Settings.keySize(self: Settings): number
	return self.values:size()
end

return Settings
