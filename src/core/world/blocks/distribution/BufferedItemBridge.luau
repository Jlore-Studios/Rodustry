--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/BufferedItemBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- An unpowered item bridge with a buffer: items it takes wait bufferCapacity deep,
-- then cross after speed ticks.
local Idle = require("../../../entities/Idle")
local ItemBridge = require("./ItemBridge")
local ItemBuffer = require("../../ItemBuffer")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local BufferedItemBridge = setmetatable({}, ItemBridge)
BufferedItemBridge.__index = BufferedItemBridge

export type BufferedItemBridge = any

function BufferedItemBridge.construct(self: BufferedItemBridge, name: string)
	ItemBridge.construct(self, name)
	self.timerAccept = self.timers
	self.timers += 1

	self.speed = f32(40)
	self.bufferCapacity = 50
	self.displayedSpeed = f32(11)

	self.hasPower = false
	self.hasItems = true
	self.canOverdrive = true
end

function BufferedItemBridge.new(name: string): BufferedItemBridge
	local self = setmetatable({}, BufferedItemBridge)
	BufferedItemBridge.construct(self, name)
	return self
end

function BufferedItemBridge.setStats(self: BufferedItemBridge)
	ItemBridge.setStats(self)

	--Hard to calculate, fps and overdive reliant. Movement speed taken from testing
	self.stats:add(Stat.itemsMoved, self.displayedSpeed, StatUnit.itemsSecond)
end

-- Java's BufferedItemBridge.BufferedItemBridgeBuild.
local BufferedItemBridgeBuild = setmetatable({}, ItemBridge.ItemBridgeBuild)
BufferedItemBridgeBuild.__index = BufferedItemBridgeBuild
BufferedItemBridge.BufferedItemBridgeBuild = BufferedItemBridgeBuild
BufferedItemBridge.buildClass = BufferedItemBridgeBuild

function BufferedItemBridgeBuild.construct(self: any, block: any)
	ItemBridge.ItemBridgeBuild.construct(self, block)
	self.buffer = ItemBuffer.new(block.bufferCapacity)
end

function BufferedItemBridgeBuild.updateTransport(self: any, other: any)
	local buffer, items = self.buffer, self.items
	if buffer:accepts() and items:total() > 0 then
		buffer:accept(items:take())
	end

	local item = buffer:poll(f32(self.block.speed / self.timeScale))
	if self:timer(self.block.timerAccept, f32(4 / self.timeScale)) and item ~= nil and other:acceptItem(self, item) then
		self.moved = true
		other:handleItem(self, item)
		buffer:remove()
	end
end

-- Its next item goes first from its items to the buffer, and then to the other end.
function BufferedItemBridgeBuild.transportRests(self: any, other: any): boolean
	local buffer = self.buffer
	if buffer:accepts() and self.items:total() > 0 then
		return false
	end
	local item = buffer:first()
	return item == nil or (not other:acceptItem(self, item) and Idle.watchAccept(other, self, self))
end

function BufferedItemBridgeBuild.catchUpTransport(self: any, idle: any, from: number, to: number)
	Idle.timer(idle, self, self.block.timerAccept, f32(4 / self.timeScale), from, to)
end

function BufferedItemBridgeBuild.catchUpDump(_self: any, _idle: any, _from: number, _to: number) end

function BufferedItemBridgeBuild.doDump(self: any)
	self:dumped(not self:dump())
end

function BufferedItemBridgeBuild.write(self: any, write: any)
	ItemBridge.ItemBridgeBuild.write(self, write)
	self.buffer:write(write)
end

function BufferedItemBridgeBuild.read(self: any, read: any, revision: number)
	ItemBridge.ItemBridgeBuild.read(self, read, revision)
	self.buffer:read(read)
end

-- Whether x is a BufferedItemBridge: its class, or a superclass of its class, is BufferedItemBridge.
function BufferedItemBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BufferedItemBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BufferedItemBridge
