--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitAssembler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, plans, area rect, init, capacities and setStats; no building or modules.

-- Assembles a big unit in the open area in front of it from payload,
-- item and liquid inputs, its drones carrying the parts. Which plan it
-- builds is set by the assembler modules docked around the area, one
-- plan per tier. A plan (AssemblerUnitPlan, upstream's nested class, here
-- UnitAssembler.AssemblerUnitPlan) is its unit, its payload requirements
-- and its optional item and liquid requirements; a content build's plans
-- are the dump's plain values of that shape. YeetData, the other nested
-- class, is the target a drone throws an input to.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: UnitAssemblerBuild, upstream's inner class, comes with
--     the buildings, and with it the module fitting, the tiers, the
--     drones and what it writes, and assemblerUnitSpawned and
--     assemblerDroneSpawned. The dynamic consumers call its plan().
--   - Placement past its rect: canPlaceOn and drawPlace read the other
--     assemblers (Vars.indexer and the team data), and ConstructBlock.
--   - Rendering: drawPlanRegion and the side regions. Stats: the output
--     value's display needs the UI tables, as every StatValue's does.
--   - UI: the progress and units bars are stored by Block's addBar, their
--     contents error, as every bar's do; the per-liquid bars are Block's.
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local ConsumeItemDynamic = require("../../consumers/ConsumeItemDynamic")
local ConsumeLiquidsDynamic = require("../../consumers/ConsumeLiquidsDynamic")
local ConsumePayloadDynamic = require("../../consumers/ConsumePayloadDynamic")
local EnumSet = require("../../../arc/struct/EnumSet")
local Geometry = require("../../../arc/math/geom/Geometry")
local ItemStack = require("../../../type/ItemStack")
local LiquidStack = require("../../../type/LiquidStack")
local Num = require("../../../java/Num")
local Rules = require("../../../game/Rules")
local PayloadBlock = require("../payloads/PayloadBlock")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local UnitTypes = require("../../../content/UnitTypes")
local Vars = require("../../../Vars")

local f32 = Num.f32

local UnitAssembler = setmetatable({}, PayloadBlock)
UnitAssembler.__index = UnitAssembler

export type UnitAssembler = any

local AssemblerUnitPlan = {}
AssemblerUnitPlan.__index = AssemblerUnitPlan
UnitAssembler.AssemblerUnitPlan = AssemblerUnitPlan

export type AssemblerUnitPlan = any

function AssemblerUnitPlan.new(unit: any?, planTime: number?, requirements: any?): AssemblerUnitPlan
	local self = setmetatable({}, AssemblerUnitPlan)
	self.unit = unit
	self.requirements = requirements
	self.itemReq = nil
	self.liquidReq = nil
	self.time = planTime
	return self
end

local YeetData = {}
YeetData.__index = YeetData
UnitAssembler.YeetData = YeetData

export type YeetData = any

function YeetData.new(target: any, item: any): YeetData
	local self = setmetatable({}, YeetData)
	self.target = target
	self.item = item
	return self
end

local function notPorted(what: string): never
	error(`UnitAssembler: not yet ported ({what})`, 3)
end

