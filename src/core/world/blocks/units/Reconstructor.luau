--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/Reconstructor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, upgrades, command config, capacities and setStats; no building.

-- Takes a unit in as a payload and rebuilds it as its upgrade, each pair
-- held in upgrades as {from, to}. Its item capacity comes from its
-- ConsumeItems, twice the largest stack, and every consumer's amounts
-- scale by the team's unit cost, as a factory's do.
--
-- The translation: UnitCommand.class, the config key, is the UnitCommand
-- module, and the handlers write the building's command as upstream's do.
-- initCapacities reads its ConsumeItems before Block's init runs, so it
-- first puts each dumped consumer back in its class
-- (Block.convertConsumers), as PayloadLoader's init does; upstream's are
-- born instances.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ReconstructorBuild, upstream's inner class, comes
--     with the buildings, and with it the progress, command position and
--     command it writes and the upgrade lookup over its payload.
--   - Rendering: drawPlanRegion. Stats: the output value's display needs
--     the UI tables, as every StatValue's does.
--   - UI: the progress and units bars are stored by Block's addBar, their
--     contents error, as every bar's do.
local ConsumeItems = require("../../consumers/ConsumeItems")
local Num = require("../../../java/Num")
local Rules = require("../../../game/Rules")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local UnitBlock = require("./UnitBlock")
local UnitCommand = require("../../../ai/UnitCommand")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Reconstructor = setmetatable({}, UnitBlock)
Reconstructor.__index = Reconstructor

export type Reconstructor = any

local function notPorted(what: string): never
	error(`Reconstructor: not yet ported ({what})`, 3)
end

function Reconstructor.construct(self: Reconstructor, name: string)
	UnitBlock.construct(self, name)
	self.constructTime = f32(60 * 2)
	self.upgrades = Seq.new()
	self.capacities = {}

	self.createSound = nil -- Sounds.unitCreate (sounds aren't ported)
	self.createSoundVolume = 1
	self.showAllCommands = true

	self.regionRotated1 = 1
	self.regionRotated2 = 2
	self.commandable = true
	self.ambientSound = nil -- Sounds.loopUnitBuilding (sounds aren't ported)
	self.configurable = true
	self:config(UnitCommand, function(build: any, command: any)
		build.command = command
	end)
	self:configClear(function(build: any)
		build.command = nil
	end)
end

function Reconstructor.new(name: string): Reconstructor
	local self = setmetatable({}, Reconstructor)
	Reconstructor.construct(self, name)
	return self
end

function Reconstructor.drawPlanRegion(_self: Reconstructor, _plan: any, _list: any)
	notPorted("rendering")
end

function Reconstructor.icons(self: Reconstructor): { any }
	return { self.region, self.inRegion, self.outRegion, self.topRegion }
end

function Reconstructor.setBars(self: Reconstructor)
	UnitBlock.setBars(self)

	self:addBar("progress", function(_entity: any): any
		return notPorted("UI")
	end)

	self:addBar("units", function(_entity: any): any
		return notPorted("UI")
	end)
end

function Reconstructor.setStats(self: Reconstructor)
	self.stats.timePeriod = self.constructTime
	UnitBlock.setStats(self)

	self.stats:add(Stat.productionTime, f32(self.constructTime / 60), StatUnit.seconds)
	-- The value is a StatValue (a function) over the upgrades; displaying it
	-- needs the UI tables, as every StatValue's does.
	self.stats:add(Stat.output, function(_table: any)
		notPorted("UI")
	end)
end

function Reconstructor.init(self: Reconstructor)
	self:initCapacities()
	UnitBlock.init(self)
end

function Reconstructor.afterPatch(self: Reconstructor)
	self:initCapacities()
	UnitBlock.afterPatch(self)
end

function Reconstructor.initCapacities(self: Reconstructor)
	self:convertConsumers()
	self.capacities = table.create(Vars.content:items().size, 0)
	self.itemCapacity = 10
	local cons = self:findConsumer(function(c: any): boolean
		return ConsumeItems.instanceOf(c)
	end)
	if cons ~= nil then
		for _, stack in cons.items do
			self.capacities[stack.item.id + 1] = math.max(self.capacities[stack.item.id + 1], stack.amount * 2)
			self.itemCapacity = math.max(self.itemCapacity, stack.amount * 2)
		end
	end

	self.consumeBuilder:each(function(c: any)
		c.multiplier = function(b: any): number
			return Rules.unitCost(Vars.state.rules, b.team)
		end
	end)
end

function Reconstructor.checkContentArrayCapacity(self: Reconstructor, items: number, liquids: number)
	UnitBlock.checkContentArrayCapacity(self, items, liquids)
	if #self.capacities ~= items then
		local copied = table.create(items, 0)
		table.move(self.capacities, 1, math.min(#self.capacities, items), 1, copied)
		self.capacities = copied
	end
end

function Reconstructor.addUpgrade(self: Reconstructor, from: any, to: any)
	self.upgrades:add({ from, to })
end

-- Whether x is a Reconstructor: its class, or a superclass of its class, is Reconstructor.
function Reconstructor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Reconstructor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Reconstructor
