--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/OverdriveProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats and the boost bar's slot; no building or drawing.

-- Speeds up every overdriveable allied block in range, on a reload cycle, with an optional item
-- booster that widens the range and strengthens the boost.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: OverdriveBuild comes with the buildings, and with it realBoost, which the boost
--     bar reads: setBars stores the bar under its name, and the bar itself errors until the UI lands,
--     as every bar does (Block's header).
--   - Rendering: drawPlace and the top region. The ambient sound is nil, as every sound is.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Color = require("../../../arc/graphics/Color")
local ConsumeItems = require("../../consumers/ConsumeItems")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Vars = require("../../../Vars")

local f32 = Num.f32

local OverdriveProjector = setmetatable({}, Block)
OverdriveProjector.__index = OverdriveProjector

export type OverdriveProjector = any

local function notPorted(what: string): never
	error(`OverdriveProjector: not yet ported ({what})`, 3)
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

function OverdriveProjector.drawPlace(
	_self: OverdriveProjector,
	_x: number,
	_y: number,
	_rotation: number,
	_valid: boolean
)
	notPorted("rendering")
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
