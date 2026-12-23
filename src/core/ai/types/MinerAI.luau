--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/MinerAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Call, not yet ported.

-- A unit that mines: it brings the core the item it has least of, or the one its commander's stances ask for.
local AIController = require("../../entities/units/AIController")
local CommandAI = require("./CommandAI")
local ItemUnitStance = require("../ItemUnitStance")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local UnitStance = require("../UnitStance")
local Vars = require("../../Vars")

local Call = Pending.module("Call")

local f32 = Num.f32
local timerTarget2, timerTarget3 = AIController.timerTarget2, AIController.timerTarget3

local MinerAI = setmetatable({}, AIController)
MinerAI.__index = MinerAI

function MinerAI.construct(self: any)
	AIController.construct(self)
	self.mining = true
	self.targetItem = nil
	self.ore = nil
end

function MinerAI.new(): any
	local self = setmetatable({}, MinerAI)
	MinerAI.construct(self)
	return self
end

function MinerAI.instanceOf(x: any): boolean
	return AIController.isA(x, MinerAI)
end

function MinerAI.stanceChanged(self: any)
	if self.targetItem == nil then
		return
	end
	local ai = self.unit:controller()
	if
		CommandAI.instanceOf(ai)
		and not ai:hasStance(UnitStance.mineAuto)
		and not ai:hasStance(ItemUnitStance.getByItem(self.targetItem))
	then
		self.mining = false
		self.targetItem = nil
	end
end

function MinerAI.updateMovement(self: any)
	local unit = self.unit
	local type = unit.type
	local core = unit:closestCore()

	if not unit:canMine() or core == nil then
		return
	end

	if not unit:validMine(unit.mineTile) then
		unit.mineTile = nil
	end

	local controller = unit:controller()
	local ai = if CommandAI.instanceOf(controller) then controller else nil
	local indexer = Vars.indexer

	if self.mining then
		if self.timer:get(timerTarget2, 60 * 4) or self.targetItem == nil then
			local function minable(i: any): boolean
				return ((type.mineFloor and indexer:hasOre(i)) or (type.mineWalls and indexer:hasWallOre(i)))
					and unit:canMine(i)
			end
			local function amount(i: any): number
				return core.items:get(i)
			end
			if ai ~= nil and not ai:hasStance(UnitStance.mineAuto) then
				self.targetItem = Vars.content:items():minFloatf(function(i: any): boolean
					return minable(i) and ai:hasStance(ItemUnitStance.getByItem(i))
				end, amount)
			else
				self.targetItem = type.mineItems:minFloatf(minable, amount)
			end
		end

		local targetItem = self.targetItem

		-- core full of the target item, do nothing
		if targetItem ~= nil and core:acceptStack(targetItem, 1, unit) == 0 then
			unit:clearItem()
			unit.mineTile = nil
			return
		end

		-- if inventory is full, drop it off.
		if unit.stack.amount >= type.itemCapacity or (targetItem ~= nil and not unit:acceptsItem(targetItem)) then
			self.mining = false
		else
			if self.timer:get(timerTarget3, 60) and targetItem ~= nil then
				self.ore = nil
				if type.mineFloor then
					self.ore = indexer:findClosestOre(core.x, core.y, targetItem)
				end
				if self.ore == nil and type.mineWalls then
					self.ore = indexer:findClosestWallOre(core.x, core.y, targetItem)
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
			return
		end

		if unit:within(core, type.range) then
			if core:acceptStack(unit.stack.item, unit.stack.amount, unit) > 0 then
				Call.transferItemTo(unit, unit.stack.item, unit.stack.amount, unit.x, unit.y, core)
			end

			unit:clearItem()
			self.mining = true
		end

		self:circle(core, f32(type.range / f32(1.8)))
	end

	if not type.flying then
		unit:updateBoosting(
			type.boostWhenMining or unit:floorOn().isDuct or unit:floorOn().damageTaken > 0 or unit:floorOn():isDeep()
		)
	end
end

return MinerAI
