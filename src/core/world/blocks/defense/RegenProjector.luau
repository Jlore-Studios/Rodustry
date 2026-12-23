--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/RegenProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering and the booster stat's bundle text.

-- Heals every damaged allied block in a square range continuously, a percent of its health each
-- tick, stacking with no other projector.
--
-- The translation: the private statics taken, mendMap and lastUpdateFrame are module fields, as statics are.
-- lastUpdateFrame is a long, so it is two halves (lastUpdateFrameHi, lastUpdateFrameLo); GameState's updateId, which
-- it is held against, is a number, so its halves are taken.
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (drawPlace and the
-- building's drawSelect; the rest delegates to the drawer) and stats (setStats' booster line reads StatUnit.timesSpeed's
-- bundle text beside an item consumer). The ambient sound is nil, as every sound is.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local ConsumeItems = require("../../consumers/ConsumeItems")
local DrawDefault = require("../../draw/DrawDefault")
local Drawf = require("../../../graphics/Drawf")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local IntFloatMap = require("../../../arc/struct/IntFloatMap")
local IntSet = require("../../../arc/struct/IntSet")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local RegenProjector = setmetatable({}, Block)
RegenProjector.__index = RegenProjector

export type RegenProjector = any

RegenProjector.taken = IntSet.new()
--map building pos to mend amount (TODO just use buildings as keys? no lookup)
RegenProjector.mendMap = IntFloatMap.new()
RegenProjector.lastUpdateFrameHi = 4294967295
RegenProjector.lastUpdateFrameLo = 4294967295

local function notPorted(what: string): never
	error(`RegenProjector: not yet ported ({what})`, 3)
end

-- The block indexer, which a game with a world has.
local function indexer(): any
	local found: any = Vars.indexer
	if found == nil then
		return notPorted("Vars.indexer")
	end
	return found
end

-- Marks a block the RegenProjector reaches.
local function drawSelected(self: RegenProjector, other: any)
	Drawf.selected(other, Tmp.c1:set(self.baseColor):aFloat(Mathf.absin(4, 1)))
end

