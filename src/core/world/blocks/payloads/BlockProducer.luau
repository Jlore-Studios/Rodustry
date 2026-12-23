--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/BlockProducer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field progress is progressField.

-- Generic building that produces other buildings: it eats the recipe block's
-- requirements (the ConsumeItemDynamic the constructor installs, scaled by
-- the build cost multiplier and cached per recipe) and slides the finished
-- block out as a payload.
local Bar = require("../../../ui/Bar")
local BuildPayload = require("./BuildPayload")
local ConsumeItemDynamic = require("../../consumers/ConsumeItemDynamic")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local ItemStack = require("../../../type/ItemStack")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local ObjectMap = require("../../../arc/struct/ObjectMap")
local Pal = require("../../../graphics/Pal")
local PayloadBlock = require("./PayloadBlock")
local Shaders = require("../../../graphics/Shaders")
local Strings = require("../../../arc/util/Strings")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BlockProducer = setmetatable({}, PayloadBlock)
BlockProducer.__index = BlockProducer

export type BlockProducer = any

-- What a recipe takes: Java's lambda in the constructor, with its cache of each recipe's stacks.
local function requirements(): (any) -> { any }
	local stacks = ObjectMap.new()

	return function(e: any): { any }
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
	end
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

	self:consume(ConsumeItemDynamic.new(requirements()))
end

function BlockProducer.new(name: string): BlockProducer
	local self = setmetatable({}, BlockProducer)
	BlockProducer.construct(self, name)
	return self
end

function BlockProducer.init(self: BlockProducer)
	-- The content dump holds a marker for the constructor's lambda, so a loaded block's consumer gets it back.
	self.consumeBuilder:each(function(c: any)
		if type(c.items) == "table" and c.items["$lambda"] == "mindustry.world.blocks.payloads.BlockProducer" then
			c.items = requirements()
		end
	end)
	PayloadBlock.init(self)
end

function BlockProducer.icons(self: BlockProducer): { any }
	return { self.region, self.outRegion, self.topRegion }
end

function BlockProducer.drawPlanRegion(self: BlockProducer, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.outRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
end

function BlockProducer.setBars(self: BlockProducer)
	PayloadBlock.setBars(self)

	self:addBar("progress", function(e: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.progress", { Strings.autoFixed(f32(e:fraction() * 100), 0) })
		end, function(): any
			return Pal.ammo
		end, function(): number
			return e:fraction()
		end)
	end)
end

-- BlockProducerBuild: abstract over recipe(), the block it builds or nil. Its progress field shares Building's
-- progress() name, so it is progressField.
local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local BlockProducerBuild = setmetatable({}, PayloadBlockBuild)
BlockProducerBuild.__index = BlockProducerBuild
BlockProducer.BlockProducerBuild = BlockProducerBuild
BlockProducer.buildClass = BlockProducerBuild

export type BlockProducerBuild = any

function BlockProducerBuild.construct(self: BlockProducerBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.progressField = 0
	self.time = 0
	self.heat = 0
end

function BlockProducerBuild.fraction(self: BlockProducerBuild): number
	local recipe = self:recipe()
	return if recipe == nil then 0 else f32(self.progressField / recipe.buildTime)
end

function BlockProducerBuild.acceptItem(self: BlockProducerBuild, _source: any, item: any): boolean
	return self.items:get(item) < self:getMaximumAccepted(item)
end

function BlockProducerBuild.getMaximumAccepted(self: BlockProducerBuild, item: any): number
	local recipe = self:recipe()
	if recipe == nil then
		return 0
	end
	for _, stack in recipe.requirements do
		if stack.item == item then
			return stack.amount * 2
		end
	end
	return 0
end

function BlockProducerBuild.acceptPayload(_self: BlockProducerBuild, _source: any, _payload: any): boolean
	return false
end

function BlockProducerBuild.shouldConsume(self: BlockProducerBuild): boolean
	return PayloadBlockBuild.shouldConsume(self) and self:recipe() ~= nil and self.payload == nil
end

function BlockProducerBuild.updateTile(self: BlockProducerBuild)
	PayloadBlockBuild.updateTile(self)
	local recipe = self:recipe()
	local produce = recipe ~= nil and self.efficiency > 0 and self.payload == nil

	if produce then
		self.progressField = f32(self.progressField + f32(self.block.buildSpeed * self:edelta()))

		if self.progressField >= recipe.buildTime then
			self:consume()
			self.payload = BuildPayload.new(recipe, self.team)
			self.payload:block().placeEffect:at(self.x, self.y, f32(self.payload:size() / Vars.tilesize))
			self.payVector:setZero()
			self.progressField = math.fmod(self.progressField, 1)
		end
	end

	self.heat = Mathf.lerpDelta(self.heat, Mathf.num(produce), f32(0.15))
	self.time = f32(self.time + f32(self.heat * self:delta()))

	self:moveOutPayload()
end

function BlockProducerBuild.draw(self: BlockProducerBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)
	Draw.rect(block.outRegion, self.x, self.y, self:rotdeg())

	local recipe = self:recipe()
	if recipe ~= nil then
		local tilesize = Vars.tilesize
		Drawf.shadow(self.x, self.y, recipe.size * tilesize * 2, self.progressField / recipe.buildTime)
		Draw.draw(Layer.blockBuilding, function()
			Draw.color(Pal.accent)

			local shader = Shaders.blockbuild
			for _, region in recipe:getGeneratedIcons() do
				shader.region = region
				shader.time = self.time
				shader.progress = self.progressField / recipe.buildTime

				Draw.rect(region, self.x, self.y, if recipe.rotate then self:rotdeg() else 0)
				Draw.flush()
			end

			Draw.color()
		end)
		Draw.z(Layer.blockBuilding + 1)
		Draw.color(Pal.accent, self.heat)

		Lines.lineAngleCenter(
			self.x + Mathf.sin(self.time, 10, tilesize / 2 * recipe.size + 1),
			self.y,
			90,
			recipe.size * tilesize + 1
		)

		Draw.reset()
	end

	self:drawPayload()

	Draw.z(Layer.blockBuilding + 1.1)
	Draw.rect(block.topRegion, self.x, self.y)
end

function BlockProducerBuild.sense(self: BlockProducerBuild, sensor: any): number
	if sensor == LAccess.progress then
		return self.progressField
	end
	return PayloadBlockBuild.sense(self, sensor)
end

function BlockProducerBuild.write(self: BlockProducerBuild, write: any)
	PayloadBlockBuild.write(self, write)
	write:f(self.progressField)
end

function BlockProducerBuild.read(self: BlockProducerBuild, read: any, revision: number)
	PayloadBlockBuild.read(self, read, revision)
	self.progressField = read:f()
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
