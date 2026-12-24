--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/PayloadSeq.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the total field is totalField beside total(); the add, remove and contains overloads are one method each; write goes by content, not by hash.

-- A count of payload contents (blocks and unit types) a building holds, plus the total. The payload consumers
-- read and take from it, and saves write it.
--
-- The translation:
-- - The private fields payloads (an ObjectIntMap) and total keep their names but for total, which is totalField
--   beside the total() method (CLAUDE.md, rule 3). Counts are
--   plain numbers, as ItemModule keeps its; the map's own values wrap to int, as Java's do.
-- - add(block) and add(block, amount) are one method; a nil block adds nothing, as Java's null guard does, and
--   every remove routes through it, so the removes are nil-safe the same way. remove(block), remove(block,
--   amount) and remove(stacks) are one method, and contains(block), contains(block, amount), contains(stack) and
--   contains(stacks) are one method, each told apart as it runs (a Seq, a PayloadStack, a bare content).
-- - write negates the size (the new format, as upstream's comment says) and read takes both formats: a count
--   that isn't negative is the old block-only one. A content type's ordinal indexes ContentType.all from 0, so
--   the Luau array takes it + 1. An unknown id reads back nil and add skips it, as Java's does.
-- - write goes through the map in Java, by the identity hashes of the contents, which are arbitrary. Here it goes by
--   their types and ids: a world's hash has what its buildings save (World.hash), and the same game must have the same
--   one on every server, whatever ran there before.
local ContentType = require("../ctype/ContentType")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local PayloadStack = require("./PayloadStack")
local Seq = require("../arc/struct/Seq")
local Vars = require("../Vars")

local PayloadSeq = {}
PayloadSeq.__index = PayloadSeq

export type PayloadSeq = any

function PayloadSeq.new(): PayloadSeq
	local self = setmetatable({}, PayloadSeq)
	self.payloads = ObjectIntMap.new()
	self.totalField = 0
	return self
end

function PayloadSeq.isEmpty(self: PayloadSeq): boolean
	return self.totalField == 0
end

function PayloadSeq.any(self: PayloadSeq): boolean
	return self.totalField > 0
end

function PayloadSeq.total(self: PayloadSeq): number
	return self.totalField
end

-- add(block) and add(block, amount): one method, a nil amount one of it.
function PayloadSeq.add(self: PayloadSeq, block: any, amount: number?)
	if block == nil then
		return
	end
	local count = amount or 1
	self.payloads:increment(block, count)
	self.totalField += count
end

-- remove(block), remove(block, amount) and remove(stacks): one method told apart by its arguments.
function PayloadSeq.remove(self: PayloadSeq, block: any, amount: number?)
	if Seq.instanceOf(block) then
		block:each(function(b: any)
			self:remove(b.item, b.amount)
		end)
	elseif amount ~= nil then
		self:add(block, -amount)
	else
		self:add(block, -1)
	end
end

-- @return this object
function PayloadSeq.removeAll(self: PayloadSeq, pred: (any) -> boolean): PayloadSeq
	local iter = self.payloads:iterator()
	while iter:hasNext() do
		local e = iter:next()
		if pred(e.key) then
			iter:remove()
			self.totalField -= e.value
		end
	end
	return self
end

function PayloadSeq.clear(self: PayloadSeq)
	self.payloads:clear()
	self.totalField = 0
end

function PayloadSeq.get(self: PayloadSeq, block: any): number
	return self.payloads:get(block)
end

-- contains(block), contains(block, amount), contains(stack) and contains(stacks): one method told apart by
-- its arguments.
function PayloadSeq.contains(self: PayloadSeq, block: any, amount: number?): boolean
	if Seq.instanceOf(block) then
		return not block:containsBoolf(function(b: any): boolean
			return self:get(b.item) < b.amount
		end)
	end
	if PayloadStack.instanceOf(block) then
		return self:get(block.item) >= block.amount
	end
	return self:get(block) >= (amount or 1)
end

function PayloadSeq.write(self: PayloadSeq, write: any)
	--IMPORTANT NOTICE: size is negated here because I changed the format of this class at some point
	--negated = new format
	write:s(-self.payloads.size)
	local entries = {}
	for _, entry in self.payloads do
		table.insert(entries, { kind = entry.key:getContentType().ordinal, id = entry.key.id, count = entry.value })
	end
	table.sort(entries, function(a, b): boolean
		return if a.kind ~= b.kind then a.kind < b.kind else a.id < b.id
	end)
	for _, entry in entries do
		write:b(entry.kind)
		write:s(entry.id)
		write:i(entry.count)
	end
end

function PayloadSeq.read(self: PayloadSeq, read: any)
	self.totalField = 0
	self.payloads:clear()
	local amount = read:s()
	if amount >= 0 then
		--old format, block only - can safely ignore, really
		for _i = 1, amount do
			self:add(Vars.content:block(read:s()), read:i())
		end
	else
		--new format
		for _i = 1, -amount do
			self:add(Vars.content:getByID(ContentType.all[read:ub() + 1], read:s()), read:i())
		end
	end
end

-- x instanceof PayloadSeq.
function PayloadSeq.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if rawequal(class, PayloadSeq) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

return PayloadSeq
