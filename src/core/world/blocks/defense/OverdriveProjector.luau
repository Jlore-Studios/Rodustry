--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/OverdriveProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Speeds up every overdriveable allied block in range, on a reload cycle, with an optional item
-- booster that widens the range and strengthens the boost.
local Bar = require("../../../ui/Bar")
local Core: any = require("../../../arc/Core")
local Pal = require("../../../graphics/Pal")
local Block = require("../../Block")
local BlockIndexer = require("../../../ai/BlockIndexer")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ConsumeItems = require("../../consumers/ConsumeItems")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Lod = require("../../../graphics/Lod")
local Idle = require("../../../entities/Idle")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

-- What is this close to its end may be drawn as if it was there.
local NEAR = 0.001
-- How many ticks before its charge is full, or its items are used up, its rest ends.
local EARLY = 0.05

local OverdriveProjector = setmetatable({}, Block)
OverdriveProjector.__index = OverdriveProjector

export type OverdriveProjector = any

function OverdriveProjector.construct(self: OverdriveProjector, name: string)
	Block.construct(self, name)
	self.topRegion = nil
	self.reload = 60
	self.range = 80
	self.speedBoost = f32(1.5)
	self.speedBoostPhase = f32(0.75)
	self.useTime = 400
	self.phaseRangeBoost = 20
	self.hasBoost = true
	self.baseColor = Color.valueOf("feb380")
	self.phaseColor = Color.valueOf("ffd59e")

	self.solid = true
	self.update = true
	self.group = BlockGroup.projectors
	self.hasPower = true
	self.hasItems = true
	self.canOverdrive = false
	self.emitLight = true
	self.lightRadius = 50
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.ambientSound = Sounds.loopCircuit
	self.ambientSoundVolume = f32(0.13)
end

function OverdriveProjector.new(name: string): OverdriveProjector
	local self = setmetatable({}, OverdriveProjector)
	OverdriveProjector.construct(self, name)
	return self
end

function OverdriveProjector.outputsItems(_self: OverdriveProjector): boolean
	return false
end

local boostable = BlockIndexer.boostable

function OverdriveProjector.drawPlace(self: OverdriveProjector, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local cx, cy = x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset
	Drawf.dashCircle(cx, cy, self.range, self.baseColor)

	Vars.indexer:eachBlock(Vars.player.team, cx, cy, self.range, boostable, function(other: any)
		Drawf.selected(other, Tmp.c1:set(self.baseColor):aFloat(Mathf.absin(4, 1)))
	end)
end

function OverdriveProjector.setStats(self: OverdriveProjector)
	self.stats.timePeriod = self.useTime
	Block.setStats(self)

	self.stats:add(Stat.speedIncrease, "+" .. Num.toInt(f32(f32(self.speedBoost * 100) - 100)) .. "%")
	self.stats:add(Stat.range, f32(self.range / Vars.tilesize), StatUnit.blocks)
	self.stats:add(Stat.productionTime, f32(self.useTime / 60), StatUnit.seconds)

	local items = if self.hasBoost
		then self:findConsumer(function(f: any): boolean
			return ConsumeItems.instanceOf(f)
		end)
		else nil
	if items ~= nil then
		self.stats:remove(Stat.booster)
		self.stats:add(
			Stat.booster,
			StatValues.itemBoosters(
				"+{0}%",
				self.stats.timePeriod,
				f32(self.speedBoostPhase * 100),
				self.phaseRangeBoost,
				items.items
			)
		)
	end
end

function OverdriveProjector.setBars(self: OverdriveProjector)
	Block.setBars(self)
	self:addBar("boost", function(entity: any): any
		return Bar.new(function(): string
			return Core.bundle:format(
				"bar.boost",
				{ Mathf.round(Num.max(f32(f32(entity:realBoost() * 100) - 100), 0)) }
			)
		end, function(): any
			return Pal.accent
		end, function(): number
			return f32(
				entity:realBoost()
					/ (if self.hasBoost then f32(self.speedBoost + self.speedBoostPhase) else self.speedBoost)
			)
		end)
	end)
end

-- Upstream's inner class OverdriveBuild (Ranged).
local OverdriveBuild: any = setmetatable({}, Building)
OverdriveBuild.__index = OverdriveBuild
OverdriveProjector.OverdriveBuild = OverdriveBuild
OverdriveProjector.buildClass = OverdriveBuild

function OverdriveBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.heat = 0
	self.charge = Mathf.random(block.reload)
	self.phaseHeat = 0
	self.smoothEfficiency = 0
	self.useProgress = 0
end

function OverdriveBuild.range(self: any): number
	return self.block.range
end

function OverdriveBuild.drawLight(self: any)
	local block = self.block
	Drawf.light(
		self.x,
		self.y,
		block.lightRadius * self.smoothEfficiency,
		block.baseColor,
		f32(f32(0.7) * self.smoothEfficiency)
	)
end

function OverdriveBuild.updateTile(self: any)
	local block = self.block
	self.smoothEfficiency = Mathf.lerpDelta(self.smoothEfficiency, self.efficiency, f32(0.08))
	self.heat = Mathf.lerpDelta(self.heat, if self.efficiency > 0 then 1 else 0, f32(0.08))
	self.charge = f32(self.charge + f32(self.heat * Time.delta))

	if block.hasBoost then
		self.phaseHeat = Mathf.lerpDelta(self.phaseHeat, self.optionalEfficiency, f32(0.1))
	end

	if self.charge >= block.reload then
		local realRange = f32(block.range + f32(self.phaseHeat * block.phaseRangeBoost))

		self.charge = 0
		local boost, duration = self:realBoost(), f32(block.reload + 1)
		Vars.indexer:eachBlock(self, realRange, boostable, function(other: any)
			other:applyBoost(boost, duration)
		end)
	end

	if self.efficiency > 0 then
		self.useProgress = f32(self.useProgress + self:delta())
	end

	if self.useProgress >= block.useTime then
		self:consume()
		self.useProgress = math.fmod(self.useProgress, block.useTime)
	end
end

-- How long it only charges and uses its items from here on, or 0 if it does more.
local function charges(self: any): number
	local block, efficiency = self.block, self.efficiency
	local heat = if efficiency > 0 then 1 else 0
	if
		getmetatable(self).updateTile ~= OverdriveBuild.updateTile
		or not self.enabled
		or math.abs(self.heat - heat) > NEAR
		or math.abs(self.smoothEfficiency - efficiency) > NEAR
		or (block.hasBoost and math.abs(self.phaseHeat - self.optionalEfficiency) > NEAR)
		or self.charge >= block.reload
		or self.useProgress >= block.useTime
	then
		return 0
	end
	local most = math.huge
	local rate = math.max(self.heat, heat)
	if rate > 0 then
		most = (block.reload - self.charge) / rate
	end
	if efficiency > 0 then
		most = math.min(most, (block.useTime - self.useProgress) / self.timeScale)
	end
	-- a little sooner, for what is rounded on the way, but never 0
	return math.max(most - EARLY, 0.001)
end

-- Until it is charged, or takes the next items.
function OverdriveBuild.idleFor(self: any): number
	local most = charges(self)
	return if most > 0 then math.min(most, Idle.steady(self, false, true)) else 0
end

-- Its boost of those around it, and the items that it uses up.
function OverdriveBuild.lapse(self: any): number
	self:updateTile()
	return charges(self)
end

function OverdriveBuild.catchUp(self: any, idle: any, from: number, to: number)
	local efficiency = self.efficiency
	self.smoothEfficiency = Idle.lerps(idle, self.smoothEfficiency, efficiency, f32(0.08), from, to)
	if self.block.hasBoost then
		self.phaseHeat = Idle.lerps(idle, self.phaseHeat, self.optionalEfficiency, f32(0.1), from, to)
	end
	self.heat, self.charge =
		Idle.charge(idle, self.heat, if efficiency > 0 then 1 else 0, f32(0.08), self.charge, 1, from, to)
	if efficiency > 0 then
		self.useProgress = Idle.counter(idle, self.useProgress, math.huge, self.timeScale, 1, from, to)
	end
end

function OverdriveBuild.realBoost(self: any): number
	local block = self.block
	return f32(f32(block.speedBoost + f32(self.phaseHeat * block.speedBoostPhase)) * self.efficiency)
end

function OverdriveBuild.drawSelect(self: any)
	local block = self.block
	local realRange = f32(block.range + f32(self.phaseHeat * block.phaseRangeBoost))

	Vars.indexer:eachBlock(self, realRange, boostable, function(other: any)
		Drawf.selected(other, Tmp.c1:set(block.baseColor):aFloat(Mathf.absin(4, 1)))
	end)

	Drawf.dashCircle(self.x, self.y, realRange, block.baseColor)
end

function OverdriveBuild.draw(self: any)
	Building.draw(self)

	if not Lod.l2 then
		return
	end

	local block = self.block
	local f = f32(1 - f32(math.fmod(f32(Time.time / 100), 1)))

	Draw.color(block.baseColor, block.phaseColor, self.phaseHeat)
	Draw.alpha(f32(f32(f32(self.heat * Mathf.absin(Time.time, f32(50 / Mathf.PI2), 1)) * 0.5) * Lod.alpha2))
	Draw.rect(block.topRegion, self.x, self.y)
	Draw.alpha(Lod.alpha2)
	Lines.stroke((2 * f + 0.1) * self.heat)

	local across = block.size * Vars.tilesize
	local r = math.max(0, Mathf.clamp(2 - f * 2) * across / 2 - f - 0.2)
	local w = Mathf.clamp(0.5 - f) * across
	Lines.beginLine()
	for i = 0, 3 do
		local d = Geometry.d4(i)
		Lines.linePoint(self.x + d.x * r + d.y * w, self.y + d.y * r - d.x * w)
		if f < 0.5 then
			Lines.linePoint(self.x + d.x * r - d.y * w, self.y + d.y * r + d.x * w)
		end
	end
	Lines.endLine(true)

	Draw.reset()
end

function OverdriveBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.heat)
	write:f(self.phaseHeat)
end

function OverdriveBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.heat = read:f()
	self.phaseHeat = read:f()
end

-- Whether x is an OverdriveProjector: its class, or a superclass of its class, is OverdriveProjector.
function OverdriveProjector.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == OverdriveProjector then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return OverdriveProjector
