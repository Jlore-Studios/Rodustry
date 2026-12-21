--!strict
-- Rodustry: original file (GPL-3.0).
-- DirectionalItemBuffer (src/core/world/DirectionalItemBuffer.luau) against DirectionalItemBuffer.java,
-- from data/upstream/vectors/buffers.json (tools/extract/Vectors.java): BufferItem's and
-- BufferItemLegacy's packings over the item and float edges (the sign-extended time shift included),
-- their decoding through poll and through a legacy read tied back to the current packing, and a script
-- over all four directions (accepts past full, an index into the fifth slot, polls, removes, the write
-- bytes, reads into other capacities with no index clamp, and legacy bytes read both ways), each step's
-- indexes and all four backing arrays compared. Items and content are the fakes ItemBuffer's spec uses.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local longhex = require("../../longhex")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local DirectionalItemBuffer = require("../../../src/core/world/DirectionalItemBuffer")
local Num = require("../../../src/core/java/Num")
local Reads = require("../../../src/core/arc/util/io/Reads")
local ReusableByteInStream = require("../../../src/core/arc/util/io/ReusableByteInStream")
local ReusableByteOutStream = require("../../../src/core/arc/util/io/ReusableByteOutStream")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Writes = require("../../../src/core/arc/util/io/Writes")

local vectors = json.decode(fs.readFile("data/upstream/vectors/buffers.json"))

local function bitsFloat(bits: number): number
	return Num.intBitsToFloat(bits)
end

local function withFakes(body: () -> ())
	local varsAny = Vars :: any
	local savedContent, savedTime = varsAny.content, Time.time
	varsAny.content = {
		item = function(_self: any, id: number): any
			return { id = id }
		end,
	}
	local ok, err = pcall(body)
	varsAny.content = savedContent
	Time.time = savedTime
	if not ok then
		error(err, 0)
	end
end

local function snap(b: any): ({ number }, { { string } })
	local buffers: { { string } } = {}
	for i, buffer in b.buffers do
		buffers[i] = longhex.snapshot(buffer)
	end
	return b.indexes, buffers
end

local function written(b: any): buffer
	local out = ReusableByteOutStream.new()
	b:write(Writes.new(DataOutputStream.new(out)))
	return out:toByteArray()
end

local function reader(bytes: buffer): any
	local instream = ReusableByteInStream.new()
	instream:setBytes(bytes)
	return Reads.new(DataInputStream.new(instream))
end

-- Direction 0 holding the given packed long, through a current-format read: the other
-- directions keep empty claims, and read does not clamp the index it is given.
local function loadedWith(hex: string): any
	local hi, lo = longhex.halves(hex)
	local out = ReusableByteOutStream.new()
	local w = Writes.new(DataOutputStream.new(out))
	w:b(1)
	w:b(1)
	w:l(hi, lo)
	for _ = 1, 3 do
		w:b(0)
		w:b(0)
	end
	local b = DirectionalItemBuffer.new(1)
	b:read(reader(out:toByteArray()))
	return b
end

-- The packed long accepting this item at this time puts in direction 0: BufferItem.get by
-- the public path.
local function packedByAccept(item: number, timeBits: number): string
	Time.time = bitsFloat(timeBits)
	local b = DirectionalItemBuffer.new(1)
	b:accept(0, { id = item })
	return longhex.snapshot(b.buffers[1])[1]
end

