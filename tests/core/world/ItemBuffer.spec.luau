--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemBuffer (src/core/world/ItemBuffer.luau) against ItemBuffer.java, from
-- data/upstream/vectors/buffers.json (tools/extract/Vectors.java): TimeItem's packing over the short and
-- float edges, its decoding of random longs through poll (the item it returns at the packed time, and
-- silence that much early again), and three scripts (capacities 3, 1 and 0) of accepts, polls and
-- removes, each step's index and whole backing array compared, the write bytes compared, and reads
-- into buffers of other capacities. Java's items there are three fake ones with ids 0, 1 and 2; here a
-- fake content answers item(id) with a table carrying the id, which is all accept and poll read.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local longhex = require("../../longhex")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local ItemBuffer = require("../../../src/core/world/ItemBuffer")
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

local function written(b: any): buffer
	local out = ReusableByteOutStream.new()
	b:write(Writes.new(DataOutputStream.new(out)))
	return out:toByteArray()
end

local function readInto(b: any, bytes: buffer)
	local instream = ReusableByteInStream.new()
	instream:setBytes(bytes)
	b:read(Reads.new(DataInputStream.new(instream)))
end

-- Bytes holding one queued value for read: two slots claimed, since read clamps the index
-- to length - 1, which leaves it at 1 with the value in slot 0 of a capacity-2 buffer.
local function oneValueBytes(hex: string): buffer
	local hi, lo = longhex.halves(hex)
	local out = ReusableByteOutStream.new()
	local w = Writes.new(DataOutputStream.new(out))
	w:b(2)
	w:b(2)
	w:l(hi, lo)
	w:l(0, 0)
	return out:toByteArray()
end

return {
	["TimeItem packs every short and float edge as Java's generated struct does"] = function()
		withFakes(function()
			for _, entry in vectors.timeItem.get do
				Time.time = bitsFloat(entry.time)
				local b = ItemBuffer.new(1)
				b:accept({ id = entry.item }, entry.data)
				assert.equal(
					longhex.snapshot(b.buffer),
					{ entry.value },
					`get({entry.data}, {entry.item}, bits {entry.time})`
				)
			end
		end)
	end,

	["a packed long polls back its item, and not before its time plus the speed"] = function()
		withFakes(function()
			for _, entry in vectors.timeItem.decode do
				local b = ItemBuffer.new(2)
				readInto(b, oneValueBytes(entry.value))
				local t = bitsFloat(entry.time)
				if t == t then
					Time.time = t
					local got = b:poll(0)
					assert.truthy(got ~= nil and got.id == entry.item, `poll at its time: {entry.value}`)
					if math.abs(t) ~= math.huge then
						-- A speed a float of this size can feel: at the packed time
						-- itself, that much early must stay silent.
						assert.equal(
							b:poll(math.max(1, math.abs(t))),
							nil,
							`one big speed early is silent: {entry.value}`
						)
					end
				else
					Time.time = 0
					assert.equal(b:poll(0), nil, "a NaN time never polls")
				end
			end
		end)
	end,

	["the scripts replay step by step: results, errors, index and backing array"] = function()
		withFakes(function()
			for _, script in vectors.itemBuffer do
				local b = ItemBuffer.new(script.capacity)
				local lastWritten: buffer? = nil
				for stepIndex, step in script.steps do
					local label = `capacity {script.capacity} step {stepIndex} ({step.op})`
					local ok: boolean, result: any = true, nil
					if step.op == "time" then
						Time.time = bitsFloat(step.time)
					elseif step.op == "accepts" then
						result = b:accepts()
						assert.equal(result, step.result, label)
					elseif step.op == "accept" then
						ok = pcall(function()
							b:accept({ id = step.item }, step.data)
						end)
					elseif step.op == "acceptDefault" then
						ok = pcall(function()
							b:accept({ id = step.item })
						end)
					elseif step.op == "poll" then
						Time.time = bitsFloat(step.time)
						local got = b:poll(bitsFloat(step.speed))
						assert.equal(if got == nil then nil else got.id, step.result, label)
					elseif step.op == "remove" then
						ok = pcall(function()
							b:remove()
						end)
					elseif step.op == "write" then
						lastWritten = written(b)
						assert.equal(longhex.bytesToHex(lastWritten :: buffer), step.bytes, label)
					elseif step.op == "readInto" then
						local back = ItemBuffer.new(step.capacity)
						readInto(back, lastWritten :: buffer)
						assert.equal(back.index, step.index, label)
						assert.equal(longhex.snapshot(back.buffer), step.buffer, label)
						continue
					else
						error(`buffers.json: no op {step.op}`)
					end
					if step.error ~= nil then
						assert.truthy(not ok, `{label} errors in Java ({step.error})`)
					elseif step.op == "accept" or step.op == "acceptDefault" or step.op == "remove" then
						assert.truthy(ok, `{label} runs in Java`)
					end
					assert.equal(b.index, step.index, label)
					assert.equal(longhex.snapshot(b.buffer), step.buffer, label)
				end
			end
		end)
	end,

	["a negative capacity is Java's NegativeArraySizeException"] = function()
		assert.errors(function()
			ItemBuffer.new(-1)
		end, "NegativeArraySizeException: -1")
	end,
}
