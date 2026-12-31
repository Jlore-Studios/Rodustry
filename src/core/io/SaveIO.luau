--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by a file or a stream are one function; exceptions are Throwables; capture is the port's own; what is still to fall is written as fallen (Teams.asFallen).

-- Reads and writes save files: the header, the version, and what that version does with the rest.
--
-- The translation:
-- - write(file or stream, options?), load(name, file or stream, context?), getMeta(file or stream) and isSaveValid(file
--   or stream) are Java's overloads, told apart as they run. load(stream, context) needs its context, as Java's does.
-- - A SaveException, and the RuntimeException Java wraps a failure in, is a Throwable with the failure as its cause.
-- - `versions` is keyed by the version's number.
local CounterInputStream = require("../arc/util/io/CounterInputStream")
local DataInputStream = require("../java/DataInputStream")
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")
local DataOutputStream = require("../java/DataOutputStream")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local FastDeflaterOutputStream = require("../arc/util/io/FastDeflaterOutputStream")
local Fi = require("../arc/files/Fi")
local InflaterInputStream = require("../java/InflaterInputStream")
local IntMap = require("../arc/struct/IntMap")
local Log = require("../arc/util/Log")
local SaveOptions = require("./SaveOptions")
local SaveReadState = require("./SaveReadState")
local Seq = require("../arc/struct/Seq")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")

local SaveIO = {}

-- Save format header: "MSAV".
SaveIO.header = table.freeze({ 77, 83, 65, 86 })
SaveIO.versions = IntMap.new()
SaveIO.versionArray = Seq.with(
	require("./versions/Save1").new(),
	require("./versions/Save2").new(),
	require("./versions/Save3").new(),
	require("./versions/Save4").new(),
	require("./versions/Save5").new(),
	require("./versions/Save6").new(),
	require("./versions/Save7").new(),
	require("./versions/Save8").new(),
	require("./versions/Save9").new(),
	require("./versions/Save10").new(),
	require("./versions/Save11").new(),
	require("./versions/Save12").new(),
	require("./versions/Save13").new()
)

for _, version in SaveIO.versionArray do
	SaveIO.versions:put(version.version, version)
end

local SAVE_EXCEPTION = "mindustry.io.SaveIO$SaveException"

-- new RuntimeException(cause), or a subclass of it.
local function wrapped(className: string, err: any): Throwable.Throwable
	local cause = Throwable.of(err)
	return Throwable.new(className, cause:toString(), cause)
end

local function runtimeException(err: any): Throwable.Throwable
	return wrapped("java.lang.RuntimeException", err)
end

local function ioException(message: string): never
	error(Throwable.new("java.io.IOException", message), 0)
end

function SaveIO.isSaveException(err: any): boolean
	return type(err) == "table" and err.className == SAVE_EXCEPTION
end

-- new SaveException(throwable)
function SaveIO.saveException(err: any): Throwable.Throwable
	return wrapped(SAVE_EXCEPTION, err)
end

-- Whether what was thrown is one of Java's IOExceptions.
function SaveIO.isIOException(err: any): boolean
	local name = Throwable.of(err).className
	return name == "java.util.zip.ZipException"
		or (string.sub(name, 1, 8) == "java.io." and name ~= "java.io.UncheckedIOException")
end

-- Java's try(resource) { body }: closes it whatever the body does. The body's error comes first.
local function try(resource: any, body: () -> ...any): ...any
	local results = table.pack(pcall(body))
	local closed, closeErr = pcall(resource.close, resource)
	if not results[1] then
		error(results[2], 0)
	elseif not closed then
		error(closeErr, 0)
	end
	return table.unpack(results, 2, results.n)
end

-- getSaveWriter(): the newest version. getSaveWriter(version): that one, or nil.
function SaveIO.getSaveWriter(version: number?): any?
	return if version == nil then SaveIO.versionArray:peek() else SaveIO.versions:get(version)
end

-- Has write() make the file anew, whose backup is the one before.
local function replace(file: Fi.Fi, write: () -> ())
	local exists = file:exists()
	if exists then
		file:moveTo(SaveIO.backupFileFor(file))
	end
	local ok, err = (pcall :: any)(write)
	if not ok then
		if exists then
			SaveIO.backupFileFor(file):moveTo(file)
		end
		error(runtimeException(err), 0)
	end
end

function SaveIO.save(file: Fi.Fi, options: SaveOptions.SaveOptions?)
	replace(file, function()
		SaveIO.write(file, options)
	end)
end

-- Not upstream's: save() in two halves. capture() is what the world is now, as write() has it before it is deflated, which takes longer than all
-- else together. saveBytes() is for that, once it is deflated.
local capturedSize, ROOM = 32, 65536
function SaveIO.capture(options: SaveOptions.SaveOptions?): buffer
	-- as long as the last, or its buffer would be made anew and copied as it grows
	local bytes = ByteArrayOutputStream.new(capturedSize)
	-- A processor's program is deflated on the way, which rests where a host may go on with the game: what comes after it would be of another tick.
	Threads.restingBy(nil, function()
		SaveIO.write(bytes, options)
	end)
	capturedSize = bytes:size() + ROOM
	return bytes:toByteArray()
end

function SaveIO.saveBytes(file: Fi.Fi, deflated: buffer)
	replace(file, function()
		file:writeBytes(deflated, false)
	end)
end

function SaveIO.getStream(file: Fi.Fi): any
	return DataInputStream.new(InflaterInputStream.new(file:read(Vars.bufferSize)))