function RegenProjector.construct(self: RegenProjector, name: string)
	Block.construct(self, name)
	self.range = 14
	--per frame
	self.healPercent = f32(12 / 60)
	self.optionalMultiplier = 2
	self.optionalUseTime = 60 * 8

	self.drawer = DrawDefault.new()

	self.effectChance = f32(0.003)
	self.baseColor = Pal.accent
	self.effect = Fx.regenParticle

	self.solid = true
	self.update = true
	self.group = BlockGroup.projectors
	self.hasPower = true
	self.hasItems = true
	self.emitLight = true
	self.suppressable = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.rotateDraw = false
	self.flags = EnumSet.of(BlockFlag.blockRepair)
	self.ambientSound = nil -- Sounds.loopRegen (sounds aren't ported)
	self.ambientSoundVolume = f32(0.45)
end

function RegenProjector.new(name: string): RegenProjector
	local self = setmetatable({}, RegenProjector)
	RegenProjector.construct(self, name)
	return self
end

function RegenProjector.drawPlace(self: RegenProjector, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local centerX, centerY = x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset
	local size = self.range * Vars.tilesize

	Drawf.dashSquare(self.baseColor, centerX, centerY, size)
	indexer():eachBlock(
		(Vars :: any).player:team(),
		Tmp.r1:setCentered(centerX, centerY, size),
		function(_b: any): boolean
			return true
		end,
		function(t: any)
			drawSelected(self, t)
		end
	)
end

function RegenProjector.drawPlanRegion(self: RegenProjector, plan: any, list: any)
	self.drawer:drawPlanBlock(self, plan, list)
end

function RegenProjector.outputsItems(_self: RegenProjector): boolean
	return false
end

function RegenProjector.icons(self: RegenProjector): { any }
	return self.drawer:finalIcons(self)
end

function RegenProjector.load(self: RegenProjector)
	Block.load(self)
	self.drawer:load(self)
end

function RegenProjector.setStats(self: RegenProjector)
	self.stats.timePeriod = self.optionalUseTime
	Block.setStats(self)

	self.stats:add(Stat.repairTime, Num.toInt(f32(f32(1 / f32(self.healPercent / 100)) / 60)), StatUnit.seconds)
	self.stats:add(Stat.range, self.range, StatUnit.blocks)

	local cons = self:findConsumer(function(c: any): boolean
		return ConsumeItems.instanceOf(c)
	end)
	if cons ~= nil then
		self.stats:remove(Stat.booster)
		self.stats:add(
			Stat.booster,
			StatValues.itemBoosters(
				"{0}" .. StatUnit.timesSpeed:localized(),
				self.stats.timePeriod,
				self.optionalMultiplier,
				0,
				cons.items
			)
		)
	end
end

-- Upstream's inner class RegenProjectorBuild. Its fields warmup and totalTime: the first shares its name with the
-- method, so it is warmupField.
local RegenProjectorBuild: any = setmetatable({}, Building)
RegenProjectorBuild.__index = RegenProjectorBuild
RegenProjector.RegenProjectorBuild = RegenProjectorBuild
RegenProjector.buildClass = RegenProjectorBuild

function RegenProjectorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.targets = Seq.new()
	self.lastChange = -2
	self.warmupField = 0
	self.totalTime = 0
	self.optionalTimer = 0
	self.anyTargets = false
	self.didRegen = false
end

function RegenProjectorBuild.updateTargets(self: any)
	local targets = self.targets
	targets:clear()
	RegenProjector.taken:clear()
	indexer():eachBlock(
		self.team,
		Tmp.r1:setCentered(self.x, self.y, self.block.range * Vars.tilesize),
		function(_b: any): boolean
			return true
		end,
		function(b: any)
			targets:add(b)
		end
	)
end

function RegenProjectorBuild.updateTile(self: any)
	local block = self.block
	local world: any = Vars.world
	if self.lastChange ~= world.tileChanges then
		self.lastChange = world.tileChanges
		self:updateTargets()
	end

	--TODO should warmup depend on didRegen?
	self.warmupField = Mathf.approachDelta(self.warmupField, if self.didRegen then 1 else 0, f32(1 / 70))
	self.totalTime = f32(self.totalTime + f32(self.warmupField * Time.delta))
	self.didRegen = false
	self.anyTargets = false

	--no healing when suppressed
	if self:checkSuppression() then
		return
	end

	self.anyTargets = self.targets:containsBoolf(function(b: any): boolean
		return b:damaged()
	end)

	local mendMap = RegenProjector.mendMap

	if self.efficiency > 0 then
		self.optionalTimer = f32(self.optionalTimer + f32(self:edelta() * self.optionalEfficiency))
		if self.optionalTimer >= block.optionalUseTime then
			self:consume()
			self.optionalTimer = 0
		end

		local healAmount = f32(Mathf.lerp(1, block.optionalMultiplier, self.optionalEfficiency) * block.healPercent)

		--use Math.max to prevent stacking
		for _, build in self.targets do
			if not build:damaged() or build:isHealSuppressed() then
				continue
			end

			self.didRegen = true

			local pos = build:pos()
			--TODO periodic effect
			local value = mendMap:get(pos)
			local size, health = build.block.size, build.block.health
			mendMap:put(
				pos,
				Num.min(
					Num.max(value, f32(f32(f32(healAmount * self:edelta()) * health) / 100)),
					f32(health - build.health)
				)
			)

			if value <= 0 and Mathf.chanceDelta(f32(f32(block.effectChance * size) * size)) then
				local half = f32(f32(size * Vars.tilesize / 2) - 1)
				local ex = f32(build.x + Mathf.range(half))
				block.effect:at(ex, f32(build.y + Mathf.range(half)))
			end
		end
	end

	local updateId = Vars.state.updateId
	local hi, lo = updateId // 4294967296, updateId % 4294967296
	if RegenProjector.lastUpdateFrameHi ~= hi or RegenProjector.lastUpdateFrameLo ~= lo then
		RegenProjector.lastUpdateFrameHi = hi
		RegenProjector.lastUpdateFrameLo = lo

		for _, entry in mendMap:entries() do
			local build = world:build(entry.key)
			if build ~= nil then
				build:heal(entry.value)
				build:recentlyHealed()
			end
		end
		mendMap:clear()
	end
end

function RegenProjectorBuild.shouldConsume(self: any): boolean
	return self.anyTargets
end

function RegenProjectorBuild.drawSelect(self: any)
	Building.drawSelect(self)

	local block = self.block
	Drawf.dashSquare(block.baseColor, self.x, self.y, block.range * Vars.tilesize)
	for _, target in self.targets do
		drawSelected(block, target)
	end
end

function RegenProjectorBuild.warmup(self: any): number
	return self.warmupField
end

function RegenProjectorBuild.totalProgress(self: any): number
	return self.totalTime
end

function RegenProjectorBuild.draw(self: any)
	self.block.drawer:draw(self)
end

function RegenProjectorBuild.drawLight(self: any)
	Building.drawLight(self)
	self.block.drawer:drawLight(self)
end

-- Whether x is a RegenProjector: its class, or a superclass of its class, is RegenProjector.
function RegenProjector.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RegenProjector then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RegenProjector
