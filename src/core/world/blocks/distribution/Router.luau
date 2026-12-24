--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Router.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but the language, and that one that is empty or blocked rests (Idle.luau).

-- One item in, one item out to a neighbour in turn, at most one held and one every
-- speed ticks at full rate. Its building carries a proxy unit a player can aim
-- (upstream's ControlBlock, beside this module's own).
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Blocks = require("../../../content/Blocks")
local Building: any = require("../../../entities/Building")
local ControlBlock = require("../ControlBlock")
local Mathf = require("../../../arc/math/Mathf")
local Idle = require("../../../entities/Idle")
local Num = require("../../../java/Num")
local UnitTypes = require("../../../content/UnitTypes")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Router = setmetatable({}, Block)
Router.__index = Router

export type Router = any

function Router.construct(self: Router, name: string)
	Block.construct(self, name)
	self.speed = f32(8)

	self.solid = false
	self.underBullets = true
	self.update = true
	self.hasItems = true
	self.itemCapacity = 1
	self.group = BlockGroup.transportation
	self.unloadable = false
	self.noUpdateDisabled = true
	self.drawCached = true
	self.drawDynamic = false
end

function Router.new(name: string): Router
	local self = setmetatable({}, Router)
	Router.construct(self, name)
	return self
end

-- Java's Router.RouterBuild, a ControlBlock.
local RouterBuild = setmetatable({}, Building)
RouterBuild.__index = RouterBuild
RouterBuild[ControlBlock] = true
Router.RouterBuild = RouterBuild
Router.buildClass = RouterBuild

function RouterBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.cycles = table.create(Vars.content:items().size, 0)
	self.lastItem = nil
	self.lastInput = nil
	self.time = 0
	-- The unit field: unit() is the method.
	self.unitField = nil
end

function RouterBuild.unit(self: any): any
	if self.unitField == nil then
		self.unitField = UnitTypes.block:create(self.team)
		self.unitField:setTile(self)
		Idle.wake(self)
	end
	return self.unitField
end

RouterBuild.isControlled = ControlBlock.isControlled

function RouterBuild.canControl(self: any): boolean
	return self.block.size == 1
end

function RouterBuild.shouldAutoTarget(_self: any): boolean
	return false
end

function RouterBuild.updateTile(self: any)
	if self.lastItem == nil and self.items:any() then
		self.lastItem = self.items:first()
	end

	if self.lastItem ~= nil then
		self.time = f32(self.time + f32(f32(1 / self.block.speed) * self:delta()))
		local target = self:getTileTarget(self.lastItem, self.lastInput, false)

		if
			target ~= nil
			and (self.time >= 1 or not (Router.instanceOf(target.block) or target.block.instantTransfer))
		then
			self:getTileTarget(self.lastItem, self.lastInput, true)
			target:handleItem(self, self.lastItem)
			self.items:remove(self.lastItem, 1)
			self.lastItem = nil
		end
	end
end

-- One rests that is empty, or whose item nobody takes (Idle.luau). Not one with a unit, of which getTileTarget says how it is.
function RouterBuild.idleFor(self: any): (number, number?, boolean?)
	if getmetatable(self).updateTile ~= RouterBuild.updateTile or not self.enabled or self.unitField ~= nil then
		return 0
	end
	local item, from, proximity = self.lastItem, self.lastInput, self.proximity
	if item == nil then
		return if self.items.totalField == 0 then Idle.steady(self) else 0, nil, true
	end
	for i = 1, proximity.size do
		local other = proximity.items[i]
		if other.tile == from and from:block() == Blocks.overflowGate then
			continue
		end
		if other:acceptItem(self, item) or not Idle.watchAccept(other, self, self) then
			return 0
		end
	end
	return Idle.steady(self), nil, true
end

function RouterBuild.catchUp(self: any, idle: any, from: number, to: number)
	if self.lastItem == nil then
		return
	end
	local step, scale, waited = f32(1 / self.block.speed), self.timeScale, self.time
	local deltas, kept = idle.deltas, Idle.KEPT
	for pass = from + 1, to do
		waited = f32(waited + f32(step * f32(deltas[pass % kept + 1] * scale)))
	end
	self.time = waited
end

function RouterBuild.acceptStack(_self: any, _item: any, _amount: number, _source: any): number
	return 0
end

function RouterBuild.acceptItem(self: any, source: any, _item: any): boolean
	return self.team == source.team and self.lastItem == nil and self.items:total() == 0
end
-- lastItem goes with the item that it was.
Idle.accepting(RouterBuild, Idle.byItems)

function RouterBuild.handleItem(self: any, source: any, item: any)
	self.items:add(item, 1)
	self.lastItem = item
	self.time = 0
	self.lastInput = source.tile
end

function RouterBuild.removeStack(self: any, item: any, amount: number): number
	local result = Building.removeStack(self, item, amount)
	if result ~= 0 and item == self.lastItem then
		self.lastItem = nil
	end
	return result
end

function RouterBuild.getTileTarget(self: any, item: any, from: any, set: boolean): any?
	local unit = self.unitField
	if unit ~= nil and self:isControlled() then
		unit.health = self.health
		unit.ammo = if self.items:total() > 0 then 1 else 0
		unit.team = self.team
		unit:set(self.x, self.y)

		local angle = Mathf.modInt(Num.toInt(f32(f32(self:angleTo(unit.aimX, unit.aimY) + 45) / 90)), 4)

		if unit.isShooting then
			local other = self:nearby(angle)
			if other ~= nil and other:acceptItem(self, item) then
				return other
			end
		end

		return nil
	end

	--keep track of target offsets per-item to fix https://github.com/Anuken/Mindustry/issues/12471
	local id = item.id
	local counter = self.cycles[id + 1]
	local proximity = self.proximity
	for i = 0, proximity.size - 1 do
		local other = proximity:get((i + counter) % proximity.size)
		if set then
			self.cycles[id + 1] = Num.int8((self.cycles[id + 1] + 1) % proximity.size)
		end
		if other.tile == from and from:block() == Blocks.overflowGate then
			continue
		end
		if other:acceptItem(self, item) then
			return other
		end
	end
	return nil
end

-- Whether x is a Router: its class, or a superclass of its class, is Router.
function Router.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Router then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Router
