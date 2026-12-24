--!strict
-- Rodustry: original file (GPL-3.0).
-- PayloadStack and PayloadSeq (src/core/type/): the stack forms and comparisons, the counts and their
-- overloads over a real ObjectIntMap, and the save bytes in both formats.

local assert = require("../../assert")
local Blocks = require("../../../src/core/content/Blocks")
local ContentType = require("../../../src/core/ctype/ContentType")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Obj = require("../../../src/core/java/Obj")
local PayloadSeq = require("../../../src/core/type/PayloadSeq")
local PayloadStack = require("../../../src/core/type/PayloadStack")
local Reads = require("../../../src/core/arc/util/io/Reads")
local ReusableByteInStream = require("../../../src/core/arc/util/io/ReusableByteInStream")
local ReusableByteOutStream = require("../../../src/core/arc/util/io/ReusableByteOutStream")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")
local Writes = require("../../../src/core/arc/util/io/Writes")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function written(seq: any): buffer
	local out = ReusableByteOutStream.new()
	seq:write(Writes.new(DataOutputStream.new(out)))
	return out:toByteArray()
end

local function readBack(bytes: buffer): any
	local instream = ReusableByteInStream.new()
	instream:setBytes(bytes)
	local back = PayloadSeq.new()
	back:read(Reads.new(DataInputStream.new(instream)))
	return back
end

