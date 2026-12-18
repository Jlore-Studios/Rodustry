--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumePayloadDynamic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: build and its rebuild wait for the UI tables.

-- A consumer of whichever payload stacks its function names for a building, taken when triggered.
--
-- The translation: payloads (a Func<Building, Seq<PayloadStack>>) is a Luau function taking a building and
-- returning a Seq of stacks, read by index as upstream's does (its comment: the shared iterators upstream
-- guards against), and Java's Math.round(float) is the local round below (ties up), as ConsumeItems' is. A
-- dumped one's payloads is the dump's marker rather than a function, so it errors where it is called instead
-- of guessing (ConsumeItemDynamic's does the same). display is upstream's empty override: the block itself
-- shows the requirement. The building's payloads come through build:getPayloads(), as ConsumePayloads' do.
-- Not yet ported, erroring "not yet ported": build(build, table) and its private rebuild (the UI tables).
local Consume = require("./Consume")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumePayloadDynamic = setmetatable({}, Consume)
ConsumePayloadDynamic.__index = ConsumePayloadDynamic

export type ConsumePayloadDynamic = any

local function notPorted(what: string): never
	error(`ConsumePayloadDynamic: not yet ported ({what})`, 3)
end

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

function ConsumePayloadDynamic.build(_self: ConsumePayloadDynamic, _build: any, _table: any)
	notPorted("UI")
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
