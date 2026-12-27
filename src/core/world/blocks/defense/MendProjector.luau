--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/MendProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Heals every damaged allied block in range by a percent of its health, on a reload cycle, with an
-- optional item booster that widens the range and deepens the heal.
--
-- The private any flag is updateTile's scratch.
local Block = require("../../Block")
local BlockIndexer = require("../../../ai/BlockIndexer")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ConsumeItems = require("../../consumers/ConsumeItems")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Idle = require("../../../entities/Idle")
local LAccess = require("../../../logic/LAccess")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Lod = require("../../../graphics/Lod")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

-- Closer than this to where it goes, the light a projector gives is drawn the same.
local NEAR = 0.002
-- How many ticks before its charge is full a mender's rest ends.
local EARLY = 0.05

local MendProjector = setmetatable({}, Block)
MendProjector.__index = MendProjector

export type MendProjector = any

function MendProjector.construct(self: MendProjector, name: string)
	Block.construct(self, name)
	self.timerUse = self.timers
	self.timers += 1
	self.baseColor = Color.valueOf("84f491")
	self.phaseColor = self.baseColor
	self.topRegion = nil
	self.reload = 250
	self.range = 60
	self.healPercent = 12
	self.phaseBoost = 12
	self.phaseRangeBoost = 50
	self.useTime = 400
	self.mendSound = Sounds.healWave
	self.mendSoundVolume = f32(0.5)

	self.any = false

	self.solid = true
	self.update = true
	self.group = BlockGroup.projectors
	self.hasPower = true
	self.hasItems = true
	self.emitLight = true
	self.lightRadius = 50
	self.suppressable = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.flags = EnumSet.of(BlockFlag.blockRepair)
	self.drawCached = true
end

function MendProjector.new(name: string): MendProjector
	local self = setmetatable({}, MendProjector)
	MendProjector.construct(self, name)
	return self
end

function MendProjector.outputsItems(_self: MendProjector): boolean
	return false
end

function MendProjector.setStats(self: MendProjector)
	self.stats.timePeriod = self.useTime
	Block.setStats(self)

	self.stats:add(
		Stat.repairTime,
		Num.toInt(f32(f32(f32(100 / self.healPercent) * self.reload) / 60)),
		StatUnit.seconds
	)
	self.stats:add(Stat.range, f32(self.range / Vars.tilesize), StatUnit.blocks)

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
				f32(f32(self.phaseBoost + self.healPercent) / self.healPercent),
				self.phaseRangeBoost,
				cons.items
			)
		)
	end
end

local function always(): boolean
	return true
end

