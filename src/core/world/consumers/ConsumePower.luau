--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumePower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: display waits for Stats.

-- Consumer class for blocks which consume power while being connected to a power graph.
--
-- Not yet ported: display(stats) adds Stat.powerCapacity or Stat.powerUse to a block's Stats, which aren't ported;
-- it errors instead of dropping the entry. requestedPower's direct form calls the building's shouldConsume(),
-- which BuildingComp gains with updateConsumption; until then a real Building errors there, as it should.
local Consume = require("./Consume")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumePower = setmetatable({}, Consume)
ConsumePower.__index = ConsumePower

export type ConsumePower = any

-- new() is Java's protected ConsumePower(), and new(usage, capacity, buffered) the public one. ContentData makes
-- each dumped consPower with new() and sets every field the dump holds.
function ConsumePower.construct(self: ConsumePower, usage: number?, capacity: number?, buffered: boolean?)
	Consume.construct(self)
	-- The maximum amount of power which can be processed per tick. This might influence efficiency or load a buffer.
	self.usage = f32(usage or 0)
	-- The maximum power capacity in power units.
	self.capacity = f32(capacity or 0)
	-- True if the module can store power.
	self.buffered = buffered or false
end

function ConsumePower.new(usage: number?, capacity: number?, buffered: boolean?): ConsumePower
	local self = setmetatable({}, ConsumePower)
	ConsumePower.construct(self, usage, capacity, buffered)
	return self
end

function ConsumePower.apply(_self: ConsumePower, block: any)
	block.hasPower = true
	block.consPower = _self
end

function ConsumePower.ignore(self: ConsumePower): boolean
	return self.buffered
end

function ConsumePower.efficiency(_self: ConsumePower, build: any): number
	return build.power.status
end

function ConsumePower.display(_self: ConsumePower, _stats: any)
	error("ConsumePower.display: not yet ported (Stats)", 2)
end

--[[
 * Retrieves the amount of power which is requested for the given block and entity.
 * @param entity The entity which contains the power module.
 * @return The amount of power which is requested per tick.
 ]]
function ConsumePower.requestedPower(self: ConsumePower, entity: any): number
	if self.buffered then
		return f32(f32(1 - entity.power.status) * self.capacity)
	end
	return f32(self.usage * (if entity:shouldConsume() then 1 else 0))
end

function ConsumePower.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumePower then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumePower
