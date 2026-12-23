--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/PrebuildAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Call, not yet ported.

-- A builder that mines the items a team's planned base needs, and builds it. Upstream says it isn't functional yet.
local AIController = require("../../entities/units/AIController")
local Build = require("../../world/Build")
local BuildPlan = require("../../entities/units/BuildPlan")
local Category = require("../../type/Category")
local ConstructBlock = require("../../world/blocks/ConstructBlock")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local Seq = require("../../arc/struct/Seq")
local Structs = require("../../arc/util/Structs")
local Vars = require("../../Vars")

local Call = Pending.module("Call")

local f32 = Num.f32
local timerTarget, timerTarget3 = AIController.timerTarget, AIController.timerTarget3
local tilesize = Vars.tilesize

-- By category; the ones Java's float[] leaves at 0 aren't here.
local priorities: { [any]: number } = {
	[Category.production] = 11,
	[Category.distribution] = 10,
	[Category.liquid] = 9,
	[Category.crafting] = 8,
}

local function priority(plan: any): number
	return priorities[plan.block.category] or 0
end

local tmpCopy = Seq.new()

local PrebuildAI = setmetatable({}, AIController)
PrebuildAI.__index = PrebuildAI

function PrebuildAI.construct(self: any)
	AIController.construct(self)
	self.lastPlan = nil
	self.collectBlock = nil

	self.collectingItems = false
	self.mining = false
	self.lastTargetItem = nil
	self.ore = nil
end

function PrebuildAI.new(): any
	local self = setmetatable({}, PrebuildAI)
	PrebuildAI.construct(self)
	return self
end

function PrebuildAI.instanceOf(x: any): boolean
	return AIController.isA(x, PrebuildAI)
end

function PrebuildAI.sortPlans(plans: any)
	local copy = Seq.withIterable(plans)

	copy:sort(Structs.comps(
		Structs.comparingFloat(priority),
		Structs.comparingFloat(function(plan: any): number
			return plan.block.buildTime
		end)
	))

	plans:clear()

	for _, plan in copy do
		plans:addFirst(plan)
	end
end

local function canBuild(self: any, core: any, block: any): boolean
	local rules = Vars.state.rules
	return rules.infiniteResources
		or self.unit.team:rules().infiniteResources
		or core.items:has(block.requirements, rules.buildCostMultiplier)
end

local function findNextPlan(self: any): any?
	local unit = self.unit
	local data = unit.team:data()
	local core = unit:core()
	if data.buildingTree == nil or core == nil then
		return nil
	end
	local plans = data.plans

	tmpCopy:clear()
	tmpCopy:addAll(plans)

	local min = tmpCopy:minFloatf(function(plan: any): boolean
		local block = plan.block
		if
			not (
				canBuild(self, core, block)
				or not Structs.containsBoolf(block.requirements, function(it: any): boolean
					return not Vars.indexer:hasOre(it.item)
				end)
			)
		then
			return false
		end
		if block.category == Category.production then
			return true
		end
		local size = block.size * tilesize + 1
		return data.buildingTree:any(
			f32(f32(plan.x * tilesize + block.offset) - size / 2),
			f32(f32(plan.y * tilesize + block.offset) - size / 2),
			size,
			size
		)
	end, function(plan: any): number
		return f32(unit:dst(plan.x * tilesize, plan.y * tilesize) - priority(plan) * 200)
	end)

	if min ~= nil then
		return min
	end

	return plans:first()
end

function PrebuildAI.updateMovement(self: any)
	local unit, target = self.unit, self.targetField

	if target ~= nil and self:shouldShoot() then
		unit:lookAt(target)
	elseif not unit.type.flying then
		unit:lookAt(unit:prefRotation())
	end

	unit.updateBuilding = not self.collectingItems

	local moving = false

	if self.collectingItems then
		self:doMining()
	elseif unit:buildPlan() ~= nil then
		-- approach plan if building
		local req = unit:buildPlan()

		local lastPlan = self.lastPlan
		local valid = not (lastPlan ~= nil and lastPlan.removed)
			and (
				(
					req:tile() ~= nil
					and AIController.isBuild(req:tile().build, ConstructBlock, "ConstructBuild")
					and req:tile().build.current == req.block
				)
				or if req.breaking
					then Build.validBreak(unit.team, req.x, req.y)
					else Build.validPlace(req.block, unit.team, req.x, req.y, req.rotation)
			)

		if valid then
			local range = Num.min(f32(unit.type.buildRange - 20), 100)
			-- move toward the plan
			self:moveTo(req:tile(), f32(range - 10), 20)
			moving = not unit:within(req:tile(), range)
		else
			-- discard invalid plan
			unit.plans:removeFirst()
			self.lastPlan = nil
		end
	else
		-- find new plan
		if not unit.team:data().plans:isEmpty() and self.timer:get(timerTarget3, 2) then
			local plan = findNextPlan(self)

			if plan ~= nil and Build.validPlace(plan.block, unit.team, plan.x, plan.y, plan.rotation) then -- it's valid
				if not canBuild(self, unit:core(), plan.block) then
					self.collectingItems = true
					self.collectBlock = plan.block
					self.lastTargetItem = nil
					self.ore = nil
					self.timer:reset(timerTarget, 0)
				end
				self.lastPlan = plan
				unit:addBuild(BuildPlan.new(plan.x, plan.y, plan.rotation, plan.block, plan.config))
			end
		end
	end

	if not unit.type.flying then
		unit:updateBoosting(
			unit.type.boostWhenBuilding
				or moving
				or unit:floorOn().isDuct
				or unit:floorOn().damageTaken > 0
				or unit:floorOn():isDeep()
		)
	end
end

function PrebuildAI.doMining(self: any)
	local unit = self.unit
	local type = unit.type
	local collectBlock = self.collectBlock
	local core = unit:closestCore()

	if not unit:canMine() or core == nil or collectBlock == nil then
		return
	end

	if not unit:validMine(unit.mineTile) then
		unit.mineTile = nil
	end

	if self.mining then
		local targetStack = Structs.find(collectBlock.requirements, function(i: any): boolean
			return not core.items:has(i.item, Mathf.ceil(f32(Vars.state.rules.buildCostMultiplier * i.amount)))
		end)
		local targetItem = if targetStack == nil then nil else targetStack.item

		if targetItem ~= nil then
			self.lastTargetItem = targetItem
		else
			targetItem = self.lastTargetItem
			-- hacky way to check if the unit just deposited something
			if not unit:hasItem() and canBuild(self, core, collectBlock) then
				self.collectingItems = false
				return
			end
		end

		-- core full of the target item, do nothing
		if targetItem ~= nil and core:acceptStack(targetItem, 1, unit) == 0 then
			unit:clearItem()
			unit.mineTile = nil
			return
		end

		-- if inventory is full, drop it off.
		if targetItem == nil or unit.stack.amount >= type.itemCapacity or not unit:acceptsItem(targetItem) then
			self.mining = false
		else
			if self.timer:get(timerTarget3, 60) then
				self.ore = nil
				if type.mineFloor then
					self.ore = Vars.indexer:findClosestOre(unit, targetItem)
				end
				if self.ore == nil and type.mineWalls then
					self.ore = Vars.indexer:findClosestWallOre(unit, targetItem)
				end
			end

			local ore = self.ore
			if ore ~= nil then
				self:moveTo(ore, type.mineRange / 2, 20)

				if unit:within(ore, type.mineRange) and unit:validMine(ore) then
					unit.mineTile = ore
				end
			end
		end
	else
		unit.mineTile = nil

		if unit.stack.amount == 0 then
			self.mining = true

			if canBuild(self, core, collectBlock) then
				self.collectingItems = false
			end
			return
		end

		if unit:within(core, type.range) then
			if core:acceptStack(unit.stack.item, unit.stack.amount, unit) > 0 then
				Call.transferItemTo(unit, unit.stack.item, unit.stack.amount, unit.x, unit.y, core)
			end

			unit:clearItem()
			self.mining = true

			if canBuild(self, core, collectBlock) then
				self.collectingItems = false
			end
		end

		self:circle(core, f32(type.range / f32(1.8)))
	end
end

return PrebuildAI
