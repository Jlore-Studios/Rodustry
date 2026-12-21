--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/SingleBlockProducer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; no building.

-- A BlockProducer with its one recipe set in the content definition: the
-- result block, the router until one is named.
--
-- The router is read as the construct runs, so a producer made before the
-- content loads holds nil, as Java's reads the unset static then (so does
-- a PayloadStack's item).
--
-- Partial (port/status.json): the building, SingleBlockProducerBuild,
-- upstream's inner class (its recipe() is result), comes with the
-- buildings.
local BlockProducer = require("../payloads/BlockProducer")

local SingleBlockProducer = setmetatable({}, BlockProducer)
SingleBlockProducer.__index = SingleBlockProducer

export type SingleBlockProducer = any

function SingleBlockProducer.construct(self: SingleBlockProducer, name: string)
	BlockProducer.construct(self, name)
	-- Blocks, on first use: it loads the content pipeline.
	self.result = (require :: any)("../../../content/Blocks").router
end

function SingleBlockProducer.new(name: string): SingleBlockProducer
	local self = setmetatable({}, SingleBlockProducer)
	SingleBlockProducer.construct(self, name)
	return self
end

-- Whether x is a SingleBlockProducer: its class, or a superclass of its class, is SingleBlockProducer.
function SingleBlockProducer.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SingleBlockProducer then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SingleBlockProducer
