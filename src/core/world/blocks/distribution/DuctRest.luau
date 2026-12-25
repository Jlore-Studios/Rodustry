--!strict
-- Rodustry: original file (GPL-3.0).
-- When a duct, a duct router or an overflow duct can be passed over (src/core/entities/Idle.luau). The three have the same update: progress
-- goes up while there is an item, and once it is up to one step the item goes on, if somebody takes it. So another update changes
-- nothing of one that is empty, and only the progress of one that has tried and that nobody takes the item of.
local Idle = require("../../../entities/Idle")

local scratch = buffer.create(4)
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

local DuctRest = {}

-- Whether it can rest at all: not one that is turned off, whose efficiency is 0. updateTile: that of the class that asks, since one below it
-- may do more.
@native
function DuctRest.may(self: any, updateTile: any): boolean
	return getmetatable(self).updateTile == updateTile and self.efficiency == 1
end

-- Whether it holds an item that its last update tried to pass on. So one that rests has its item drawn at its end, and Duct.draw needn't
-- have it settled. (Without an item it is empty: its update takes up what there is.)
@native
function DuctRest.tried(self: any): boolean
	return self.current ~= nil and self.progressField >= f32(1 - f32(1 / self.block.speed))
end

-- Whether `other` refuses its item, and has it woken before it doesn't.
function DuctRest.refused(self: any, other: any): boolean
	if other == nil then
		return true
	elseif other.team ~= self.team then
		Idle.follow(other, self)
		return true
	end
	return not other:acceptItem(self, self.current) and Idle.watchAccept(other, self, self)
end

-- catchUp of one that holds an item.
@native
function DuctRest.catchUp(self: any, idle: Idle.Idle, from: number, to: number)
	local speed, scale, progress = self.block.speed, self.timeScale, self.progressField
	local deltas, kept = idle.deltas, Idle.KEPT
	for pass = from + 1, to do
		progress = f32(progress + f32(f32(f32(deltas[pass % kept + 1] * scale) / speed) * 2))
	end
	self.progressField = progress
end

return DuctRest