-- Java's big-endian short and int as bytes, built here so the expected save format doesn't reuse Writes.
local function be2(value: number): string
	local v = value % 65536
	return string.char(v // 256, v % 256)
end

local function be4(value: number): string
	local v = value % 4294967296
	return string.char(v // 16777216, (v // 65536) % 256, (v // 256) % 256, v % 256)
end

return {
	["PayloadStack defaults to one router, and with and list pair their arguments"] = function()
		build()
		local bare = PayloadStack.new()
		assert.truthy(rawequal(bare.item, Blocks.router), "the field initializer's Blocks.router")
		assert.equal(bare.amount, 1)
		assert.equal(PayloadStack.new(Blocks.router).amount, 1)

		local wall = Vars.content:block("copper-wall")
		local stacks = PayloadStack.with(Blocks.router, 2, wall, 3.9)
		assert.equal(#stacks, 2)
		assert.truthy(rawequal(stacks[1].item, Blocks.router))
		assert.equal(stacks[1].amount, 2)
		assert.equal(stacks[2].amount, 3, "an amount is read as Number.intValue reads it")
		local listed = PayloadStack.list(wall, 5)
		assert.truthy(Seq.instanceOf(listed))
		assert.equal(listed.size, 1)
		assert.equal(listed:get(0).amount, 5)
		assert.errors(function()
			PayloadStack.with(Blocks.router)
		end, "out of bounds")

		local a = PayloadStack.new(Blocks.router, 2)
		assert.truthy(a:equals(PayloadStack.new(Blocks.router, 2)))
		assert.truthy(not a:equals(PayloadStack.new(Blocks.router, 3)))
		assert.truthy(not a:equals(PayloadStack.new(wall, 2)))
		assert.truthy(not a:equals(nil))
		-- compareTo and toString read the item's.
		local w = PayloadStack.new(wall, 2)
		assert.equal(w:compareTo(PayloadStack.new(wall, 9)), 0, "compareTo is the item's, the amount is ignored")
		assert.truthy(w:compareTo(PayloadStack.new(Vars.content:block("titanium-wall"), 2)) ~= 0)
		assert.equal(w:toString(), "BlockStack{item=copper-wall, amount=2}")
	end,

	["PayloadSeq counts, with every add, remove and contains form routed as Java's are"] = function()
		build()
		local router = Blocks.router
		local wall = Vars.content:block("copper-wall")
		local stell = Vars.content:unit("stell")
		local seq = PayloadSeq.new()
		assert.truthy(seq:isEmpty())
		assert.truthy(not seq:any())
		assert.equal(seq:total(), 0)
		assert.equal(seq:get(router), 0, "an unheld content counts 0")

		seq:add(nil)
		seq:add(nil, 4)
		assert.equal(seq:total(), 0, "a nil block adds nothing, as Java's null guard does")

		seq:add(router)
		seq:add(router, 2)
		seq:add(stell, 5)
		assert.equal(seq:get(router), 3)
		assert.equal(seq:total(), 8)
		assert.truthy(seq:any())
		assert.truthy(seq:contains(router))
		assert.truthy(seq:contains(router, 3))
		assert.truthy(not seq:contains(router, 4))
		assert.truthy(seq:contains(PayloadStack.new(stell, 5)))
		assert.truthy(not seq:contains(PayloadStack.new(stell, 6)))
		assert.truthy(seq:contains(PayloadStack.list(router, 3, stell, 2)))
		assert.truthy(not seq:contains(PayloadStack.list(router, 3, wall, 1)))

		seq:remove(router)
		assert.equal(seq:get(router), 2)
		seq:remove(PayloadStack.list(stell, 2, router, 1))
		assert.equal(seq:get(stell), 3)
		assert.equal(seq:total(), 4)
		seq:remove(wall, 2)
		assert.equal(seq:get(wall), -2, "a remove past what is held counts negative, as Java's does")
		assert.equal(seq:total(), 2)

		assert.truthy(
			rawequal(
				seq:removeAll(function(c: any): boolean
					return c == wall or c == stell
				end),
				seq
			),
			"removeAll returns this"
		)
		assert.equal(seq:get(stell), 0)
		assert.equal(seq:total(), 1, "the removed counts leave the total, the negative one back in")
		seq:clear()
		assert.truthy(seq:isEmpty())
		assert.equal(seq:get(router), 0)
	end,

	["the save bytes are the negated-size format, and both formats read back"] = function()
		build()
		local router = Blocks.router
		local one = PayloadSeq.new()
		one:add(router, 7)
		-- write.s(-size), then per entry write.b(type ordinal), write.s(id), write.i(value): block is ordinal 1.
		local expected = be2(-1) .. string.char(1) .. be2(router.id) .. be4(7)
		assert.equal(buffer.tostring(written(one)), expected)
		local back = readBack(written(one))
		assert.equal(back:get(router), 7)
		assert.equal(back:total(), 7)

		local multi = PayloadSeq.new()
		local wall = Vars.content:block("copper-wall")
		local stell = Vars.content:unit("stell")
		multi:add(router, 2)
		multi:add(wall, 3)
		multi:add(stell, 4)
		local round = readBack(written(multi))
		assert.equal(round:get(router), 2)
		assert.equal(round:get(wall), 3)
		assert.equal(round:get(stell), 4, "a unit type rides by its own content type")
		assert.equal(round:total(), 9)

		-- The old format: a count that isn't negative, then block id and value per entry.
		local old = readBack(buffer.fromstring(be2(1) .. be2(wall.id) .. be4(6)))
		assert.equal(old:get(wall), 6)
		assert.equal(old:total(), 6)

		-- An id no content has reads back as nothing held, and a read replaces what was there.
		local unknown = readBack(buffer.fromstring(be2(-1) .. string.char(1) .. be2(32000) .. be4(5)))
		assert.equal(unknown:total(), 0)
		multi:read(Reads.new(DataInputStream.new((function(): any
			local s = ReusableByteInStream.new()
			s:setBytes(written(one))
			return s
		end)())))
		assert.equal(multi:get(wall), 0)
		assert.equal(multi:total(), 7)
	end,

	["what it saves is the same whatever the process hashed before"] = function()
		build()
		local held = {
			Vars.content:block("carbide-wall-large"),
			Vars.content:unit("locus"),
			Vars.content:block("tungsten-wall-large"),
			Vars.content:unit("stell"),
		}
		local blockType, unitType = ContentType.block.ordinal, ContentType.unit.ordinal
		local walls = { held[1].id, held[3].id }
		local units = { held[2].id, held[4].id }
		table.sort(walls)
		table.sort(units)
		assert.truthy(blockType < unitType)
		local expected = be2(-4)
		for _, id in walls do
			expected ..= string.char(blockType) .. be2(id) .. be4(1)
		end
		for _, id in units do
			expected ..= string.char(unitType) .. be2(id) .. be4(1)
		end

		-- Each server has its own history, by which a content got its identity hash, and a map its order.
		local identities, last = Obj.identityState()
		local saved = {}
		for turn = 1, 4 do
			Obj.resetIdentities()
			for i = 0, 3 do
				Obj.identityHashCode(held[(turn + i) % 4 + 1])
			end
			local seq = PayloadSeq.new()
			for _, content in held do
				seq:add(content)
			end
			saved[turn] = buffer.tostring(written(seq))
		end
		Obj.restoreIdentities(identities, last)
		assert.equal(saved, { expected, expected, expected, expected })
	end,
}
