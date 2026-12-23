--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumePayloadFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a Boolf is a Luau function.

-- A consumer of one of whichever payload contents (blocks, then unit types) its filter passes, taken when
-- triggered.
--
-- The translation: filter (a Boolf<UnlockableContent>) is a Luau function, and fitting (an UnlockableContent[])
-- is a Luau array, cached by the constructor as upstream's comment says. Java's Seq.add(Seq) overload, which
-- adds the units to the copied blocks, is Seq's addAll here (Seq.add takes single values). A dumped one's
-- filter is the dump's marker rather than a function, so it errors where it is called instead of filtering by
-- a guess (ConsumeItemFilter's does the same); its fitting comes from the dump. The building's payloads come
-- through build:getPayloads(), as ConsumePayloads' do.
local Consume = require("./Consume")
local MultiReqImage = require("../../ui/MultiReqImage") :: any
local ReqImage = require("../../ui/ReqImage") :: any
local Seq = require("../../arc/struct/Seq")
local Stat = require("../meta/Stat")
local StatValues = require("../meta/StatValues")
local Vars = require("../../Vars")

local ConsumePayloadFilter = setmetatable({}, Consume)
ConsumePayloadFilter.__index = ConsumePayloadFilter

export type ConsumePayloadFilter = any

local function none(_content: any): boolean
	return false
end

-- new(filter) caches the fitting contents; new() is the form the content dump's instances take before their
-- fields are set, its filter passing nothing and fitting nothing.
function ConsumePayloadFilter.construct(self: ConsumePayloadFilter, filter: ((any) -> boolean)?)
	Consume.construct(self)
	self.filter = if filter ~= nil then filter else none
	--cache fitting blocks to prevent search over all blocks later
	self.fitting = if filter ~= nil
		then Vars.content:blocks():copy():as():addAll(Vars.content:units():as()):select(filter):toArray()
		else {}
end

function ConsumePayloadFilter.new(filter: ((any) -> boolean)?): ConsumePayloadFilter
	local self = setmetatable({}, ConsumePayloadFilter)
	ConsumePayloadFilter.construct(self, filter)
	return self
end

function ConsumePayloadFilter.efficiency(self: ConsumePayloadFilter, build: any): number
	local payloads = build:getPayloads()
	for _, block in self.fitting do
		if payloads:contains(block, 1) then
			return 1
		end
	end
	return 0
end

function ConsumePayloadFilter.trigger(self: ConsumePayloadFilter, build: any)
	local payloads = build:getPayloads()
	for _, block in self.fitting do
		if payloads:contains(block, 1) then
			payloads:remove(block)
			return
		end
	end
end

function ConsumePayloadFilter.display(self: ConsumePayloadFilter, stats: any)
	stats:add(if self.booster then Stat.booster else Stat.input, StatValues.content(Seq.new(self.fitting)))
end

function ConsumePayloadFilter.build(self: ConsumePayloadFilter, build: any, table_: any)
	local inv = build:getPayloads()

	local image = MultiReqImage.new()

	Vars.content:blocks():each(function(i: any): boolean
		return self.filter(i) and i:unlockedNow()
	end, function(block: any)
		image:add(ReqImage.new(StatValues.stack(block, 1), function(): boolean
			return inv:contains(block, 1)
		end))
	end)

	table_:add(image):size(8 * 4)
end

function ConsumePayloadFilter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumePayloadFilter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumePayloadFilter
