--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitCargoUnloadPoint.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the UI.

-- The drop a cargo drone flies to: cargo units bring it its configured
-- item until it sits full for staleTimeDuration, when it stops being
-- flown to.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's assignments to the building's
-- item, live on anything holding that field, as Sorter's are.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - UI: buildConfiguration.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local EnumSet = require("../../../arc/struct/EnumSet")
local Item = require("../../../type/Item")
local Num = require("../../../java/Num")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local f32 = Num.f32

local UnitCargoUnloadPoint = setmetatable({}, Block)
UnitCargoUnloadPoint.__index = UnitCargoUnloadPoint

export type UnitCargoUnloadPoint = any

local function notPorted(what: string): never
	error(`UnitCargoUnloadPoint: not yet ported ({what})`, 3)
end

function UnitCargoUnloadPoint.construct(self: UnitCargoUnloadPoint, name: string)
	Block.construct(self, name)
	-- If a block is full for this amount of time, it will not be flown to anymore.
	self.staleTimeDuration = f32(60 * 6)
	self.topRegion = nil

	self.update = true
	self.solid = true
	self.hasItems = true
	self.configurable = true
	self.saveConfig = true
	self.clearOnDoubleTap = true
	self.flags = EnumSet.of(BlockFlag.unitCargoUnloadPoint)

	self:config(Item, function(build: any, item: any)
		build.item = item
	end)
	self:configClear(function(build: any)
		build.item = nil
	end)
end

function UnitCargoUnloadPoint.new(name: string): UnitCargoUnloadPoint
	local self = setmetatable({}, UnitCargoUnloadPoint)
	UnitCargoUnloadPoint.construct(self, name)
	return self
end

local UnitCargoUnloadPointBuild = setmetatable({}, Building)
UnitCargoUnloadPointBuild.__index = UnitCargoUnloadPointBuild
UnitCargoUnloadPoint.UnitCargoUnloadPointBuild = UnitCargoUnloadPointBuild
UnitCargoUnloadPoint.buildClass = UnitCargoUnloadPointBuild

export type UnitCargoUnloadPointBuild = any

function UnitCargoUnloadPointBuild.construct(self: UnitCargoUnloadPointBuild, block: any)
	Building.construct(self, block)
	self.item = nil
	self.staleTimer = 0
	self.stale = false
end

function UnitCargoUnloadPointBuild.draw(self: UnitCargoUnloadPointBuild)
	(Building :: any).draw(self)

	if self.item ~= nil then
		Draw.color(self.item.color)
		Draw.rect(self.block.topRegion, self.x, self.y)
		Draw.color()
	end
end

function UnitCargoUnloadPointBuild.drawSelect(self: UnitCargoUnloadPointBuild)
	(Building :: any).drawSelect(self)
	self:drawItemSelection(self.item)
end

function UnitCargoUnloadPointBuild.updateTile(self: UnitCargoUnloadPointBuild)
	Building.updateTile(self)
	local block = self.block

	if self.items:total() < block.itemCapacity then
		self.staleTimer = 0
		self.stale = false
	end

	if self:dumpAccumulate() then
		self.staleTimer = 0
		self.stale = false
	elseif self.items:total() >= block.itemCapacity then
		self.staleTimer = f32(self.staleTimer + Time.delta)
		if self.staleTimer >= block.staleTimeDuration then
			self.stale = true
		end
	end
end

function UnitCargoUnloadPointBuild.acceptStack(
	self: UnitCargoUnloadPointBuild,
	_item: any,
	amount: number,
	_source: any
): number
	return math.min(self.block.itemCapacity - self.items:total(), amount)
end

function UnitCargoUnloadPointBuild.buildConfiguration(_self: UnitCargoUnloadPointBuild, _table: any)
	notPorted("UI")
end

function UnitCargoUnloadPointBuild.config(self: UnitCargoUnloadPointBuild): any?
	return self.item
end

function UnitCargoUnloadPointBuild.write(self: UnitCargoUnloadPointBuild, write: any)
	Building.write(self, write)
	write:s(if self.item == nil then -1 else self.item.id)
	write:bool(self.stale)
end

function UnitCargoUnloadPointBuild.read(self: UnitCargoUnloadPointBuild, read: any, revision: number)
	Building.read(self, read, revision)
	self.item = Vars.content:item(read:s())
	self.stale = read:bool()
end

-- Whether x is a UnitCargoUnloadPoint: its class, or a superclass of its class, is UnitCargoUnloadPoint.
function UnitCargoUnloadPoint.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitCargoUnloadPoint then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitCargoUnloadPoint
