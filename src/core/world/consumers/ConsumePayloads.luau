--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumePayloads.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: build waits for the UI tables.

-- A consumer of a fixed set of payload stacks, taken from a building's payloads when triggered.
--
-- The translation: payloads (a Seq<PayloadStack>) stays a Seq, as the dump and PayloadStack.list make it, and
-- Java's Math.round(float) is the local round below (ties up), as ConsumeItems' is. The building's payloads
-- come through build:getPayloads(), BuildingComp's nil by default, so a building that holds none errors where
-- Java's throws, as upstream's does. Not yet ported, erroring "not yet ported": build(build, table) (the
-- UI tables), and calling a display value display adds (it draws its stack into a UI table).
local Consume = require("./Consume")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")
local Stat = require("../meta/Stat")

local f32 = Num.f32

local ConsumePayloads = setmetatable({}, Consume)
ConsumePayloads.__index = ConsumePayloads

export type ConsumePayloads = any

local function notPorted(what: string): never
	error(`ConsumePayloads: not yet ported ({what})`, 3)
end

-- Java's Math.round(float): the closest int, ties rounding up.
local function round(value: number): number
	return Num.toInt(math.floor(f32(value) + 0.5))
end

-- new(payloads) is the public form; new() is the form the content dump's instances take before their fields
-- are set, its payloads an empty Seq.
function ConsumePayloads.construct(self: ConsumePayloads, payloads: any?)
	Consume.construct(self)
	self.payloads = if payloads ~= nil then payloads else Seq.new()
end

function ConsumePayloads.new(payloads: any?): ConsumePayloads
	local self = setmetatable({}, ConsumePayloads)
	ConsumePayloads.construct(self, payloads)
	return self
end

function ConsumePayloads.efficiency(self: ConsumePayloads, build: any): number
	local mult = self.multiplier(build)
	for _, stack in self.payloads do
		if not build:getPayloads():contains(stack.item, round(f32(stack.amount * mult))) then
			return 0
		end
	end
	return 1
end

function ConsumePayloads.trigger(self: ConsumePayloads, build: any)
	local mult = self.multiplier(build)
	for _, stack in self.payloads do
		build:getPayloads():remove(stack.item, round(f32(stack.amount * mult)))
	end
end

function ConsumePayloads.display(self: ConsumePayloads, stats: any)
	for _, stack in self.payloads do
		stats:add(Stat.input, function(_table: any)
			-- Upstream adds the stack's image and its item's localized name to the table.
			local _held = stack
			notPorted("UI")
		end)
	end
end

function ConsumePayloads.build(_self: ConsumePayloads, _build: any, _table: any)
	notPorted("UI")
end

function ConsumePayloads.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumePayloads then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumePayloads
