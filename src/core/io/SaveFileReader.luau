--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveFileReader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the read forms of CustomChunk are one; errors are Throwables.

-- The base of every save version's reader and writer: the regions and chunks a save is made of, and the renamed content.
--
-- The translation:
-- - An IORunner is a function of the stream, an IORunnerLength one of the stream and the chunk's length. Where Java
--   passes a method reference (this::readMap), pass a function that calls the method.
-- - The IOException Java wraps around a region's error is a Throwable with that error as its cause
--   (src/core/java/Throwable.luau's `of` reads one that is a string). Java wraps whatever is thrown, and so does this.
-- - As in Java, the chunk buffers are shared by every reader, and a chunk can hold a chunk but not one that holds
--   another: the third level would write into the second's buffer, over it.
-- - read and write are abstract: SaveVersion and its subclasses define them.
-- - A CustomChunk is a table with write(stream) and read(stream, length), and may define shouldWrite() and writeNet();
--   customChunk(chunk) fills in Java's defaults for what it doesn't.
local DataOutputStream = require("../java/DataOutputStream")
local ObjectMap = require("../arc/struct/ObjectMap")
local Reads = require("../arc/util/io/Reads")
local ReusableByteOutStream = require("../arc/util/io/ReusableByteOutStream")
local StringMap = require("../arc/struct/StringMap")
local Throwable = require("../java/Throwable")
local Writes = require("../arc/util/io/Writes")

local SaveFileReader = {}
SaveFileReader.__index = SaveFileReader

export type SaveFileReader = any

-- What a save holds besides the game's own regions (SaveVersion.addCustomChunk).
export type CustomChunk = {
	write: (self: any, stream: any) -> (),
	read: (self: any, stream: any, length: number) -> (),
	shouldWrite: (self: any) -> boolean,
	writeNet: (self: any) -> boolean,
}

-- The current names of renamed content, by their old names, for saves that hold the old ones.
SaveFileReader.fallback = ObjectMap.of(
	"dart-mech-pad",
	"legacy-mech-pad",
	"dart-ship-pad",
	"legacy-mech-pad",
	"javelin-ship-pad",
	"legacy-mech-pad",
	"trident-ship-pad",
	"legacy-mech-pad",
	"glaive-ship-pad",
	"legacy-mech-pad",
	"alpha-mech-pad",
	"legacy-mech-pad",
	"tau-mech-pad",
	"legacy-mech-pad",
	"omega-mech-pad",
	"legacy-mech-pad",
	"delta-mech-pad",
	"legacy-mech-pad",

	"draug-factory",
	"legacy-unit-factory",
	"spirit-factory",
	"legacy-unit-factory",
	"phantom-factory",
	"legacy-unit-factory",
	"wraith-factory",
	"legacy-unit-factory",
	"ghoul-factory",
	"legacy-unit-factory-air",
	"revenant-factory",
	"legacy-unit-factory-air",
	"dagger-factory",
	"legacy-unit-factory",
	"crawler-factory",
	"legacy-unit-factory",
	"titan-factory",
	"legacy-unit-factory-ground",
	"fortress-factory",
	"legacy-unit-factory-ground",

	"mass-conveyor",
	"payload-conveyor",
	"vestige",
	"scepter",
	"turbine-generator",
	"steam-generator",

	"rocks",
	"stone-wall",
	"sporerocks",
	"spore-wall",
	"icerocks",
	"ice-wall",
	"dunerocks",
	"dune-wall",
	"sandrocks",
	"sand-wall",
	"shalerocks",
	"shale-wall",
	"snowrocks",
	"snow-wall",
	"saltrocks",
	"salt-wall",
	"dirtwall",
	"dirt-wall",

	"ignarock",
	"basalt",
	"holostone",
	"dacite",
	"holostone-wall",
	"dacite-wall",
	"rock",
	"boulder",
	"snowrock",
	"snow-boulder",
	"cliffs",
	"stone-wall",
	"craters",
	"crater-stone",
	"deepwater",
	"deep-water",
	"water",
	"shallow-water",
	"sand",
	"sand-floor",
	"slag",
	"molten-slag",

	"cryofluidmixer",
	"cryofluid-mixer",
	"block-forge",
	"constructor",
	"block-unloader",
	"payload-unloader",
	"block-loader",
	"payload-loader",
	"thermal-pump",
	"impulse-pump",
	"alloy-smelter",
	"surge-smelter",
	"steam-vent",
	"rhyolite-vent",
	"fabricator",
	"tank-fabricator",
	"basic-reconstructor",
	"refabricator"
)

-- The current names of renamed blocks, by their old names, for mods that refer to the old ones.
SaveFileReader.modContentNameMap =
	ObjectMap.of("craters", "crater-stone", "deepwater", "deep-water", "water", "shallow-water", "slag", "molten-slag")

function SaveFileReader.mapFallback(name: string): string
	return SaveFileReader.fallback:get(name, name)
end

local byteOutput, byteOutput2 = ReusableByteOutStream.new(), ReusableByteOutStream.new()
local dataBytes, dataBytes2 = DataOutputStream.new(byteOutput), DataOutputStream.new(byteOutput2)
local writes1, writes2 = Writes.new(dataBytes), Writes.new(dataBytes2)
local chunkReads = Reads.new(nil)
local chunkNested = false

local function ioException(message: string, cause: any?): never
	error(Throwable.new("java.io.IOException", message, if cause == nil then nil else Throwable.of(cause)), 0)
end

-- Reads a region: a chunk that must be as long as it says, by what `counter` counted.
function SaveFileReader.readRegion(
	self: SaveFileReader,
	name: string,
	stream: any,
	counter: any,
	cons: (stream: any) -> ()
)
	counter:resetCount()
	local ok, length = pcall(self.readChunk, self, stream, function(chunkStream: any, _len: number)
		cons(chunkStream)
	end)
	if not ok then
		ioException(`Error reading region "{name}".`, length)
	end

	if length ~= counter.count - 4 then
		ioException(
			`Error reading region "{name}": read length mismatch. Expected: {length}; Actual: {counter.count - 4}`
		)
	end
end

function SaveFileReader.writeRegion(self: SaveFileReader, name: string, stream: any, cons: (stream: any) -> ())
	local ok, err = pcall(self.writeChunk, self, stream, function(writes: any)
		cons(writes.output)
	end)
	if not ok then
		ioException(`Error writing region "{name}".`, err)
	end
end

local function writeInto(dout: any, writes: any, runner: (writes: any) -> (), output: any)
	-- Reset output position.
	dout:reset()
	-- Write the needed info.
	runner(writes)

	-- Write the length of the stream contents as an int, then write the contents.
	local length = dout:size()
	output:writeInt(length)
	output:write(dout:getBytes(), 0, length)
end

-- Write a chunk of input to the stream. An integer of some length is written first, followed by the data.
function SaveFileReader.writeChunk(_self: SaveFileReader, output: any, runner: (writes: any) -> ())
	local wasNested = chunkNested

	chunkNested = true

	-- Regions can be nested once, so use a different output if it's already nested.
	local dout = if wasNested then byteOutput2 else byteOutput

	local ok, err = pcall(writeInto :: any, dout, if wasNested then writes2 else writes1, runner, output)
	chunkNested = wasNested
	if not ok then
		error(err, 0)
	end
end

-- Reads a chunk of some length. Use the runner for reading to catch more descriptive errors.
function SaveFileReader.readChunk(
	_self: SaveFileReader,
	input: any,
	runner: (stream: any, length: number) -> ()
): number
	local length = input:readInt()
	runner(input, length)
	return length
end

-- Reads a chunk of some length. Use the runner for reading to catch more descriptive errors.
function SaveFileReader.readChunkReads(
	self: SaveFileReader,
	input: any,
	runner: (reads: any, length: number) -> ()
): number
	return self:readChunk(input, function(in_: any, length: number)
		chunkReads.input = in_
		runner(chunkReads, length)
	end)
end

local function skipped(input: any, length: number)
	local count = input:skipBytes(length)
	if length ~= count then
		ioException(`Could not skip bytes. Expected length: {length}; Actual length: {count}`)
	end
end

-- Skip a chunk completely, discarding the bytes.
function SaveFileReader.skipChunk(self: SaveFileReader, input: any)
	skipped(input, self:readChunk(input, function() end))
end

-- Reads a legacy chunk where the length is only 2 bytes.
function SaveFileReader.readLegacyShortChunk(
	_self: SaveFileReader,
	input: any,
	runner: (reads: any, length: number) -> ()
): number
	local length = input:readUnsignedShort()
	chunkReads.input = input
	runner(chunkReads, length)
	return length
end

-- Skip a legacy chunk completely, discarding the bytes.
function SaveFileReader.skipLegacyShortChunk(self: SaveFileReader, input: any)
	skipped(input, self:readLegacyShortChunk(input, function() end))
end

function SaveFileReader.writeStringMap(_self: SaveFileReader, stream: any, map: any)
	stream:writeShort(map.size)
	for _, entry in map:entries() do
		stream:writeUTF(entry.key)
		stream:writeUTF(entry.value)
	end
end

function SaveFileReader.readStringMap(_self: SaveFileReader, stream: any): any
	local map = StringMap.new()
	local size = stream:readShort()
	for _ = 1, size do
		local key = stream:readUTF()
		map:put(key, stream:readUTF())
	end
	return map
end

function SaveFileReader.read(_self: SaveFileReader, _stream: any, _counter: any, _state: any)
	error("AbstractMethodError: SaveFileReader.read", 2)
end

function SaveFileReader.write(_self: SaveFileReader, _stream: any, _options: any)
	error("AbstractMethodError: SaveFileReader.write", 2)
end

-- Fills in CustomChunk's default methods where the chunk doesn't define them, and returns it.
function SaveFileReader.customChunk(chunk: any): CustomChunk
	-- Whether this chunk is enabled at all.
	if chunk.shouldWrite == nil then
		chunk.shouldWrite = function(_self: any): boolean
			return true
		end
	end
	-- Whether this chunk should be written to connecting clients (default true).
	if chunk.writeNet == nil then
		chunk.writeNet = function(_self: any): boolean
			return true
		end
	end
	return chunk
end

return SaveFileReader