function UnitAssembler.construct(self: UnitAssembler, name: string)
	PayloadBlock.construct(self, name)
	self.sideRegion1 = nil
	self.sideRegion2 = nil

	self.areaSize = 11
	-- Note: The spawned unit MUST have AssemblerAI as a controller and 'tether' (BuildingTetherComp) as a unit component.
	self.droneType = UnitTypes.assemblyDrone
	self.dronesCreated = 4
	self.droneConstructTime = f32(60 * 4)
	self.capacities = {}

	self.plans = Seq.new(4)

	self.createSound = nil -- Sounds.unitCreateBig (sounds aren't ported)
	self.createSoundVolume = 1

	self.consPayload = nil
	self.consItem = nil

	self.update = true
	self.solid = true
	self.rotate = true
	self.rotateDraw = false
	self.acceptsPayload = true
	self.hasItems = true
	self.flags = EnumSet.of(BlockFlag.unitAssembler)
	self.regionRotated1 = 1
	self.sync = true
	self.group = BlockGroup.units
	self.commandable = true
	self.quickRotate = false
	self.ambientSound = nil -- Sounds.loopUnitBuilding (sounds aren't ported)
	self.ambientSoundVolume = f32(0.13)
end

function UnitAssembler.new(name: string): UnitAssembler
	local self = setmetatable({}, UnitAssembler)
	UnitAssembler.construct(self, name)
	return self
end

-- The assembly area, in front of a block at (x, y) facing rotation: a
-- square of areaSize tiles, its centre one combined half-size forward.
function UnitAssembler.getRect(self: UnitAssembler, rect: any, x: number, y: number, rotation: number): any
	rect:setCentered(x, y, self.areaSize * Vars.tilesize)
	local len = f32(Vars.tilesize * (self.areaSize + self.size) / 2)

	rect.x = f32(rect.x + Geometry.d4x(rotation) * len)
	rect.y = f32(rect.y + Geometry.d4y(rotation) * len)

	return rect
end

function UnitAssembler.drawPlace(_self: UnitAssembler, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function UnitAssembler.canPlaceOn(_self: UnitAssembler, _tile: any, _team: any, _rotation: number): boolean
	return notPorted("the world")
end

function UnitAssembler.setBars(self: UnitAssembler)
	PayloadBlock.setBars(self)

	local planLiquids = false
	for i = 0, self.plans.size - 1 do
		local req = self.plans:get(i).liquidReq
		if req ~= nil and #req > 0 then
			for _, stack in req do
				self:addLiquidBar(stack.liquid)
			end
			planLiquids = true
		end
	end

	if planLiquids then
		self:removeBar("liquid")
	end

	self:addBar("progress", function(_entity: any): any
		return notPorted("UI")
	end)

	self:addBar("units", function(_entity: any): any
		return notPorted("UI")
	end)
end

function UnitAssembler.drawPlanRegion(_self: UnitAssembler, _plan: any, _list: any)
	notPorted("rendering")
end

function UnitAssembler.icons(self: UnitAssembler): { any }
	return { self.region, self.sideRegion1, self.topRegion }
end

function UnitAssembler.init(self: UnitAssembler)
	self:updateClipRadius(f32((self.areaSize + 1) * Vars.tilesize))

	self.consPayload = ConsumePayloadDynamic.new(function(build: any): any
		return build:plan().requirements
	end)
	self:consume(self.consPayload)
	self.consItem = ConsumeItemDynamic.new(function(build: any): { any }
		return if build:plan().itemReq ~= nil then build:plan().itemReq else ItemStack.empty
	end)
	self:consume(self.consItem)
	self:consume(ConsumeLiquidsDynamic.new(function(build: any): { any }
		return if build:plan().liquidReq ~= nil then build:plan().liquidReq else LiquidStack.empty
	end))

	PayloadBlock.init(self)

	self:initCapacities()
end

function UnitAssembler.afterPatch(self: UnitAssembler)
	PayloadBlock.afterPatch(self)

	self:initCapacities()
end

function UnitAssembler.initCapacities(self: UnitAssembler)
	self.consumeBuilder:each(function(c: any)
		c.multiplier = function(b: any): number
			return Rules.unitCost(Vars.state.rules, b.team)
		end
	end)

	self.itemCapacity = 10
	self.capacities = table.create(Vars.content:items().size, 0)
	for _, plan in self.plans do
		if plan.itemReq ~= nil then
			for _, stack in plan.itemReq do
				self.capacities[stack.item.id + 1] = math.max(self.capacities[stack.item.id + 1], stack.amount * 2)
				self.itemCapacity = math.max(self.itemCapacity, stack.amount * 2)
			end
		end

		if plan.liquidReq ~= nil then
			for _, stack in plan.liquidReq do
				if stack.liquid.id < #self.liquidFilter then
					self.liquidFilter[stack.liquid.id + 1] = true
				end
			end
		end
	end
end

function UnitAssembler.checkContentArrayCapacity(self: UnitAssembler, items: number, liquids: number)
	PayloadBlock.checkContentArrayCapacity(self, items, liquids)
	if #self.capacities ~= items then
		local copied = table.create(items, 0)
		table.move(self.capacities, 1, math.min(#self.capacities, items), 1, copied)
		self.capacities = copied
	end
end

function UnitAssembler.setStats(self: UnitAssembler)
	PayloadBlock.setStats(self)

	-- The value is a StatValue (a function) over the plans; displaying it
	-- needs the UI tables, as every StatValue's does.
	self.stats:add(Stat.output, function(_table: any)
		notPorted("UI")
	end)
end

function UnitAssembler.assemblerUnitSpawned(_tile: any)
	notPorted("buildings")
end

function UnitAssembler.assemblerDroneSpawned(_tile: any, _id: number)
	notPorted("buildings")
end

-- Whether x is a UnitAssembler: its class, or a superclass of its class, is UnitAssembler.
function UnitAssembler.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitAssembler then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitAssembler
