--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/modules/PowerModule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: data and storage; read ignores BlockModule's legacy flag.

-- A building's power state: its status, its graph and its node links, and the read/write pair saves use.
--
-- The translation: upstream overrides read(Reads), so this read(read, legacy?) ignores legacy (BlockModule's
-- header says how the two Java forms route here). status is a float: what code stores in it rounds with
-- Num.f32 where it is computed, and a NaN or infinite status read from a save becomes 0, as upstream's does.
-- Every module is born in its own new PowerGraph, updater entity included, as upstream's field initializer
-- makes it.
local BlockModule = require("./BlockModule")
local ByteArrayOutputStream = require("../../java/ByteArrayOutputStream")
local Idle = require("../../entities/Idle")
local IntSeq = require("../../arc/struct/IntSeq")
local PowerGraph = require("../blocks/power/PowerGraph")

local room = ByteArrayOutputStream.room

local PowerModule = setmetatable({}, BlockModule)
PowerModule.__index = PowerModule

export type PowerModule = any

-- The buildings that rest until the status changes (Idle.luau), or false.
PowerModule.watch = false

function PowerModule.new(): PowerModule
	local self = setmetatable({}, PowerModule)
	--[[
	 * In case of unbuffered consumers, this is the percentage (1.0f = 100%) of the demanded power which can be supplied.
	 * Blocks will work at a reduced efficiency if this is not equal to 1.0f.
	 * In case of buffered consumers, this is the percentage of power stored in relation to the maximum capacity.
	 ]]
	self.status = 0
	self.init = false
	self.graph = PowerGraph.new()
	self.links = IntSeq.new()
	return self
end

-- Sets the status, for whoever isn't sure that nobody watches it.
function PowerModule.setStatus(self: PowerModule, status: number)
	if self.watch and self.status ~= status then
		Idle.stir(self)
	end
	self.status = status
end

function PowerModule.write(self: PowerModule, write: any)
	write:s(self.links.size)
	for i = 0, self.links.size - 1 do
		write:i(self.links:get(i))
	end
	write:f(self.status)
end

-- Not upstream's: what write writes, straight into a ByteArrayOutputStream (BuildingComp.writeAllTo).
function PowerModule.writeTo(self: PowerModule, out: any)
	local links, status = self.links, self.status
	local size, items = links.size, links.items
	local at = room(out, 6 + 4 * size)
	local buf = out.buf
	buffer.writeu16(buf, at, bit32.byteswap(size) // 65536)
	at += 2
	for i = 1, size do
		buffer.writeu32(buf, at, bit32.byteswap(items[i]))
		at += 4
	end
	buffer.writef32(buf, at, status)
	-- as writeFloat, which has one NaN
	buffer.writeu32(buf, at, if status == status then bit32.byteswap(buffer.readu32(buf, at)) else 0xc07f)
end

function PowerModule.read(self: PowerModule, read: any, _legacy: boolean?)
	if self.watch then
		Idle.stir(self)
	end
	self.links:clear()
	local amount = read:s()
	for _ = 1, amount do
		self.links:add(read:i())
	end
	self.status = read:f()
	if self.status ~= self.status or self.status == math.huge or self.status == -math.huge then
		self.status = 0
	end
end

function PowerModule.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerModule then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerModule
