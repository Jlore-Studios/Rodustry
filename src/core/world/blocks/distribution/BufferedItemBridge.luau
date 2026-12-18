--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/BufferedItemBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building or stats.

-- An unpowered item bridge with a buffer: items it takes wait bufferCapacity deep,
-- then cross after speed ticks.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BufferedItemBridgeBuild, upstream's inner class, comes with the
--     buildings, and with it the ItemBuffer it holds.
--   - Stats: setStats.
local ItemBridge = require("./ItemBridge")
local Num = require("../../../java/Num")

local f32 = Num.f32

local BufferedItemBridge = setmetatable({}, ItemBridge)
BufferedItemBridge.__index = BufferedItemBridge

export type BufferedItemBridge = any

local function notPorted(what: string): never
	error(`BufferedItemBridge: not yet ported ({what})`, 3)
end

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

function BufferedItemBridge.setStats(_self: BufferedItemBridge)
	notPorted("Stats")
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
