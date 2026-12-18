--!strict
-- Rodustry: original file (GPL-3.0).
-- PowerModule (src/core/world/modules/PowerModule.luau): its birth graph, its links, and the read/write pair saves
-- use, held to Java's bytes.

local assert = require("../../../assert")
local DataInputStream = require("../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../src/core/java/DataOutputStream")
local IntSeq = require("../../../../src/core/arc/struct/IntSeq")
local PowerGraph = require("../../../../src/core/world/blocks/power/PowerGraph")
local PowerModule = require("../../../../src/core/world/modules/PowerModule")
local Reads = require("../../../../src/core/arc/util/io/Reads")
local ReusableByteInStream = require("../../../../src/core/arc/util/io/ReusableByteInStream")
local ReusableByteOutStream = require("../../../../src/core/arc/util/io/ReusableByteOutStream")
local Writes = require("../../../../src/core/arc/util/io/Writes")

local function hex(buf: buffer): string
	local parts = {}
	for i = 0, buffer.len(buf) - 1 do
		table.insert(parts, string.format("%02X", buffer.readu8(buf, i)))
	end
	return table.concat(parts, " ")
end

-- Bytes written by hand, the way a save holds them.
local function readBytes(legacy: boolean?, fill: (any) -> ()): any
	local out = ReusableByteOutStream.new()
	local w = Writes.new(DataOutputStream.new(out))
	fill(w)
	local instream = ReusableByteInStream.new()
	instream:setBytes(out:toByteArray())
	local m = PowerModule.new()
	m.links:add(99)
	m:read(Reads.new(DataInputStream.new(instream)), legacy)
	return m
end

return {
	["new is unpowered, uninitialized, and born in its own graph"] = function()
		local m = PowerModule.new()
		assert.equal(m.status, 0)
		assert.equal(m.init, false)
		assert.truthy(PowerGraph.instanceOf(m.graph))
		assert.truthy(m.graph.entity ~= nil, "the graph has its updater entity")
		assert.truthy(m.graph.entity.graph == m.graph, "the updater ticks this graph")
		assert.truthy(IntSeq.instanceOf(m.links))
		assert.equal(m.links.size, 0)
		assert.truthy(PowerModule.instanceOf(m))

		-- Each module gets a fresh graph, and the ids count up one at a time.
		local other = PowerModule.new()
		assert.truthy(other.graph ~= m.graph)
		assert.equal(other.graph:getID(), m.graph:getID() + 1)
	end,

	["write writes the hand-computed bytes and read reads them back"] = function()
		local m = PowerModule.new()
		m.links:add(5)
		m.links:add(-1)
		m.links:add(70000)
		m.status = 2.5

		local out = ReusableByteOutStream.new()
		m:write(Writes.new(DataOutputStream.new(out)))
		-- short count 3, the ints 5, -1 and 70000, then the float 2.5.
		assert.equal(hex(out:toByteArray()), "00 03 00 00 00 05 FF FF FF FF 00 01 11 70 40 20 00 00")

		local back: any = readBytes(nil, function(w: any)
			w:s(3)
			w:i(5)
			w:i(-1)
			w:i(70000)
			w:f(2.5)
		end)
		assert.equal(back.links.size, 3, "the old link 99 was cleared")
		assert.equal(back.links:get(0), 5)
		assert.equal(back.links:get(1), -1)
		assert.equal(back.links:get(2), 70000)
		assert.equal(back.status, 2.5)
	end,

	["read ignores the legacy flag and zeroes a broken status"] = function()
		-- PowerModule overrides read(Reads): the legacy form reads the same shorts and floats.
		local legacy: any = readBytes(true, function(w: any)
			w:s(1)
			w:i(42)
			w:f(0.5)
		end)
		assert.equal(legacy.links:get(0), 42)
		assert.equal(legacy.status, 0.5)

		-- A NaN or infinite status (a corrupt save) becomes 0; a finite one, even -0, is kept.
		for _, broken in { 0 / 0, math.huge, -math.huge } do
			local m: any = readBytes(nil, function(w: any)
				w:s(0)
				w:f(broken)
			end)
			assert.equal(m.status, 0)
			assert.equal(m.links.size, 0)
		end
		local kept: any = readBytes(nil, function(w: any)
			w:s(0)
			w:f(-0)
		end)
		assert.equal(1 / kept.status, -math.huge, "a -0 status stays -0")
	end,
}
