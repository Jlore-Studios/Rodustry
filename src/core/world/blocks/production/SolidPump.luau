--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/SolidPump.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a building's warmup is warmupField.

-- A pump that makes its result liquid from solid ground, faster where the ground carries
-- its attribute: its building adds result at a rate over the valid tiles under it.
--
-- The translation: a Tile is read through its ported methods, as Pump's are, and a floor's
-- attributes are its Attributes (Attributes.get). result reads Liquids.water when the
-- constructor runs, so a pump made before the content loads holds nil, as LiquidStack's
-- default does.
local Bar = require("../../../ui/Bar") :: any
local Block = require("../../Block")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Idle = require("../../../entities/Idle")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local LiquidFlow = require("../liquid/LiquidFlow")
local Liquids = require("../../../content/Liquids")
local Mathf = require("../../../arc/math/Mathf")
local Neighbors = require("../../../entities/Neighbors")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal") :: any
local Pump = require("./Pump")
local Stat = require("../../meta/Stat")
local Time = require("../../../arc/util/Time")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local SolidPump = setmetatable({}, Pump)
SolidPump.__index = SolidPump

export type SolidPump = any

function SolidPump.construct(self: SolidPump, name: string)
	Pump.construct(self, name)
	self.result = Liquids.water
	self.updateEffect = Fx.none
	self.updateEffectChance = f32(0.02)
	self.rotateSpeed = f32(1)
	self.baseEfficiency = f32(1)
	-- Attribute that is checked when calculating output.
	self.attribute = nil

	self.rotatorRegion = nil

	self.hasPower = true
	--only supports ground by default
	self.envEnabled = Env.terrestrial
end

function SolidPump.new(name: string): SolidPump
	local self = setmetatable({}, SolidPump)
	SolidPump.construct(self, name)
	return self
end

function SolidPump.drawPlace(self: SolidPump, x: number, y: number, _rotation: number, valid: boolean)
	self:drawPotentialLinks(x, y)

	if self.attribute ~= nil then
		local sum = f32(f32(self:sumAttribute(self.attribute, x, y) / self.size) / self.size)
		local efficiency = Num.max(f32(sum + f32(self:percentSolid(x, y) * self.baseEfficiency)), 0)
		self:drawPlaceText(Core.bundle:format("bar.efficiency", { Num.roundLong(f32(efficiency * 100)) }), x, y, valid)
	end
end

function SolidPump.setBars(self: SolidPump)
	Pump.setBars(self)
	self:addBar("efficiency", function(entity: any): any
		return Bar.new(function(): string
			return Core.bundle:formatFloat("bar.pumpspeed", f32(entity.lastPump * 60), 1)
		end, function(): any
			return Pal.ammo
		end, function(): number
			return f32(entity.warmupField * entity.efficiency)
		end)
	end)
end

function SolidPump.setStats(self: SolidPump)
	Pump.setStats(self)

	self.stats:remove(Stat.output)
	self.stats:add(Stat.output, self.result, f32(60 * self.pumpAmount), true)
	if self.attribute ~= nil then
		self.stats:add(
			if self.baseEfficiency > f32(0.0001) then Stat.affinities else Stat.tiles,
			self.attribute,
			self.floating,
			1,
			self.baseEfficiency <= f32(0.001)
		)
	end
end

function SolidPump.canPlaceOn(self: SolidPump, tile: any, _team: any, _rotation: number): boolean
	local sum = f32(0)
	for _, t in tile:getLinkedTilesAs(self, Block.tempTiles) do
		sum = f32(
			sum
				+ if self:canPump(t)
					then f32(
						self.baseEfficiency
							+ if self.attribute ~= nil then t:floor().attributes:get(self.attribute) else 0
					)
					else 0
		)
	end
	return sum > f32(0.00001)
end

function SolidPump.outputsItems(_self: SolidPump): boolean
	return false
end

function SolidPump.canPump(_self: SolidPump, tile: any): boolean
	return tile ~= nil and not tile:floor().isLiquid
end

function SolidPump.icons(self: SolidPump): { any }
	return { self.region, self.rotatorRegion, self.topRegion }
end

-- Java's SolidPump.SolidPumpBuild.
--
-- It declares a warmup field of its own, which hides PumpBuild's: this one moves, and the warmup() and totalProgress()
-- it inherits read PumpBuild's, which stay 0. This one is warmupField, as a class's own warmup field is everywhere, and
-- PumpBuild's is pumpWarmup, which warmup() is overridden to read.
local PumpBuild: any = Pump.PumpBuild
local SolidPumpBuild: any = setmetatable({}, PumpBuild)
SolidPumpBuild.__index = SolidPumpBuild
SolidPump.SolidPumpBuild = SolidPumpBuild
SolidPump.buildClass = SolidPumpBuild

