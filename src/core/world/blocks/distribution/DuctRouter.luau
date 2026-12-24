--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DuctRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but the language, and that one that is empty or blocked rests (Idle.luau).

-- The ducts' sorter and router in one: unconfigured it sends what it takes to the
-- sides in turn; configured with an item, that item goes straight.
--
-- The translation: Item.class, the config key, is the Item module (Block's header),
-- and the handlers are upstream's assignments to the building's sortItem, live on
-- anything holding that field, as LightBlock's are.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DuctRest = require("./DuctRest")
local Edges = require("../../Edges")
local Env = require("../../meta/Env")
local Idle = require("../../../entities/Idle")
local Item = require("../../../type/Item")
local ItemSelection = require("../ItemSelection")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local scratch = buffer.create(4)
-- Num.f32, here so that the compiler puts it in place of its calls.
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

local DuctRouter = setmetatable({}, Block)
DuctRouter.__index = DuctRouter

export type DuctRouter = any

function DuctRouter.construct(self: DuctRouter, name: string)
	Block.construct(self, name)
	self.speed = f32(5)

	self.topRegion = nil

	self.group = BlockGroup.transportation
	self.update = true
	self.solid = false
	self.hasItems = true
	self.unloadable = false
	self.itemCapacity = 1
	self.noUpdateDisabled = true
	self.configurable = true
	self.saveConfig = true
	self.rotate = true
	self.clearOnDoubleTap = true
	self.underBullets = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
	self.drawCached = true
	self.drawDynamic = false

	self:config(Item, function(tile: any, item: any)
		tile.sortItem = item
	end)
	self:configClear(function(tile: any)
		tile.sortItem = nil
	end)
end

function DuctRouter.new(name: string): DuctRouter
	local self = setmetatable({}, DuctRouter)
	DuctRouter.construct(self, name)
	return self
end

function DuctRouter.setStats(self: DuctRouter)
	Block.setStats(self)

	self.stats:add(Stat.itemsMoved, f32(f32(60 / self.speed) * self.itemCapacity), StatUnit.itemsSecond)
end

function DuctRouter.icons(self: DuctRouter): { any }
	return { self.region, self.topRegion }
end

function DuctRouter.drawPlanRegion(self: DuctRouter, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
end

function DuctRouter.minimapColor(_self: DuctRouter, tile: any): number
	local build = tile.build
	return if build == nil or build.sortItem == nil then 0 else build.sortItem.color:rgba()
end

function DuctRouter.rotatedOutput(_self: DuctRouter, _x: number, _y: number, _destination: any?): boolean
	return false
end

-- Java's DuctRouter.DuctRouterBuild.
local DuctRouterBuild = setmetatable({}, Building)
DuctRouterBuild.__index = DuctRouterBuild
DuctRouter.DuctRouterBuild = DuctRouterBuild
DuctRouter.buildClass = DuctRouterBuild

function DuctRouterBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.sortItem = nil

	self.progressField = 0
	self.current = nil
end

function DuctRouterBuild.draw(self: any)
	local block, x, y = self.block, self.x, self.y
	Draw.rect(block.region, x, y)
	if self.sortItem ~= nil then
		Draw.color(self.sortItem.color)
		Draw.rect("center", x, y)
		Draw.color()
	else
		Draw.rect(block.topRegion, x, y, self:rotdeg())
	end
end

function DuctRouterBuild.drawSelect(self: any)
	Building.drawSelect(self)
	self:drawItemSelection(self.sortItem)
end

function DuctRouterBuild.updateTile(self: any)
	if self.current ~= nil then
		-- edelta() / speed * 2
		local speed = self.block.speed
		local moved = f32(f32(f32(self.efficiency * f32(Time.delta * self.timeScale)) / speed) * 2)
		self.progressField = f32(self.progressField + moved)
		if self.progressField >= f32(1 - f32(1 / speed)) then
			local target = self:target()
			if target ~= nil then
				target:handleItem(self, self.current)
				self.items:remove(self.current, 1)
				self.current = nil
				self.progressField = math.fmod(self.progressField, f32(1 - f32(1 / speed)))
			end
		end
	else
		self.progressField = 0
	end

	if self.current == nil and self.items:total() > 0 then
		self.current = self.items:first()
	end
end

function DuctRouterBuild.buildConfiguration(self: any, table: any)
	local block = self.block
	ItemSelection.buildTable(block, table, Vars.content:items(), function(): any
		return self.sortItem
	end, function(value: any)
		self:configure(value)
	end)
end

function DuctRouterBuild.configured(self: any, player: any, value: any)
	Building.configured(self, player, value)

	if not Vars.headless then
		self:recache()
		local renderer: any = Vars.renderer
		renderer.minimap:update(self.tile)
	end
end

function DuctRouterBuild.target(self: any): any?
	local current = self.current
	if current == nil then
		return nil
	end

	local dump = self.cdump
	local proximity = self.proximity

	for i = 0, proximity.size - 1 do
		local other = proximity:get((i + dump) % proximity.size)
		local rel = self:relativeTo(other)

		if
			not (self.sortItem ~= nil and (current == self.sortItem) ~= (rel == self.rotation))
			and rel ~= (self.rotation + 2) % 4
			and other.team == self.team
			and other:acceptItem(self, current)
		then
			self:incrementDump(proximity.size)
			return other
		end

		self:incrementDump(proximity.size)
	end

	return nil
end

-- Whether nobody takes its item. target() asks each of these, and leaves cdump where it was if none does.
local function stuck(self: any): boolean
	local current, proximity = self.current, self.proximity
	for i = 1, proximity.size do
		local other = proximity.items[i]
		local rel = self:relativeTo(other)
		if
			not (self.sortItem ~= nil and (current == self.sortItem) ~= (rel == self.rotation))
			and rel ~= (self.rotation + 2) % 4
			and not DuctRest.refused(self, other)
		then
			return false
		end
	end
	return true
end

-- One rests that is empty, or whose item nobody takes (Idle.luau).
function DuctRouterBuild.idleFor(self: any): number
	if
		DuctRest.may(self, DuctRouterBuild.updateTile)
		and (self.current == nil or (DuctRest.tried(self) and stuck(self)))
	then
		return Idle.steady(self)
	end
	return 0
end

function DuctRouterBuild.catchUp(self: any, idle: any, from: number, to: number)
	if self.current ~= nil then
		DuctRest.catchUp(self, idle, from, to)
	end
end

function DuctRouterBuild.acceptItem(self: any, source: any, _item: any): boolean
	return self.current == nil
		and self.items:total() == 0
		and Edges.getFacingEdge(source.tile, self.tile):relativeTo(self.tile) == self.rotation
end

Idle.accepting(DuctRouterBuild, Idle.byItems)

function DuctRouterBuild.removeStack(self: any, item: any, amount: number): number
	local removed = Building.removeStack(self, item, amount)
	if item == self.current then
		self.current = nil
	end
	return removed
end

function DuctRouterBuild.handleStack(self: any, item: any, amount: number, source: any)
	Building.handleStack(self, item, amount, source)
	self.current = item
end

function DuctRouterBuild.handleItem(self: any, _source: any, item: any)
	Idle.wake(self)
	self.current = item
	self.progressField = -1
	self.items:add(item, 1)
	self:noSleep()
end

function DuctRouterBuild.config(self: any): any
	return self.sortItem
end

function DuctRouterBuild.version(_self: any): number
	return 1
end

function DuctRouterBuild.write(self: any, write: any)
	Building.write(self, write)
	write:s(if self.sortItem == nil then -1 else self.sortItem.id)
end

function DuctRouterBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.sortItem = Vars.content:item(read:s())
	end
end

-- Whether x is a DuctRouter: its class, or a superclass of its class, is DuctRouter.
function DuctRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DuctRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DuctRouter
