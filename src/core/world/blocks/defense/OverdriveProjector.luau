--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/OverdriveProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering and the boost bar's contents.

-- Speeds up every overdriveable allied block in range, on a reload cycle, with an optional item
-- booster that widens the range and strengthens the boost.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (drawPlace, and
-- the building's draws; the top region stays nil) and UI (setBars stores the boost bar under its name, and the bar
-- itself errors, as every bar does). The ambient sound is nil, as every sound is.
local Block = require("../../Block")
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
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local OverdriveProjector = setmetatable({}, Block)
OverdriveProjector.__index = OverdriveProjector

export type OverdriveProjector = any

local function notPorted(what: string): never
	error(`OverdriveProjector: not yet ported ({what})`, 3)
end

-- The block indexer, which a game with a world has.
local function indexer(): any
	local found: any = Vars.indexer
	if found == nil then
		return notPorted("Vars.indexer")
	end
	return found
end

-- Marks a block the OverdriveProjector reaches.
local function drawSelected(self: OverdriveProjector, other: any)
	Drawf.selected(other, Tmp.c1:set(self.baseColor):aFloat(Mathf.absin(4, 1)))
end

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
	self.ambientSound = nil -- Sounds.loopCircuit (sounds aren't ported)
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

function OverdriveProjector.drawPlace(self: OverdriveProjector, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local centerX, centerY = x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset
	Drawf.dashCircle(centerX, centerY, self.range, self.baseColor)

	indexer():eachBlock((Vars :: any).player:team(), centerX, centerY, self.range, function(other: any): boolean
		return other.block.canOverdrive
	end, function(other: any)
		drawSelected(self, other)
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
	self:addBar("boost", function(_entity: any): any
		return notPorted("UI")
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
	Drawf.light(self.x, self.y, block.lightRadius * self.smoothEfficiency, block.baseColor, 0.7 * self.smoothEfficiency)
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
		indexer():eachBlock(self, realRange, function(other: any): boolean
			return other.block.canOverdrive
		end, function(other: any)
			other:applyBoost(self:realBoost(), f32(block.reload + 1))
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

function OverdriveBuild.realBoost(self: any): number
	local block = self.block
	return f32(f32(block.speedBoost + f32(self.phaseHeat * block.speedBoostPhase)) * self.efficiency)
end

function OverdriveBuild.drawSelect(self: any)
	local block = self.block
	local realRange = f32(block.range + f32(self.phaseHeat * block.phaseRangeBoost))

	indexer():eachBlock(self, realRange, function(other: any): boolean
		return other.block.canOverdrive
	end, function(other: any)
		drawSelected(block, other)
	end)

	Drawf.dashCircle(self.x, self.y, realRange, block.baseColor)
end

function OverdriveBuild.draw(self: any)
	Building.draw(self)

	if not Lod.l2 then
		return
	end

	local block, x, y = self.block, self.x, self.y
	local f = 1 - (Time.time / 100) % 1

	Draw.color(block.baseColor, block.phaseColor, self.phaseHeat)
	Draw.alpha(self.heat * Mathf.absin(Time.time, 50 / Mathf.PI2, 1) * 0.5 * Lod.alpha2)
	Draw.rect(block.topRegion, x, y)
	Draw.alpha(Lod.alpha2)
	Lines.stroke((2 * f + 0.1) * self.heat)

	local r = math.max(0, Mathf.clamp(2 - f * 2) * block.size * Vars.tilesize / 2 - f - 0.2)
	local w = Mathf.clamp(0.5 - f) * block.size * Vars.tilesize
	Lines.beginLine()
	for i = 0, 3 do
		local p = Geometry.d4(i)
		Lines.linePoint(x + p.x * r + p.y * w, y + p.y * r - p.x * w)
		if f < 0.5 then
			Lines.linePoint(x + p.x * r - p.y * w, y + p.y * r + p.x * w)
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
