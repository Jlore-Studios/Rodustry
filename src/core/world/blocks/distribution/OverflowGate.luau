--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/OverflowGate.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building.

-- The conveyors' overflow gate: items pass straight instantly while ahead takes
-- them, else to the sides; inverted (an underflow gate) the sides come first. It
-- holds nothing and never updates.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: OverflowGateBuild, upstream's inner class, comes with the
--     buildings, and with it the instant hand-off.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Num = require("../../../java/Num")

local f32 = Num.f32

local OverflowGate = setmetatable({}, Block)
OverflowGate.__index = OverflowGate

export type OverflowGate = any

function OverflowGate.construct(self: OverflowGate, name: string)
	Block.construct(self, name)
	self.speed = f32(1)
	self.invert = false

	self.hasItems = true
	self.underBullets = true
	self.update = false
	self.destructible = true
	self.group = BlockGroup.transportation
	self.instantTransfer = true
	self.unloadable = false
	self.canOverdrive = false
	self.itemCapacity = 0
	self.drawCached = true
	self.drawDynamic = false
end

function OverflowGate.new(name: string): OverflowGate
	local self = setmetatable({}, OverflowGate)
	OverflowGate.construct(self, name)
	return self
end

function OverflowGate.outputsItems(_self: OverflowGate): boolean
	return true
end

-- Whether x is an OverflowGate: its class, or a superclass of its class, is OverflowGate.
function OverflowGate.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == OverflowGate then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return OverflowGate
