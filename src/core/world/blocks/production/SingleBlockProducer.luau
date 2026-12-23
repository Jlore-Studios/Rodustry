--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/SingleBlockProducer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the building waits for BlockProducer's.

-- A BlockProducer with its one recipe set in the content definition: the
-- result block, the router until one is named.
--
-- The router is read as the construct runs, so a producer made before the
-- content loads holds nil, as Java's reads the unset static then (so does
-- a PayloadStack's item).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: SingleBlockProducerBuild is defined once BlockProducer has its
--     BlockProducerBuild, the payloads lane's.
local BlockProducer: any = require("../payloads/BlockProducer")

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

-- Java's SingleBlockProducer.SingleBlockProducerBuild. Its superclass, BlockProducer.BlockProducerBuild, is the
-- payloads lane's: until it is ported there is no building here either, and Block errors that it isn't.
if BlockProducer.BlockProducerBuild ~= nil then
	local BlockProducerBuild = BlockProducer.BlockProducerBuild
	local SingleBlockProducerBuild: any = setmetatable({}, BlockProducerBuild)
	SingleBlockProducerBuild.__index = SingleBlockProducerBuild
	SingleBlockProducer.SingleBlockProducerBuild = SingleBlockProducerBuild
	SingleBlockProducer.buildClass = SingleBlockProducerBuild

	function SingleBlockProducerBuild.construct(self: any, block: any)
		BlockProducerBuild.construct(self, block)
	end

	function SingleBlockProducerBuild.recipe(self: any): any?
		return self.block.result
	end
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
