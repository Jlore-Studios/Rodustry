--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/WallCrafter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the bar's contents, the booster stats and the loading of its regions.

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
--   - The building: WallCrafterBuild is whole.
--     tests/productionreplay.luau holds it to Java, update by update.
--   - Rendering: the @Load regions are Block.load's to fill, which isn't ported. What is drawn with
--     them is whole, and tests/productiondraws.luau holds it to Java.
--   - Stats: setStats' booster lines read the bundle text, as Drill's do. UI: setBars' drill-speed bar is stored under its name, its
--     contents error, as every bar's do.
local Attribute = require("../../meta/Attribute")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local ConsumeItems = require("../../consumers/ConsumeItems")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Items = require("../../../content/Items")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Vars = require("../../../Vars")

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

function WallCrafter.drawPlanRegion(self: WallCrafter, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
end

function WallCrafter.drawPlace(self: WallCrafter, x: number, y: number, rotation: number, valid: boolean)
	local eff = self:getEfficiency(x, y, rotation, nil, nil)

	self:drawPlaceText(Core.bundle:formatFloat("bar.drillspeed", f32(f32(60 / self.drillTime) * eff), 2), x, y, valid)
end

function WallCrafter.canPlaceOn(self: WallCrafter, tile: any, _team: any, rotation: number): boolean
	return self:getEfficiency(tile.x, tile.y, rotation, nil, nil) > 0
end

function WallCrafter.getEfficiency(
	self: WallCrafter,
	tx: number,
	ty: number,
	rotation: number,
	ctile: ((any) -> ())?,
	cpos: ((number, number) -> ())?
): number
	local eff = 0
	local size = self.size
	local cornerX, cornerY, s = tx - Num.idiv(size - 1, 2), ty - Num.idiv(size - 1, 2), size

	for i = 0, size - 1 do
		local rx, ry = 0, 0

		if rotation == 0 then
			rx = cornerX + s
			ry = cornerY + i
		elseif rotation == 1 then
			rx = cornerX + i
			ry = cornerY + s
		elseif rotation == 2 then
			rx = cornerX - 1
			ry = cornerY + i
		elseif rotation == 3 then
			rx = cornerX + i
			ry = cornerY - 1
		end

		if cpos ~= nil then
			cpos(rx, ry)
		end

		local other = (Vars.world :: any):tile(rx, ry)
		if other ~= nil and other:solid() then
			local at = other:block().attributes:get(self.attribute)
			eff = f32(eff + at)
			if at > 0 and ctile ~= nil then
				ctile(other)
			end
		end
	end
	return eff
end

-- Java's WallCrafter.WallCrafterBuild. Its field warmup shares its name with a method, so it is warmupField.
local WallCrafterBuild: any = setmetatable({}, Building)
WallCrafterBuild.__index = WallCrafterBuild
WallCrafter.WallCrafterBuild = WallCrafterBuild
WallCrafter.buildClass = WallCrafterBuild

function WallCrafterBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.time = 0
	self.warmupField = 0
	self.totalTime = 0
	self.lastEfficiency = 0
end

function WallCrafterBuild.updateTile(self: any)
	local block = self.block
	Building.updateTile(self)

	local cons = self:shouldConsume()
	local itemValid = block.itemConsumer ~= nil and block.itemConsumer:efficiency(self) > 0

	self.warmupField = Mathf.approachDelta(self.warmupField, Mathf.num(self.efficiency > 0), f32(1 / 40))
	local dx, dy = f32(Geometry.d4x(self.rotation) * 0.5), f32(Geometry.d4y(self.rotation) * 0.5)

	local eff = f32(
		f32(
			block:getEfficiency(self.tile.x, self.tile.y, self.rotation, function(dest: any)
				--TODO make not chance based?
				if self.wasVisible and cons and Mathf.chanceDelta(f32(block.updateEffectChance * self.warmupField)) then
					local ex = f32(f32(dest:worldx() + Mathf.range(3)) - f32(dx * Vars.tilesize))
					block.updateEffect:at(
						ex,
						f32(f32(dest:worldy() + Mathf.range(3)) - f32(dy * Vars.tilesize)),
						dest:block().mapColor
					)
				end
			end, nil)
				* Mathf.lerp(
					1,
					block.liquidBoostIntensity,
					if block.hasLiquidBooster then self.optionalEfficiency else 0
				)
		) * (if itemValid then block.itemBoostIntensity else 1)
	)

	if
		itemValid
		and f32(eff * self.efficiency) > 0
		and self:timer(block.timerUse, f32(block.boostItemUseTime / self.timeScale))
	then
		self:consume()
	end

	self.lastEfficiency = f32(f32(eff * self.timeScale) * self.efficiency)

	if cons then
		self.time = f32(self.time + f32(self:edelta() * eff))
		if self.time >= block.drillTime then
			self:offload(block.output)
			self.time = math.fmod(self.time, block.drillTime)
		end
	end

	self.totalTime = f32(self.totalTime + f32(f32(self:edelta() * self.warmupField) * (if eff <= 0 then 0 else 1)))

	if self:timer(block.timerDump, f32(block.dumpTime / self.timeScale)) then
		self:dump(block.output)
	end
end

function WallCrafterBuild.shouldConsume(self: any): boolean
	return self.items:get(self.block.output) < self.block.itemCapacity
end

function WallCrafterBuild.draw(self: any)
	local block = self.block
	local tilesize = Vars.tilesize
	--TODO draw spinner drill thingies
	Draw.rect(block.region, self.x, self.y)
	Draw.rect(block.topRegion, self.x, self.y, self:rotdeg())
	local ds = f32(0.6)
	local dx, dy = Geometry.d4x(self.rotation) * ds, Geometry.d4y(self.rotation) * ds

	local bs = if self.rotation == 0 or self.rotation == 3 then 1 else -1
	local idx = 0
	block:getEfficiency(self.tile.x, self.tile.y, self.rotation, nil, function(cx: number, cy: number)
		local sign = if idx >= Num.idiv(block.size, 2) and Num.imod(block.size, 2) == 0 then -1 else 1
		idx += 1
		local vx, vy = (cx - dx) * tilesize, (cy - dy) * tilesize
		Draw.z(Layer.blockOver)
		Draw.rect(block.rotatorBottomRegion, vx, vy, f32(self.totalTime * block.rotateSpeed) * sign * bs)
		Draw.rect(block.rotatorRegion, vx, vy)
	end)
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
