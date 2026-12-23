--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumePayloadDynamic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a function of the building is a Luau function.

-- A consumer of whichever payload stacks its function names for a building, taken when triggered.
--
-- The translation: payloads (a Func<Building, Seq<PayloadStack>>) is a Luau function taking a building and
-- returning a Seq of stacks, read by index as upstream's does (its comment: the shared iterators upstream
-- guards against), and Java's Math.round(float) is the local round below (ties up), as ConsumeItems' is. A
-- dumped one's payloads is the dump's marker rather than a function, so it errors where it is called instead
-- of guessing (ConsumeItemDynamic's does the same). display is upstream's empty override: the block itself
-- shows the requirement. The building's payloads come through build:getPayloads(), as ConsumePayloads' do.
local Consume = require("./Consume")
local Num = require("../../java/Num")
local ReqImage = require("../../ui/ReqImage") :: any
local StatValues = require("../meta/StatValues")

local f32 = Num.f32

local ConsumePayloadDynamic = setmetatable({}, Consume)
ConsumePayloadDynamic.__index = ConsumePayloadDynamic

export type ConsumePayloadDynamic = any

-- Java's Math.round(float): the closest int, ties rounding up.
local function round(value: number): number
	return Num.toInt(math.floor(f32(value) + 0.5))
end

function ConsumePayloadDynamic.construct(self: ConsumePayloadDynamic, payloads: ((any) -> any)?)
	Consume.construct(self)
	self.payloads = payloads
end

function ConsumePayloadDynamic.new(payloads: ((any) -> any)?): ConsumePayloadDynamic
	local self = setmetatable({}, ConsumePayloadDynamic)
	ConsumePayloadDynamic.construct(self, payloads)
	return self
end

function ConsumePayloadDynamic.efficiency(self: ConsumePayloadDynamic, build: any): number
	local mult = self.multiplier(build)
	--prevent multithreading crash due to shared iterators
	local pay = self.payloads(build)
	for i = 0, pay.size - 1 do
		local stack = pay:get(i)
		if not build:getPayloads():contains(stack.item, round(f32(stack.amount * mult))) then
			return 0
		end
	end
	return 1
end

function ConsumePayloadDynamic.trigger(self: ConsumePayloadDynamic, build: any)
	local mult = self.multiplier(build)
	local pay = self.payloads(build)
	for i = 0, pay.size - 1 do
		local stack = pay:get(i)
		build:getPayloads():remove(stack.item, round(f32(stack.amount * mult)))
	end
end

function ConsumePayloadDynamic.display(_self: ConsumePayloadDynamic, _stats: any)
	--needs to be implemented by the block itself, not enough info to display here
end

local function rebuild(self: ConsumePayloadDynamic, build: any, table_: any)
	local inv = build:getPayloads()
	local pay = self.payloads(build)

	table_:clear()
	table_
		:tableCons(function(c: any)
			for i = 0, pay.size - 1 do
				local stack = pay:get(i)
				c:add(
					ReqImage.new(
						StatValues.stack(stack.item, round(f32(stack.amount * self.multiplier(build)))),
						function(): boolean
							return inv:contains(stack.item, round(f32(stack.amount * self.multiplier(build))))
						end
					)
				):padRight(8)
				if (i + 1) % 4 == 0 then
					c:row()
				end
			end
		end)
		:left()
end

function ConsumePayloadDynamic.build(self: ConsumePayloadDynamic, build: any, table_: any)
	local current = self.payloads(build)

	table_:tableCons(function(cont: any)
		table_:update(function()
			if not rawequal(current, self.payloads(build)) then
				rebuild(self, build, cont)
				current = self.payloads(build)
			end
		end)

		rebuild(self, build, cont)
	end)
end

function ConsumePayloadDynamic.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumePayloadDynamic then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumePayloadDynamic
