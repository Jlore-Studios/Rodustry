--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeLiquidBase.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the abstract class as a Luau class; consumes errors as abstract.

-- The base of the liquid consumers: an amount a tick, and which liquids it takes.
--
-- The translation: ConsumeLiquidBase(amount) and ConsumeLiquidBase() are one new(amount?), the amount
-- defaulting to 0 as Java's fields do. The class is abstract upstream, so the port keeps a new() for its
-- subclasses' construct chain, and consumes(liquid) errors as abstract (BlockModule's write does the same).
local Consume = require("./Consume")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumeLiquidBase = setmetatable({}, Consume)
ConsumeLiquidBase.__index = ConsumeLiquidBase

export type ConsumeLiquidBase = any

function ConsumeLiquidBase.construct(self: ConsumeLiquidBase, amount: number?)
	Consume.construct(self)
	-- amount used per frame
	self.amount = f32(amount or 0)
end

function ConsumeLiquidBase.new(amount: number?): ConsumeLiquidBase
	local self = setmetatable({}, ConsumeLiquidBase)
	ConsumeLiquidBase.construct(self, amount)
	return self
end

function ConsumeLiquidBase.apply(_self: ConsumeLiquidBase, block: any)
	block.hasLiquids = true
end

function ConsumeLiquidBase.consumes(_self: ConsumeLiquidBase, _liquid: any): boolean
	error("ConsumeLiquidBase.consumes is abstract", 2)
end

function ConsumeLiquidBase.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeLiquidBase then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeLiquidBase
