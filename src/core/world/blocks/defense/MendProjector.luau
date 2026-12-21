--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/MendProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and setStats; no building or drawing.

-- Heals every damaged allied block in range by a percent of its health, on a reload cycle, with an
-- optional item booster that widens the range and deepens the heal.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: MendBuild comes with the buildings. The private any flag is its scratch: a heal
--     cycle sets it, and the sound plays when it did. The mend sound is nil, as every sound is.
--   - Rendering: drawPlace and the top region. Stats: setStats' booster line reads
--     StatUnit.timesSpeed's bundle text beside an item consumer, so it errors there.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Color = require("../../../arc/graphics/Color")
local ConsumeItems = require("../../consumers/ConsumeItems")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Vars = require("../../../Vars")

local f32 = Num.f32

local MendProjector = setmetatable({}, Block)
MendProjector.__index = MendProjector

export type MendProjector = any

local function notPorted(what: string): never
	error(`MendProjector: not yet ported ({what})`, 3)
end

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
	self.mendSound = nil -- Sounds.healWave (sounds aren't ported)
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

function MendProjector.drawPlace(_self: MendProjector, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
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
