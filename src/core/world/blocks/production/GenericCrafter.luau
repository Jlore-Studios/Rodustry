--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/GenericCrafter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- A block that crafts items and liquids over craftTime ticks: the consumers feed it, and
-- outputItem(s) and outputLiquid(s) are what a finished craft (and, for liquids, the
-- crafting itself) puts out.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DrawDefault = require("../../draw/DrawDefault")
local EnumSet = require("../../../arc/struct/EnumSet")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Idle = require("../../../entities/Idle")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")
local WorkFlow = require("./WorkFlow")

local f32 = Num.f32

local GenericCrafter = setmetatable({}, Block)
GenericCrafter.__index = GenericCrafter

export type GenericCrafter = any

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
	self.ambientSound = Sounds.loopMachine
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

-- rotatedOutput(x, y) is Block's; rotatedOutput(fromX, fromY, destination) is this class's.
function GenericCrafter.rotatedOutput(self: GenericCrafter, fromX: number, fromY: number, destination: any?): boolean
	if destination == nil then
		return Block.rotatedOutput(self, fromX, fromY)
	end
	if destination.build == nil then
		return false
	end
	-- on first use: it loads the liquid blocks
	if not Building.instanceOf(destination.build, (require :: any)("../liquid/Conduit").ConduitBuild) then
		return false
	end

	local crafter = (Vars.world :: any):build(fromX, fromY)
	if crafter == nil then
		return false
	end
	local relative = Mathf.modInt(crafter:relativeTo(destination) - crafter.rotation, 4)
	for _, dir in self.liquidOutputDirections do
		if dir == -1 or dir == relative then
			return false
		end
	end

	return true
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

function GenericCrafter.drawOverlay(self: GenericCrafter, x: number, y: number, rotation: number)
	if self.outputLiquids ~= nil then
		for i = 1, #self.outputLiquids do
			local dir = if #self.liquidOutputDirections >= i then self.liquidOutputDirections[i] else -1

			if dir ~= -1 then
				Draw.rect(
					self.outputLiquids[i].liquid.fullIcon,
					x + Geometry.d4x(dir + rotation) * (self.size * Vars.tilesize / 2 + 4),
					y + Geometry.d4y(dir + rotation) * (self.size * Vars.tilesize / 2 + 4),
					8,
					8
				)
			end
		end
	end
end

-- Java's GenericCrafter.GenericCrafterBuild. Its fields progress, totalProgress and warmup share their names with
-- methods, so they are progressField, totalProgressField and warmupField.
local GenericCrafterBuild: any = setmetatable({}, Building)
GenericCrafterBuild.__index = GenericCrafterBuild
GenericCrafter.GenericCrafterBuild = GenericCrafterBuild
GenericCrafter.buildClass = GenericCrafterBuild

function GenericCrafterBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
	self.totalProgressField = 0
	self.warmupField = 0
	self.outputAccumulator = if block.outputItems ~= nil and #block.outputItems > 0
		then table.create(#block.outputItems, 0)
		else nil
end

function GenericCrafterBuild.draw(self: any)
	self.block.drawer:draw(self)
end

function GenericCrafterBuild.drawLight(self: any)
	Building.drawLight(self)
	self.block.drawer:drawLight(self)
end

function GenericCrafterBuild.shouldConsume(self: any): boolean
	local block = self.block
	if block.outputItems ~= nil then
		for _, output in block.outputItems do
			if f32(self.items:get(output.item) + self:scaleOutput(output.amount)) > block.itemCapacity then
				return false
			end
		end
	end

	if block.outputLiquids ~= nil and not block.ignoreLiquidFullness then
		local allFull = true
		for _, output in block.outputLiquids do
			if self.liquids:get(output.liquid) >= f32(block.liquidCapacity - f32(0.001)) then
				if not block.dumpExtraLiquid then
					return false
				end
			else
				--if there's still space left, it's not full for all liquids
				allFull = false
			end
		end

		--if there is no space left for any liquid, it can't reproduce
		if allFull then
			return false
		end
	end

	return self.enabled
end

function GenericCrafterBuild.updateTile(self: any)
	local block = self.block
	if self.efficiency > 0 then
		self.progressField = f32(self.progressField + self:getProgressIncrease(block.craftTime))
		self.warmupField = Mathf.approachDelta(self.warmupField, self:warmupTarget(), block.warmupSpeed)

		--continuously output based on efficiency
		if block.outputLiquids ~= nil then
			local inc = self:getProgressIncrease(1)
			for _, output in block.outputLiquids do
				self:handleLiquid(
					self,
					output.liquid,
					Num.min(f32(output.amount * inc), f32(block.liquidCapacity - self.liquids:get(output.liquid)))
				)
			end
		end

		if self.wasVisible and Mathf.chanceDelta(block.updateEffectChance) then
			local spread = f32(block.size * block.updateEffectSpread)
			local ex = f32(self.x + Mathf.range(spread))
			block.updateEffect:at(ex, f32(self.y + Mathf.range(spread)))
		end
	else
		self.warmupField = Mathf.approachDelta(self.warmupField, 0, block.warmupSpeed)
	end

	--TODO may look bad, revert to edelta() if so
	self.totalProgressField = f32(self.totalProgressField + f32(self.warmupField * Time.delta))

	if self.progressField >= 1 then
		self:craft()
	end

	self:dumpOutputs()
end

-- It rests while it stands still, and between two crafts, as long as nobody takes what it has made (Idle.luau). One that makes or takes
-- a liquid does so in each update.
function GenericCrafterBuild.idleFor(self: any): (number, number?, boolean?)
	local class, block = getmetatable(self), self.block
	local runs = self.efficiency > 0
	if
		class.updateTile ~= GenericCrafterBuild.updateTile
		or class.dumpOutputs ~= GenericCrafterBuild.dumpOutputs
		or not self.enabled
		or self.progressField >= 1
	then
		return 0
	elseif
		runs
		and (
			block.outputLiquids ~= nil
			or class.getProgressIncrease ~= GenericCrafterBuild.getProgressIncrease
			or class.warmupTarget ~= GenericCrafterBuild.warmupTarget
		)
	then
		return 0
	elseif self.potentialEfficiency > 0 and runs ~= self:shouldConsume() then
		-- it has just made something or given it away: that shows in its efficiency only in the next update
		return 0
	end
	if block.outputItems ~= nil then
		for _, output in block.outputItems do
			if not self:dumpBlocked(output.item) then
				return 0
			end
		end
	end
	if block.outputLiquids ~= nil then
		for _, output in block.outputLiquids do
			if not Idle.still(self, output.liquid, 2) then
				return 0
			end
		end
	end
	local most = Idle.steady(self)
	if not runs then
		return most
	end
	local rate = self.efficiency * self.timeScale / block.craftTime
	return math.min(most, (1 - self.progressField) / rate - 0.5),
		if self.wasVisible then block.updateEffectChance else nil,
		-- it hasn't just made something, which may have left it without what it needs: that shows in its efficiency only in the next update
		self.progressField > 2 * rate * Time.delta
end

-- One that takes or makes a liquid has its updates done from a list (WorkFlow.luau).
function GenericCrafterBuild.flowFor(self: any): { any }?
	local class, block = getmetatable(self), self.block
	if
		(block.outputLiquids == nil and not block.hasLiquids)
		or class.updateTile ~= GenericCrafterBuild.updateTile
		or class.dumpOutputs ~= GenericCrafterBuild.dumpOutputs
		or class.shouldConsume ~= GenericCrafterBuild.shouldConsume
		or class.getProgressIncrease ~= GenericCrafterBuild.getProgressIncrease
		or class.warmupTarget ~= GenericCrafterBuild.warmupTarget
		or class.scaleOutput ~= GenericCrafterBuild.scaleOutput
		or class.handleLiquid ~= Building.handleLiquid
		or class.dumpLiquid ~= Building.dumpLiquid
	then
		return nil
	end
	return WorkFlow.ofCrafter(self)
end

function GenericCrafterBuild.catchUp(self: any, idle: any, from: number, to: number)
	local block, efficiency, scale = self.block, self.efficiency, self.timeScale
	if block.outputItems ~= nil then
		Idle.timer(idle, self, block.timerDump, f32(block.dumpTime / scale), from, to)
	end
	local progress, warmup, total = self.progressField, self.warmupField, self.totalProgressField
	local target, whole = if efficiency > 0 then 1 else 0, f32(1 / block.craftTime)
	if target == 0 and warmup == 0 then
		return
	end
	local deltas, kept = idle.deltas, Idle.KEPT
	for pass = from + 1, to do
		local delta = deltas[pass % kept + 1]
		if target == 1 then
			-- as getProgressIncrease rounds
			progress = f32(progress + f32(whole * f32(efficiency * f32(delta * scale))))
		end
		if warmup ~= target then
			warmup = Mathf.approach(warmup, target, f32(block.warmupSpeed * delta))
		end
		total = f32(total + f32(warmup * delta))
	end
	self.progressField, self.warmupField, self.totalProgressField = progress, warmup, total
end

function GenericCrafterBuild.getProgressIncrease(self: any, baseTime: number): number
	local block = self.block
	if block.ignoreLiquidFullness then
		return Building.getProgressIncrease(self, baseTime)
	end

	--limit progress increase by maximum amount of liquid it can produce
	local scaling, max = 1, 1
	if block.outputLiquids ~= nil then
		max = 0
		for _, s in block.outputLiquids do
			local value = f32(
				f32(block.liquidCapacity - self.liquids:get(s.liquid)) / f32(self:scaleOutput(s.amount) * self:edelta())
			)
			scaling = Num.min(scaling, value)
			max = Num.max(max, value)
		end
	end

	--when dumping excess take the maximum value instead of the minimum.
	return f32(
		Building.getProgressIncrease(self, baseTime) * (if block.dumpExtraLiquid then Num.min(max, 1) else scaling)
	)
end

function GenericCrafterBuild.warmupTarget(_self: any): number
	return 1
end

function GenericCrafterBuild.warmup(self: any): number
	Idle.settled(self)
	return self.warmupField
end

function GenericCrafterBuild.totalProgress(self: any): number
	Idle.settled(self)
	return self.totalProgressField
end

-- Allows scaling the crafter's output dynamically.
function GenericCrafterBuild.scaleOutput(_self: any, amount: number): number
	return amount
end

function GenericCrafterBuild.craft(self: any)
	local block = self.block
	self:consume()

	if block.outputItems ~= nil then
		--instantiated here instead of created() because of outputItems runtime changes
		if self.outputAccumulator == nil or #self.outputAccumulator ~= #block.outputItems then
			self.outputAccumulator = table.create(#block.outputItems, 0)
		end
		for i, output in block.outputItems do
			self.outputAccumulator[i] = f32(self.outputAccumulator[i] + self:scaleOutput(output.amount))
			local floored = Mathf.floor(self.outputAccumulator[i])
			self.outputAccumulator[i] = f32(self.outputAccumulator[i] - floored)

			for _ = 1, floored do
				self:offload(output.item)
			end
		end
	end

	if self.wasVisible then
		block.craftEffect:at(self.x, self.y)
	end
	self.progressField = math.fmod(self.progressField, 1)
end

function GenericCrafterBuild.dumpOutputs(self: any)
	local block = self.block
	if block.outputItems ~= nil and self:timer(block.timerDump, f32(block.dumpTime / self.timeScale)) then
		for _, output in block.outputItems do
			local amount = math.max(1, Mathf.round(self:scaleOutput(output.amount)))
			for _ = 1, amount do
				if not self:dump(output.item) then
					break
				end
			end
		end
	end

	if block.outputLiquids ~= nil then
		for i, output in block.outputLiquids do
			local dir = if #block.liquidOutputDirections >= i then block.liquidOutputDirections[i] else -1

			self:dumpLiquid(output.liquid, 2, dir)
		end
	end
end

function GenericCrafterBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.progress then
		return self:progress()
	end
	--attempt to prevent wild total liquid fluctuation, at least for crafters
	if sensor == LAccess.totalLiquids and self.block.outputLiquid ~= nil then
		return self.liquids:get(self.block.outputLiquid.liquid)
	end
	return Building.sense(self, sensor)
end

function GenericCrafterBuild.progress(self: any): number
	Idle.settled(self)
	return Mathf.clamp(self.progressField)
end

function GenericCrafterBuild.getMaximumAccepted(self: any, _item: any): number
	return self.block.itemCapacity
end
Idle.accepting(GenericCrafterBuild, Idle.byItems)

function GenericCrafterBuild.shouldAmbientSound(self: any): boolean
	return self.efficiency > 0
end

function GenericCrafterBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.progressField)
	write:f(self.warmupField)
	if self.block.legacyReadWarmup then
		write:f(0)
	end
end

function GenericCrafterBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.progressField = read:f()
	self.warmupField = read:f()
	if self.block.legacyReadWarmup then
		read:f()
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
