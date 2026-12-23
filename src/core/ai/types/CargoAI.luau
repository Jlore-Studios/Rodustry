--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/CargoAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Call, not yet ported.

-- A cargo loader's unit: it carries the loader's items to the unload points that ask for them.
local AIController = require("../../entities/units/AIController")
local BlockFlag = require("../../world/meta/BlockFlag")
local EntityProcess = require("../../entities/EntityProcess")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local Seq = require("../../arc/struct/Seq")
local Structs = require("../../arc/util/Structs")
local Vars = require("../../Vars")

local Call = Pending.module("Call")

local f32, imod = Num.f32, Num.imod
local timerTarget2 = AIController.timerTarget2

local CargoAI = setmetatable({}, AIController)
CargoAI.__index = CargoAI

local orderedItems = Seq.new()
local targets = Seq.new()

CargoAI.emptyWaitTime = 60 * 2
CargoAI.dropSpacing = 60 * 1.5
CargoAI.transferRange = 20
CargoAI.moveRange = 6
CargoAI.moveSmoothing = 20

function CargoAI.construct(self: any)
	AIController.construct(self)
	self.unloadTarget = nil
	self.itemTarget = nil
	self.noDestTimer = 0
	self.targetIndex = 0
end

function CargoAI.new(): any
	local self = setmetatable({}, CargoAI)
	CargoAI.construct(self)
	return self
end

function CargoAI.instanceOf(x: any): boolean
	return AIController.isA(x, CargoAI)
end

function CargoAI.updateMovement(self: any)
	local unit = self.unit
	if not EntityProcess.is(unit, "BuildingTetherComp") or unit.building == nil then
		return
	end

	local build = unit.building

	if build.items == nil then
		return
	end

	-- empty, approach the loader, even if there's nothing to pick up (units hanging around doing nothing looks bad)
	if not unit:hasItem() then
		self:moveTo(build, CargoAI.moveRange, CargoAI.moveSmoothing)

		-- check if ready to pick up
		if build.items:any() and unit:within(build, CargoAI.transferRange) then
			if self:retarget() then
				self:findAnyTarget(build)

				-- target has been found, grab items and go
				if self.unloadTarget ~= nil then
					Call.takeItems(
						build,
						self.itemTarget,
						math.min(unit.type.itemCapacity, build.items:get(self.itemTarget)),
						unit
					)
				end
			end
		end
	else -- the unit has an item, deposit it somewhere.
		-- there may be no current target, try to find one
		if self.unloadTarget == nil then
			if self:retarget() then
				self:findDropTarget(unit:item(), 0, nil)

				-- if there is not even a single place to unload, dump items.
				if self.unloadTarget == nil then
					unit:clearItem()
				end
			end
		else
			local unloadTarget = self.unloadTarget
			-- what if some prankster reconfigures or picks up the target while the unit is moving? we can't have that!
			if unloadTarget.item ~= self.itemTarget or unloadTarget:isPayload() then
				self.unloadTarget = nil
				return
			end

			self:moveTo(unloadTarget, CargoAI.moveRange, CargoAI.moveSmoothing)

			-- deposit in bursts, unloading can take a while
			if
				unit:within(unloadTarget, CargoAI.transferRange) and self.timer:get(timerTarget2, CargoAI.dropSpacing)
			then
				local max = unloadTarget:acceptStack(unit:item(), unit.stack.amount, unit)

				-- deposit items when it's possible
				if max > 0 then
					Call.transferItemTo(unit, unit:item(), max, unit.x, unit.y, unloadTarget)
				end

				-- keep the target for at most emptyWaitTime, then we try change if other need.
				local tryNext = not unit:hasItem()
				if not tryNext then
					self.noDestTimer = f32(self.noDestTimer + CargoAI.dropSpacing)
					tryNext = self.noDestTimer >= CargoAI.emptyWaitTime
				end
				if tryNext then
					-- oh no, it's out of space - wait for a while, and if nothing changes, try the next destination

					-- next targeting attempt will try the next destination point
					self.targetIndex = self:findDropTarget(unit:item(), self.targetIndex, unloadTarget)
					self.noDestTimer = 0

					-- nothing found at all, clear item
					if self.unloadTarget == nil then
						unit:clearItem()
					end
				end
			end
		end
	end
end

-- Finds a target for the unit's current item.
function CargoAI.findDropTarget(self: any, item: any, offset: number, _ignore: any?): number
	self.unloadTarget = nil
	self.itemTarget = item

	targets:selectFrom(
		Vars.indexer:getFlagged(self.unit.team, BlockFlag.unitCargoUnloadPoint),
		function(u: any): boolean
			return u.item == item
		end
	)

	if targets:isEmpty() then
		return 0
	end

	-- Search from offset + 1
	for i = 0, targets.size - 1 do
		local index = imod(i + offset + 1, targets.size)
		local target = targets:get(index)

		if not target.stale then
			self.unloadTarget = target
			targets:clear()
			return index
		end
	end

	-- a stale target is better than nothing
	self.unloadTarget = targets:get(0)
	targets:clear()
	return 0
end

function CargoAI.findAnyTarget(self: any, build: any)
	self.unloadTarget = nil
	self.itemTarget = nil

	local baseTargets = Vars.indexer:getFlagged(self.unit.team, BlockFlag.unitCargoUnloadPoint)

	if baseTargets:isEmpty() then
		return
	end

	orderedItems:clear()
	for _, item in Vars.content:items() do
		if build.items:get(item) > 0 then
			orderedItems:add(item)
		end
	end

	-- sort by most items in descending order, and try each one.
	orderedItems:sortFloatf(function(i: any): number
		return -build.items:get(i)
	end)

	local lastStale = nil

	for _, item in orderedItems do
		targets:selectFrom(baseTargets, function(u: any): boolean
			return u.item == item
		end)

		if targets.size > 0 then
			self.itemTarget = item
		end

		for i = 0, targets.size - 1 do
			local target = targets:get(imod(i + self.targetIndex, targets.size))

			lastStale = target

			if not target.stale then
				self.unloadTarget = target
				break
			end
		end
		if self.unloadTarget ~= nil then
			break
		end
	end

	-- if the only thing that was found was a "stale" target, at least try that...
	if self.unloadTarget == nil and lastStale ~= nil then
		self.unloadTarget = lastStale
	end

	targets:clear()
end

-- unused, might change later
function CargoAI.sortTargets(self: any, points: any)
	-- find sort by "most desirable" first
	local unit = self.unit
	points:sort(Structs.comps(
		Structs.comparingInt(function(b: any): number
			return b.items:total()
		end),
		Structs.comparingFloat(function(b: any): number
			return b:dst2(unit)
		end)
	))
end

return CargoAI