return {
	["BufferItem packs as Java's generated struct does, sign-extended time and all"] = function()
		withFakes(function()
			for _, entry in vectors.bufferItem.get do
				assert.equal(
					packedByAccept(entry.item, entry.time),
					entry.value,
					`get({entry.item}, bits {entry.time})`
				)
			end
		end)
	end,

	["BufferItemLegacy's packing decodes through a legacy read into the current one"] = function()
		withFakes(function()
			-- A legacy stream holds the vector's own packed value; reading it as legacy
			-- must store BufferItem.get of the item and time the vector packed.
			local function legacyLoadedWith(hex: string): string
				local hi, lo = longhex.halves(hex)
				local out = ReusableByteOutStream.new()
				local w = Writes.new(DataOutputStream.new(out))
				w:b(1)
				w:b(1)
				w:l(hi, lo)
				for _ = 1, 3 do
					w:b(0)
					w:b(0)
				end
				local b = DirectionalItemBuffer.new(1)
				b:read(reader(out:toByteArray()), true)
				return longhex.snapshot(b.buffers[1])[1]
			end
			for _, entry in vectors.bufferItemLegacy.get do
				assert.equal(
					legacyLoadedWith(entry.value),
					packedByAccept(entry.item, entry.time),
					`legacy get({entry.item}, bits {entry.time}) read back`
				)
			end
			for _, entry in vectors.bufferItemLegacy.decode do
				assert.equal(
					legacyLoadedWith(entry.value),
					packedByAccept(entry.item, entry.time),
					`legacy decode of {entry.value}`
				)
			end
		end)
	end,

	["a packed long polls back its item, and not before its time plus the speed"] = function()
		withFakes(function()
			for _, entry in vectors.bufferItem.decode do
				local b = loadedWith(entry.value)
				local t = bitsFloat(entry.time)
				if t == t then
					Time.time = t
					local got = b:poll(0, 0)
					assert.truthy(got ~= nil and got.id == entry.item, `poll at its time: {entry.value}`)
					if math.abs(t) ~= math.huge then
						assert.equal(
							b:poll(0, math.max(1, math.abs(t))),
							nil,
							`one big speed early is silent: {entry.value}`
						)
					end
				else
					Time.time = 0
					assert.equal(b:poll(0, 0), nil, "a NaN time never polls")
				end
			end
		end)
	end,

	["the script replays step by step: results, errors, indexes and backing arrays"] = function()
		withFakes(function()
			local script = vectors.directionalItemBuffer
			local b = DirectionalItemBuffer.new(script.capacity)
			local lastWritten: buffer? = nil
			local legacyBytes: buffer? = nil
			for stepIndex, step in script.steps do
				local label = `step {stepIndex} ({step.op})`
				local ok = true
				if step.op == "time" then
					Time.time = bitsFloat(step.time)
				elseif step.op == "accepts" then
					local got: any = false
					ok = pcall(function()
						got = b:accepts(step.buffer)
					end)
					if ok then
						assert.equal(got, step.result, label)
					end
				elseif step.op == "accept" then
					ok = pcall(function()
						b:accept(step.buffer, { id = step.item })
					end)
				elseif step.op == "poll" then
					Time.time = bitsFloat(step.time)
					local got = b:poll(step.buffer, bitsFloat(step.speed))
					assert.equal(if got == nil then nil else got.id, step.result, label)
				elseif step.op == "remove" then
					ok = pcall(function()
						b:remove(step.buffer)
					end)
				elseif step.op == "write" then
					lastWritten = written(b)
					assert.equal(longhex.bytesToHex(lastWritten :: buffer), step.bytes, label)
				elseif step.op == "legacyBytes" then
					legacyBytes = longhex.hexToBytes(step.bytes)
				elseif step.op == "readInto" then
					local back = DirectionalItemBuffer.new(step.capacity)
					back:read(reader(lastWritten :: buffer))
					local indexes, buffers = snap(back)
					assert.equal(indexes, step.indexes, label)
					assert.equal(buffers, step.buffers, label)
					continue
				elseif step.op == "readLegacy" then
					local back = DirectionalItemBuffer.new(2)
					back:read(reader(legacyBytes :: buffer), step.legacy)
					local indexes, buffers = snap(back)
					assert.equal(indexes, step.indexes, label)
					assert.equal(buffers, step.buffers, label)
					continue
				else
					error(`buffers.json: no op {step.op}`)
				end
				if step.error ~= nil then
					assert.truthy(not ok, `{label} errors in Java ({step.error})`)
				elseif step.op == "accept" or step.op == "remove" or step.op == "accepts" then
					assert.truthy(ok, `{label} runs in Java`)
				end
				local indexes, buffers = snap(b)
				assert.equal(indexes, step.indexes, label)
				assert.equal(buffers, step.buffers, label)
			end
		end)
	end,

	["a negative capacity is Java's NegativeArraySizeException; read keeps an unclamped index"] = function()
		assert.errors(function()
			DirectionalItemBuffer.new(-2)
		end, "NegativeArraySizeException: -2")
		withFakes(function()
			local b = loadedWith("0000000000000000")
			assert.equal(b.indexes, { 1, 0, 0, 0, 0 }, "the fifth slot rides along, unused as upstream's")
			assert.errors(function()
				b:accepts(5)
			end, "Index 5 out of bounds for length 5")
			assert.errors(function()
				b:remove(-1)
			end, "Index -1 out of bounds for length 4", "remove reads buffers first")
		end)
	end,
}
