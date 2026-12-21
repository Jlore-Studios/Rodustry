--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/WallCrafter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats and the bar slot; no building or drawing.

-- A block that grinds its output out of the walls ahead of it: its building produces one
-- output every drillTime ticks at the facing walls' summed attribute, faster with a
-- liquid or item booster.
--
-- The translation: upstream's static idx (a draw counter its building resets) is the
-- module field of the name, and timerUse takes the timer index after Block's, as
-- Conduit's timerFlow does. output reads Items.sand when the constructor runs, so a
-- crafter made before the content loads holds nil, as LiquidStack's default does.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: WallCrafterBuild, upstream's inner class, comes with the buildings.
--   - The world: getEfficiency walks Vars.world's tiles ahead of the block, and
--     canPlaceOn and drawPlace read it. Rendering: drawPlanRegion, and the regions stay
--     nil; icons hands them back unset.
--   - Stats: setStats' booster lines read the bundle text, as Drill's do. UI: setBars' drill-speed bar is stored under its name, its
--     contents error, as every bar's do.
local Attribute = require("../../meta/Attribute")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Items = require("../../../content/Items")
local Num = require("../../../java/Num")
local ConsumeItems = require("../../consumers/ConsumeItems")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")

local f32 = Num.f32

local WallCrafter = setmetatable({}, Block)
WallCrafter.__index = WallCrafter

export type WallCrafter = any

WallCrafter.idx = 0

local function notPorted(what: string): never
	error(`WallCrafter: not yet ported ({what})`, 3)
end

function WallCrafter.construct(self: WallCrafter, name: string)
	Block.construct(self, name)
	self.topRegion = nil
	self.rotatorBottomRegion = nil
	self.rotatorRegion = nil

	-- Time to produce one item at 100% efficiency.
	self.drillTime = f32(150)
	-- How many times faster the drill will progress when boosted by liquid.
	self.liquidBoostIntensity = f32(1.6)
	-- Effect randomly played while drilling.
	self.updateEffect = Fx.mineWallSmall
	self.updateEffectChance = f32(0.02)
	self.rotateSpeed = f32(2)
	-- Attribute to check for wall output.
	self.attribute = Attribute.sand

	self.output = Items.sand

	self.boostItemUseTime = f32(120)
	-- How many times faster the drill will progress when boosted by items. Note: Using item
	-- and liquid boosters at once is not supported.
	self.itemBoostIntensity = f32(1.6)
	self.itemConsumer = nil
	self.hasLiquidBooster = false

	self.timerUse = self.timers
	self.timers += 1

	self.hasItems = true
	self.rotate = true
	self.update = true
	self.solid = true
	self.ignoreLineRotation = true
	self.regionRotated1 = 1

	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.flags = EnumSet.of(BlockFlag.drill)
end

function WallCrafter.new(name: string): WallCrafter
	local self = setmetatable({}, WallCrafter)
	WallCrafter.construct(self, name)
	return self
end

function WallCrafter.setBars(self: WallCrafter)
	Block.setBars(self)

	self:addBar("drillspeed", function(_entity: any): any
		return notPorted("UI")
	end)
end

function WallCrafter.setStats(self: WallCrafter)
	Block.setStats(self)

	self.stats:add(Stat.output, self.output)
	self.stats:add(Stat.tiles, StatValues.blocks(self.attribute, self.floating, 1, true, false))
	self.stats:add(Stat.drillSpeed, f32(60 / self.drillTime * self.size), StatUnit.itemsSecond)

	local consItems = self.itemConsumer ~= nil

	if consItems then
		self.stats.timePeriod = self.boostItemUseTime
	end

	if consItems and ConsumeItems.instanceOf(self.itemConsumer) then
		local coni = self.itemConsumer
		self.stats:remove(Stat.booster)
		self.stats:add(
			Stat.booster,
			StatValues.itemBoosters(
				"{0}" .. StatUnit.timesSpeed:localized(),
				self.stats.timePeriod,
				self.itemBoostIntensity,
				0,
				coni.items
			)
		)
	end

	if self.liquidBoostIntensity ~= 1 then
		local consBase = self:findConsumer(function(f: any): boolean
			return ConsumeLiquidBase.instanceOf(f) and f.booster
		end)
		if consBase ~= nil then
			self.stats:remove(Stat.booster)
			self.stats:add(
				Stat.booster,
				StatValues.speedBoosters(
					"{0}" .. StatUnit.timesSpeed:localized(),
					consBase.amount,
					self.liquidBoostIntensity,
					false,
					function(liquid: any): boolean
						return consBase:consumes(liquid)
					end
				)
			)
		end
	end
end

function WallCrafter.init(self: WallCrafter)
	Block.init(self)

	self.hasLiquidBooster = self:findConsumer(function(f: any): boolean
		return ConsumeLiquidBase.instanceOf(f) and f.booster
	end) ~= nil
end

function WallCrafter.outputsItems(_self: WallCrafter): boolean
	return true
end

function WallCrafter.rotatedOutput(_self: WallCrafter, _x: number, _y: number, _destination: any?): boolean
	return false
end

function WallCrafter.icons(self: WallCrafter): { any }
	return { self.region, self.topRegion }
end

function WallCrafter.drawPlanRegion(_self: WallCrafter, _plan: any, _list: any)
	notPorted("rendering")
end

function WallCrafter.drawPlace(_self: WallCrafter, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("World")
end

function WallCrafter.canPlaceOn(_self: WallCrafter, _tile: any, _team: any, _rotation: number): boolean
	return notPorted("World")
end

function WallCrafter.getEfficiency(
	_self: WallCrafter,
	_tx: number,
	_ty: number,
	_rotation: number,
	_ctile: ((any) -> ())?,
	_cpos: ((number, number) -> ())?
): number
	return notPorted("World")
end

-- Whether x is a WallCrafter: its class, or a superclass of its class, is WallCrafter.
function WallCrafter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == WallCrafter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return WallCrafter