function SolidPumpBuild.construct(self: any, block: any)
	PumpBuild.construct(self, block)
	self.pumpWarmup = 0
	self.warmupField = 0
	self.pumpTime = 0
	self.boost = 0
	self.validTiles = 0
	self.lastPump = 0
end

function SolidPumpBuild.drawCracks(_self: any) end

function SolidPumpBuild.pickedUp(self: any)
	self.boost = 0
	self.validTiles = 0
end

function SolidPumpBuild.draw(self: any)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)
	Draw.z(Layer.blockCracks)
	PumpBuild.drawCracks(self)
	Draw.z(Layer.blockAfterCracks)

	Drawf.liquid(
		block.liquidRegion,
		self.x,
		self.y,
		self.liquids:get(block.result) / block.liquidCapacity,
		block.result.color
	)
	Drawf.spinSprite(block.rotatorRegion, self.x, self.y, self.pumpTime * block.rotateSpeed)
	Draw.rect(block.topRegion, self.x, self.y)
end

function SolidPumpBuild.shouldConsume(self: any): boolean
	local block = self.block
	return self.liquids.liquids[block.result.id + 1] < f32(block.liquidCapacity - f32(0.01))
end

function SolidPumpBuild.updateTile(self: any)
	local block = self.block
	local result, attribute = block.result, block.attribute
	self.liquidDrop = result

	-- each asked once
	local delta, efficiency = self:delta(), self.efficiency
	local warmup, liquids, capacity = self.warmupField, self.liquids, block.liquidCapacity
	local typeLiquid = liquids.liquids[result.id + 1]
	if efficiency > 0 and typeLiquid < f32(capacity - f32(0.001)) then
		local fraction =
			Num.max(f32(f32(self.validTiles + self.boost) + (if attribute == nil then 0 else attribute:env())), 0)
		local maxPump =
			Num.min(f32(capacity - typeLiquid), f32(f32(f32(block.pumpAmount * delta) * fraction) * efficiency))
		liquids:add(result, maxPump)
		self.lastPump = f32(maxPump / Time.delta)
		if warmup ~= 1 then --from 1 to 1 is 1
			warmup = Mathf.lerpDelta(warmup, 1, f32(0.02))
			self.warmupField = warmup
		end
		if Mathf.chance(f32(delta * block.updateEffectChance)) then
			block.updateEffect:at(
				f32(self.x + Mathf.range(f32(block.size * 2))),
				f32(self.y + Mathf.range(f32(block.size * 2)))
			)
		end
	else
		if warmup ~= 0 then --from 0 to 0 is 0
			warmup = Mathf.lerpDelta(warmup, 0, f32(0.02))
			self.warmupField = warmup
		end
		self.lastPump = 0
	end

	self.pumpTime = f32(self.pumpTime + f32(warmup * self:edelta()))

	self:dumpLiquid(result)
end

function SolidPumpBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.efficiency then
		return f32(f32(self.validTiles + self.boost) * self.efficiency)
	end
	return PumpBuild.sense(self, sensor)
end

function SolidPumpBuild.idleFor(self: any): number
	-- What it cools down by goes by itself, and nothing else goes by that without efficiency.
	if not self.enabled or self.efficiency > 0 or not Idle.still(self, self.block.result, 2) then
		return 0
	end
	return Idle.steady(self)
end

function SolidPumpBuild.flowFor(self: any): LiquidFlow.Flow?
	return if self.updateTile == SolidPumpBuild.updateTile then LiquidFlow.ofSolidPump(self) else nil
end

function SolidPumpBuild.catchUp(self: any, idle: any, from: number, to: number)
	self.warmupField = Idle.lerps(idle, self.warmupField, 0, f32(0.02), from, to)
end

function SolidPumpBuild.onProximityUpdate(self: any)
	-- upstream's super.onProximityAdded(), not onProximityUpdate()
	PumpBuild.onProximityAdded(self)

	local block, tile = self.block, self.tile
	self.boost = f32(f32(block:sumAttribute(block.attribute, tile.x, tile.y) / block.size) / block.size)
	self.validTiles = 0
	for _, other in tile:getLinkedTiles(Block.tempTiles) do
		if block:canPump(other) then
			self.validTiles = f32(self.validTiles + f32(block.baseEfficiency / (block.size * block.size)))
		end
	end
end
Neighbors.again(SolidPumpBuild.onProximityUpdate)

-- Not in upstream: PumpBuild's own warmup() reads the field this class hides.
function SolidPumpBuild.warmup(self: any): number
	return self.pumpWarmup
end

function SolidPumpBuild.typeLiquid(self: any): number
	return self.liquids:get(self.block.result)
end

-- Whether x is a SolidPump: its class, or a superclass of its class, is SolidPump.
function SolidPump.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SolidPump then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SolidPump
