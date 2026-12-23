--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Separator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the output stat's display and what the drawer draws.

-- Extracts a random item from its results (weighted by their amounts) from an input item
-- and an input liquid, one every craftTime ticks.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: SeparatorBuild is whole.
--     It runs on Building's behavior, which the world lane is porting: until that lands
--     an update errors, and tests/productionreplay.luau holds only the rest to Java.
--   - The drawer: load, icons and drawPlanRegion delegate to it (DrawBlock's header).
--   - Stats: the output value's display needs the UI tables, as every StatValue's does.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local ConsumeItems = require("../../consumers/ConsumeItems")
local DrawDefault = require("../../draw/DrawDefault")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local Separator = setmetatable({}, Block)
Separator.__index = Separator

export type Separator = any

local function notPorted(what: string): never
	error(`Separator: not yet ported ({what})`, 3)
end

function Separator.construct(self: Separator, name: string)
	Block.construct(self, name)
	self.consItems = nil

	self.results = nil
	self.craftTime = 0

	self.drawer = DrawDefault.new()

	self.update = true
	self.solid = true
	self.hasItems = true
	self.hasLiquids = true
	self.sync = true
end

function Separator.new(name: string): Separator
	local self = setmetatable({}, Separator)
	Separator.construct(self, name)
	return self
end

function Separator.setStats(self: Separator)
	self.stats.timePeriod = self.craftTime
	Block.setStats(self)

	local sum = 0
	for _, r in self.results do
		sum += r.amount
	end

	-- The value is a StatValue (a function) over the weighted results; displaying it needs
	-- the UI tables, as every StatValue's does. It captures sum, as upstream's does.
	self.stats:add(Stat.output, function(_table: any)
		local _sum = sum
		notPorted("UI")
	end)
	self.stats:add(Stat.productionTime, Num.f32(self.craftTime / 60), StatUnit.seconds)
end

function Separator.init(self: Separator)
	Block.init(self)
	self.consItems = self:findConsumer(function(c: any): boolean
		return ConsumeItems.instanceOf(c)
	end)
end

function Separator.load(self: Separator)
	Block.load(self)

	self.drawer:load(self)
end

function Separator.drawPlanRegion(self: Separator, plan: any, list: any)
	self.drawer:drawPlanBlock(self, plan, list)
end

function Separator.icons(self: Separator): { any }
	return self.drawer:finalIcons(self)
end

-- Java's Separator.SeparatorBuild. Its fields progress, totalProgress and warmup share their names with methods, so
-- they are progressField, totalProgressField and warmupField.
local SeparatorBuild: any = setmetatable({}, Building)
SeparatorBuild.__index = SeparatorBuild
Separator.SeparatorBuild = SeparatorBuild
Separator.buildClass = SeparatorBuild

function SeparatorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
	self.totalProgressField = 0
	self.warmupField = 0
	self.seed = 0
end

function SeparatorBuild.created(self: any)
	self.seed = Mathf.randomSeedInt(self.tile:pos(), 0, 2147483647 - 1)
end

function SeparatorBuild.shouldAmbientSound(self: any): boolean
	return self.efficiency > 0
end

function SeparatorBuild.shouldConsume(self: any): boolean
	local block = self.block
	local total = self.items:total()
	--very inefficient way of allowing separators to ignore input buffer storage
	if block.consItems ~= nil then
		for _, stack in block.consItems.items do
			total -= self.items:get(stack.item)
		end
	end
	return total < block.itemCapacity and self.enabled
end

function SeparatorBuild.draw(self: any)
	self.block.drawer:draw(self)
end

function SeparatorBuild.drawLight(self: any)
	Building.drawLight(self)
	self.block.drawer:drawLight(self)
end

function SeparatorBuild.warmup(self: any): number
	return self.warmupField
end

function SeparatorBuild.progress(self: any): number
	return self.progressField
end

function SeparatorBuild.totalProgress(self: any): number
	return self.totalProgressField
end

function SeparatorBuild.updateTile(self: any)
	local block = self.block
	self.totalProgressField = f32(self.totalProgressField + f32(self.warmupField * self:delta()))

	if self.efficiency > 0 then
		self.progressField = f32(self.progressField + self:getProgressIncrease(block.craftTime))
		self.warmupField = Mathf.lerpDelta(self.warmupField, 1, f32(0.02))
	else
		self.warmupField = Mathf.lerpDelta(self.warmupField, 0, f32(0.02))
	end

	if self.progressField >= 1 then
		self.progressField = math.fmod(self.progressField, 1)
		local sum = 0
		for _, stack in block.results do
			sum += stack.amount
		end

		local i = Mathf.randomSeedInt(self.seed, 0, sum - 1)
		self.seed = Num.int32(self.seed + 1)
		local count = 0
		local item = nil

		--guaranteed desync since items are random - won't be fixed and probably isn't too important
		for _, stack in block.results do
			if i >= count and i < count + stack.amount then
				item = stack.item
				break
			end
			count += stack.amount
		end

		self:consume()

		if item ~= nil and self.items:get(item) < block.itemCapacity then
			self:offload(item)
		end
	end

	if self:timer(block.timerDump, f32(block.dumpTime / self.timeScale)) then
		self:dump()
	end
end

function SeparatorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.progress then
		return self.progressField
	end
	return Building.sense(self, sensor)
end

function SeparatorBuild.canDump(self: any, _to: any, item: any): boolean
	return not self.block:consumesItem(item)
end

function SeparatorBuild.version(_self: any): number
	return 1
end

function SeparatorBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.progressField)
	write:f(self.warmupField)
	write:i(self.seed)
end

function SeparatorBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.progressField = read:f()
	self.warmupField = read:f()
	if revision == 1 then
		self.seed = read:i()
	end
end

-- Whether x is a Separator: its class, or a superclass of its class, is Separator.
function Separator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Separator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Separator