end

function SaveIO.getBackupStream(file: Fi.Fi): any
	return SaveIO.getStream(SaveIO.backupFileFor(file))
end

local function isSaveFileValid(file: Fi.Fi): boolean
	return (
		pcall(function()
			local stream = SaveIO.getStream(file)
			try(stream, function()
				SaveIO.getMeta(stream)
			end)
		end)
	)
end

-- A file is valid if it or its backup is.
function SaveIO.isSaveValid(from: any): boolean
	if Fi.instanceOf(from) then
		return isSaveFileValid(from) or isSaveFileValid(SaveIO.backupFileFor(from))
	end
	return (pcall(SaveIO.getMeta, from))
end

local function getVersionOf(stream: any): any
	local version = stream:readInt()
	local ver = SaveIO.versions:get(version)

	if ver == nil then
		ioException(`Unknown save version: {version}. Are you trying to load a save from a newer version?`)
	end
	return ver
end

-- The header, then the version it names. MapIO reads a map's start with it too.
function SaveIO.readVersion(stream: any): any
	SaveIO.readHeader(stream)
	return getVersionOf(stream)
end

-- later: for a stream, whether its rules are read once somebody asks for them (SaveMeta).
function SaveIO.getMeta(from: any, later: boolean?): any
	if Fi.instanceOf(from) then
		local ok, meta = pcall(function(): any
			return SaveIO.getMeta(SaveIO.getStream(from))
		end)
		if ok then
			return meta
		end
		Log.errThrowable(Throwable.of(meta))
		return SaveIO.getMeta(SaveIO.getBackupStream(from))
	end

	local ok, result = pcall(function(): any
		local meta = SaveIO.readVersion(from):getMeta(from, later)
		from:close()
		return meta
	end)
	if not ok then
		error(if SaveIO.isIOException(result) then runtimeException(result) else result, 0)
	end
	return result
end

function SaveIO.fileFor(slot: number): Fi.Fi
	return Vars.saveDirectory:child(`{slot}.{Vars.saveExtension}`)
end

function SaveIO.backupFileFor(file: Fi.Fi): Fi.Fi
	return file:sibling(`{file:name()}-backup.{file:extension()}`)
end

function SaveIO.write(to: any, options: SaveOptions.SaveOptions?)
	if Fi.instanceOf(to) then
		to = FastDeflaterOutputStream.new(to:write(false, Vars.bufferSize))
	end
	local with = if options == nil then SaveOptions.new() else options

	local ok, err = pcall(function()
		local stream = DataOutputStream.new(to)
		try(stream, function()
			Events.fire(EventType.SaveWriteEvent.new())
			local ver = SaveIO.getVersion()

			for _, byte in SaveIO.header do
				stream:write(byte)
			end
			stream:writeInt(ver.version)
			Vars.state.teams:asFallen(function()
				ver:write(stream, with)
			end)
		end)
	end)
	if not ok then
		error(runtimeException(err), 0)
	end
end

-- Loads from a deflated (!) input stream.
local function loadStream(is: any, context: any)
	local ok, err = pcall(function()
		local counter = CounterInputStream.new(is)
		local stream = DataInputStream.new(counter)
		try(stream, function()
			Vars.logic:reset()
			local ver = SaveIO.readVersion(stream)

			ver:read(stream, counter, SaveReadState.new(context))
			Events.fire(EventType.SaveLoadEvent.new(context.isMap()))

			-- this gets handled elsewhere when starting a new game or loading a sector
			if not context.isMap() and not Vars.state:isCampaign() then
				Events.fire(EventType.RulesLoadEvent.new(Vars.state.rules, true))
			end
		end)
	end)
	Vars.world:setGenerating(false)
	Vars.content:setTemporaryMapper(nil)
	if not ok then
		error(SaveIO.saveException(err), 0)
	end
end

-- Loads a save by its name, its file or a deflated stream of it, into the world unless another context is given.
function SaveIO.load(from: any, context: any?)
	local file = if type(from) == "string" then Vars.saveDirectory:child(from .. ".msav") else from
	if not Fi.instanceOf(file) then
		return loadStream(file, context)
	end
	local into = if context == nil then Vars.world.context else context

	-- try and load; if any exception at all occurs
	local input = InflaterInputStream.new(file:read(Vars.bufferSize))
	local ok, err = pcall(loadStream :: any, input, into)
	if ok then
		return
	elseif not SaveIO.isSaveException(err) then
		error(err, 0)
	end
	Log.errThrowable(err)
	local backup = SaveIO.backupFileFor(file)
	if backup:exists() then
		loadStream(InflaterInputStream.new(backup:read(Vars.bufferSize)), into)
	else
		error(SaveIO.saveException(err.cause), 0)
	end
end

function SaveIO.getVersion(): any
	return SaveIO.versionArray:peek()
end

local function bytesToString(bytes: { number }): string
	return `[{table.concat(bytes, ", ")}]`
end

function SaveIO.readHeader(input: any)
	local bytes = buffer.create(#SaveIO.header)
	input:readFully(bytes)
	local read = {}
	for i = 1, #SaveIO.header do
		read[i] = buffer.readi8(bytes, i - 1)
	end
	local expected, actual = bytesToString(SaveIO.header), bytesToString(read)
	if actual ~= expected then
		ioException(`Incorrect header! Expecting: {expected}; Actual: {actual}`)
	end
end

return SaveIO
