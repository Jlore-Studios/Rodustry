--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/GenericCrafter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, afterPatch, setStats, the bar slots and the drawer; no building.

-- A block that crafts items and liquids over craftTime ticks: the consumers feed it, and
-- outputItem(s) and outputLiquid(s) are what a finished craft (and, for liquids, the
-- crafting itself) puts out.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: GenericCrafterBuild, upstream's inner class, comes with the buildings.
--   - The drawer: load, icons, drawPlanRegion and getRegionsToOutline delegate to it and
--     error where Block's load and the atlas do (DrawBlock's header).
--   - UI: setBars' liquid bars are stored by Block's addLiquidBar, their
--     contents error, as every bar's do. Rendering: drawOverlay past a directed output.
--     The world: rotatedOutput reads the destination's building and Vars.world.
--   - The sounds are nil, as every block's are.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local DrawDefault = require("../../draw/DrawDefault")
local EnumSet = require("../../../arc/struct/EnumSet")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")

local f32 = Num.f32

local GenericCrafter = setmetatable({}, Block)
GenericCrafter.__index = GenericCrafter

export type GenericCrafter = any

local function notPorted(what: string): never
	error(`GenericCrafter: not yet ported ({what})`, 3)
end

function GenericCrafter.construct(self: GenericCrafter, name: string)
	Block.construct(self, name)
	-- Written to outputItems as a single-element array if outputItems is null.
	self.outputItem = nil
	-- Overwrites outputItem if not null.
	self.outputItems = nil

	-- Written to outputLiquids as a single-element array if outputLiquids is null.
	self.outputLiquid = nil
	-- Overwrites outputLiquid if not null.
	self.outputLiquids = nil
	-- Liquid output directions, specified in the same order as outputLiquids. Use -1 to dump in
	-- every direction. Rotations are relative to block.
	self.liquidOutputDirections = { -1 }

	-- if true, crafters with multiple liquid outputs will dump excess when there's still space
	-- for at least one liquid type
	self.dumpExtraLiquid = true
	self.ignoreLiquidFullness = false

	self.craftTime = 80
	self.craftEffect = Fx.none
	self.updateEffect = Fx.none
	self.updateEffectChance = f32(0.04)
	self.updateEffectSpread = f32(4)
	self.warmupSpeed = f32(0.019)
	-- Only used for legacy cultivator blocks.
	self.legacyReadWarmup = false

	self.drawer = DrawDefault.new()

	self.update = true
	self.solid = true
	self.hasItems = true
	self.ambientSound = nil -- Sounds.loopMachine (sounds aren't ported)
	self.sync = true
	self.ambientSoundVolume = f32(0.03)
	self.flags = EnumSet.of(BlockFlag.factory)
	self.drawArrow = false
end

function GenericCrafter.new(name: string): GenericCrafter
	local self = setmetatable({}, GenericCrafter)
	GenericCrafter.construct(self, name)
	return self
end

function GenericCrafter.setStats(self: GenericCrafter)
	self.stats.timePeriod = self.craftTime
	Block.setStats(self)
	if (self.hasItems and self.itemCapacity > 0) or self.outputItems ~= nil then
		self.stats:add(Stat.productionTime, f32(self.craftTime / 60), StatUnit.seconds)
	end

	if self.outputItems ~= nil then
		self.stats:add(Stat.output, StatValues.items(self.craftTime, self.outputItems))
	end

	if self.outputLiquids ~= nil then
		self.stats:add(Stat.output, StatValues.liquids(1, self.outputLiquids))
	end
end

function GenericCrafter.setBars(self: GenericCrafter)
	Block.setBars(self)

	--set up liquid bars for liquid outputs
	if self.outputLiquids ~= nil and #self.outputLiquids > 0 then
		--no need for dynamic liquid bar
		self:removeBar("liquid")

		--then display output buffer
		for _, stack in self.outputLiquids do
			self:addLiquidBar(stack.liquid)
		end
	end
end

function GenericCrafter.rotatedOutput(
	_self: GenericCrafter,
	_fromX: number,
	_fromY: number,
	_destination: any?
): boolean
	return notPorted("World")
end

function GenericCrafter.load(self: GenericCrafter)
	Block.load(self)

	self.drawer:load(self)
end

function GenericCrafter.init(self: GenericCrafter)
	if self.outputItems == nil and self.outputItem ~= nil then
		self.outputItems = { self.outputItem }
	end

	if self.outputLiquids == nil and self.outputLiquid ~= nil then
		self.outputLiquids = { self.outputLiquid }
	end
	--write back to outputLiquid, as it helps with sensing
	if self.outputLiquid == nil and self.outputLiquids ~= nil and #self.outputLiquids > 0 then
		self.outputLiquid = self.outputLiquids[1]
	end
	self.outputsLiquid = self.outputLiquids ~= nil

	if self.outputItems ~= nil then
		self.hasItems = true
	end
	if self.outputLiquids ~= nil then
		self.hasLiquids = true
	end

	Block.init(self)
end

function GenericCrafter.afterPatch(self: GenericCrafter)
	Block.afterPatch(self)

	if self.outputItems ~= nil then
		self.hasItems = true
	end
	self.outputsLiquid = self.outputLiquids ~= nil
	if self.outputLiquids ~= nil then
		self.hasLiquids = true
	end
end

function GenericCrafter.drawPlanRegion(self: GenericCrafter, plan: any, list: any)
	self.drawer:drawPlanBlock(self, plan, list)
end

function GenericCrafter.icons(self: GenericCrafter): { any }
	return self.drawer:finalIcons(self)
end

function GenericCrafter.outputsItems(self: GenericCrafter): boolean
	return self.outputItems ~= nil
end

function GenericCrafter.getRegionsToOutline(self: GenericCrafter, out: any)
	self.drawer:getRegionsToOutline(self, out)
end

function GenericCrafter.drawOverlay(self: GenericCrafter, _x: number, _y: number, _rotation: number)
	if self.outputLiquids ~= nil then
		for i = 1, #self.outputLiquids do
			local dir = if #self.liquidOutputDirections >= i then self.liquidOutputDirections[i] else -1

			if dir ~= -1 then
				notPorted("rendering")
			end
		end
	end
end

-- Whether x is a GenericCrafter: its class, or a superclass of its class, is GenericCrafter.
function GenericCrafter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == GenericCrafter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return GenericCrafter