function MendProjector.drawPlace(self: MendProjector, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local cx, cy = x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset
	Drawf.dashCircle(cx, cy, self.range, self.baseColor)

	Vars.indexer:eachBlock(Vars.player.team, cx, cy, self.range, always, function(other: any)
		Drawf.selected(other, Tmp.c1:set(self.baseColor):aFloat(Mathf.absin(4, 1)))
	end)
end

-- Upstream's inner class MendBuild (Ranged).
local MendBuild: any = setmetatable({}, Building)
MendBuild.__index = MendBuild
MendProjector.MendBuild = MendBuild
MendProjector.buildClass = MendBuild

function MendBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.heat = 0
	self.charge = Mathf.random(block.reload)
	self.phaseHeat = 0
	self.smoothEfficiency = 0
end

function MendBuild.range(self: any): number
	return self.block.range
end

function MendBuild.updateTile(self: any)
	local block = self.block
	local canHeal = not self:checkSuppression()

	self.smoothEfficiency = Mathf.lerpDelta(self.smoothEfficiency, self.efficiency, f32(0.08))
	self.heat = Mathf.lerpDelta(self.heat, if self.efficiency > 0 and canHeal then 1 else 0, f32(0.08))
	self.charge = f32(self.charge + f32(self.heat * self:delta()))

	self.phaseHeat = Mathf.lerpDelta(self.phaseHeat, self.optionalEfficiency, f32(0.1))

	if self.optionalEfficiency > 0 and self:timer(block.timerUse, f32(block.useTime / self.timeScale)) and canHeal then
		self:consume()
	end

	if self.charge >= block.reload and canHeal then
		local realRange = f32(block.range + f32(self.phaseHeat * block.phaseRangeBoost))
		self.charge = 0

		block.any = false

		Vars.indexer:eachBlock(self, realRange, BlockIndexer.mendable, function(other: any)
			local percent = f32(block.healPercent + f32(self.phaseHeat * block.phaseBoost))
			other:heal(f32(f32(f32(other.maxHealth * percent) / 100) * self.efficiency))
			other:recentlyHealed();
			(Fx :: any).healBlockFull:at(other.x, other.y, other.block.size, block.baseColor, other.block)
			block.any = true
		end)

		if block.any then
			block.mendSound:at(self, f32(1 + Mathf.range(f32(0.1))), block.mendSoundVolume)
		end
	end
end

-- How long it only charges from here on, or 0 if it does more: what it draws by has to have all but come to where it goes.
local function charges(self: any): number
	local block, efficiency, boost = self.block, self.efficiency, self.optionalEfficiency
	local heat = if efficiency > 0 then 1 else 0
	if
		not self.enabled
		or self:isHealSuppressed()
		or math.abs(self.heat - heat) > NEAR
		or math.abs(self.smoothEfficiency - efficiency) > NEAR
		or math.abs(self.phaseHeat - boost) > NEAR
		or self.charge >= block.reload
	then
		return 0
	end
	local most = math.huge
	local rate = math.max(self.heat, heat) * self.timeScale
	if rate > 0 then
		most = (block.reload - self.charge) / rate
	end
	if boost > 0 then
		most = math.min(most, Idle.left(self, block.timerUse, block.useTime / self.timeScale))
	end
	-- a little sooner, for what is rounded on the way, but never 0
	return math.max(most - EARLY, 0.001)
end

-- Rests while it charges (Idle.luau).
function MendBuild.idleFor(self: any): number
	local most = charges(self)
	return if most > 0 then math.min(most, Idle.steady(self, false, true)) else 0
end

-- Its pulse, and the item that it uses up.
function MendBuild.lapse(self: any): number
	self:updateTile()
	return charges(self)
end

function MendBuild.catchUp(self: any, idle: any, from: number, to: number)
	local efficiency, scale = self.efficiency, self.timeScale
	self.smoothEfficiency = Idle.lerps(idle, self.smoothEfficiency, efficiency, f32(0.08), from, to)
	self.phaseHeat = Idle.lerps(idle, self.phaseHeat, self.optionalEfficiency, f32(0.1), from, to)
	self.heat, self.charge =
		Idle.charge(idle, self.heat, if efficiency > 0 then 1 else 0, f32(0.08), self.charge, scale, from, to)
end

function MendBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.progress then
		Idle.settled(self)
		return Mathf.clamp(f32(self.charge / self.block.reload))
	end
	return Building.sense(self, sensor)
end

function MendBuild.drawSelect(self: any)
	local block = self.block
	local realRange = f32(block.range + f32(self.phaseHeat * block.phaseRangeBoost))

	Vars.indexer:eachBlock(self, realRange, always, function(other: any)
		Drawf.selected(other, Tmp.c1:set(block.baseColor):aFloat(Mathf.absin(4, 1)))
	end)

	Drawf.dashCircle(self.x, self.y, realRange, block.baseColor)
end

function MendBuild.drawCached(self: any)
	Building.draw(self)
end

function MendBuild.draw(self: any)
	local block = self.block
	local f = f32(1 - f32(math.fmod(f32(Time.time / 100), 1)))

	if not Lod.l2 then
		return
	end

	Draw.color(block.baseColor, block.phaseColor, self.phaseHeat)
	Draw.alpha(f32(f32(f32(self.heat * Mathf.absin(Time.time, f32(50 / Mathf.PI2), 1)) * 0.5) * Lod.alpha2))
	Draw.rect(block.topRegion, self.x, self.y)
	Draw.alpha(Lod.alpha2)
	Lines.stroke((2 * f + 0.2) * self.heat)
	local half = block.size * Vars.tilesize / 2
	Lines.square(self.x, self.y, math.min(1 + (1 - f) * half, half))

	Draw.reset()
end

function MendBuild.drawLight(self: any)
	local block = self.block
	Drawf.light(
		self.x,
		self.y,
		block.lightRadius * self.smoothEfficiency,
		block.baseColor,
		f32(f32(0.7) * self.smoothEfficiency)
	)
end

function MendBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.heat)
	write:f(self.phaseHeat)
end

function MendBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.heat = read:f()
	self.phaseHeat = read:f()
end

-- Whether x is a MendProjector: its class, or a superclass of its class, is MendProjector.
function MendProjector.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MendProjector then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MendProjector
