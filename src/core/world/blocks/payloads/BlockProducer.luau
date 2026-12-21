--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/BlockProducer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the recipe consumer and the progress bar slot; no building or drawing.

-- Generic building that produces other buildings: it eats the recipe block's
-- requirements (the ConsumeItemDynamic the constructor installs, scaled by
-- the build cost multiplier and cached per recipe) and slides the finished
-- block out as a payload.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BlockProducerBuild, upstream's inner class (and its
--     abstract recipe, which the consumer above calls), comes with the
--     buildings. The consumer is live over anything with its recipe().
--   - Rendering: drawPlanRegion. UI: the progress bar is stored by
--     Block's addBar, its contents error, as every bar's do.
local ConsumeItemDynamic = require("../../consumers/ConsumeItemDynamic")
local ItemStack = require("../../../type/ItemStack")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local ObjectMap = require("../../../arc/struct/ObjectMap")
local PayloadBlock = require("./PayloadBlock")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BlockProducer = setmetatable({}, PayloadBlock)
BlockProducer.__index = BlockProducer

export type BlockProducer = any

local function notPorted(what: string): never
	error(`BlockProducer: not yet ported ({what})`, 3)
end

function BlockProducer.construct(self: BlockProducer, name: string)
	PayloadBlock.construct(self, name)
	self.buildSpeed = f32(0.4)

	self.size = 3
	self.update = true
	self.outputsPayload = true
	self.hasItems = true
	self.solid = true
	self.hasPower = true
	self.acceptsUnitPayloads = false
	self.rotate = true
	self.regionRotated1 = 1

	local stacks = ObjectMap.new()

	self:consume(ConsumeItemDynamic.new(function(e: any): { any }
		local block = e:recipe()

		if block ~= nil then
			local clone = stacks:getProv(block, function(): { any }
				return ItemStack.copyArray(block.requirements)
			end)
			if #clone ~= #block.requirements then
				clone = ItemStack.copyArray(block.requirements)
				stacks:put(block, clone)
			end
			for i = 1, #clone do
				clone[i].item = block.requirements[i].item
				clone[i].amount = Mathf.ceil(f32(block.requirements[i].amount * Vars.state.rules.buildCostMultiplier))
			end
			return clone
		else
			return ItemStack.empty
		end
	end))
end

function BlockProducer.new(name: string): BlockProducer
	local self = setmetatable({}, BlockProducer)
	BlockProducer.construct(self, name)
	return self
end

function BlockProducer.icons(self: BlockProducer): { any }
	return { self.region, self.outRegion, self.topRegion }
end

function BlockProducer.drawPlanRegion(_self: BlockProducer, _plan: any, _list: any)
	notPorted("rendering")
end

function BlockProducer.setBars(self: BlockProducer)
	PayloadBlock.setBars(self)

	self:addBar("progress", function(_entity: any): any
		return notPorted("UI")
	end)
end

-- Whether x is a BlockProducer: its class, or a superclass of its class, is BlockProducer.
function BlockProducer.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BlockProducer then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BlockProducer
