--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Pump.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but the language's.

-- A block that pumps the liquid floor under it: its building adds pumpAmount a tile a tick
-- of the one liquid its tiles all drop, and dumps it on.
--
-- The translation: a Tile is read through its ported methods (floor, getLinkedTilesAs), so
-- canPump and canPlaceOn are whole over a tile that has them; the Tiles come with the
-- world. setBars' addLiquidBar(a function of the building) is Block's addLiquidBarFunc.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DrawDefault = require("../../draw/DrawDefault")
local DrawMulti = require("../../draw/DrawMulti")
local DrawPumpLiquid = require("../../draw/DrawPumpLiquid")
local Env = require("../../meta/Env")
local Idle = require("../../../entities/Idle")
local LAccess = require("../../../logic/LAccess")
local LiquidBlock = require("../liquid/LiquidBlock")
local LiquidFlow = require("../liquid/LiquidFlow")
local Mathf = require("../../../arc/math/Mathf")
local Neighbors = require("../../../entities/Neighbors")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local f32 = Num.f32
local tilesize = Vars.tilesize

local Pump = setmetatable({}, LiquidBlock)
Pump.__index = Pump

export type Pump = any

function Pump.construct(self: Pump, name: string)
	LiquidBlock.construct(self, name)
	-- Pump amount per tile.
	self.pumpAmount = f32(0.2)
	-- Interval in-between item consumptions, if applicable.
	self.consumeTime = f32(60 * 5)
	self.warmupSpeed = f32(0.019)
	self.drawer = DrawMulti.new({ DrawDefault.new(), DrawPumpLiquid.new() })

	self.group = BlockGroup.liquids
	self.floating = true
	self.envEnabled = Env.terrestrial
end

function Pump.new(name: string): Pump
	local self = setmetatable({}, Pump)
	Pump.construct(self, name)
	return self
end

function Pump.setStats(self: Pump)
	Block.setStats(self)
	self.stats:add(Stat.output, f32(f32(f32(60 * self.pumpAmount) * self.size) * self.size), StatUnit.liquidSecond)
end

function Pump.drawPlace(self: Pump, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local tile = Vars.world:tile(x, y)

	if valid and tile ~= nil then
		local amount = 0
		local liquidDrop: any = nil

		for _, other in tile:getLinkedTilesAs(self, Block.tempTiles) do
			if self:canPump(other) then
				if liquidDrop ~= nil and other:floor().liquidDrop ~= liquidDrop then
					liquidDrop = nil
					break
				end
				liquidDrop = other:floor().liquidDrop
				amount = f32(amount + other:floor().liquidMultiplier)
			end
		end

		if liquidDrop ~= nil then
			local width = self:drawPlaceText(
				Core.bundle:formatFloat("bar.pumpspeed", f32(f32(amount * self.pumpAmount) * 60), 0),
				x,
				y,
				valid
			)
			local dx = x * tilesize + self.offset - width / 2 - 4
			local dy = y * tilesize + self.offset + self.size * tilesize / 2 + 5
			local s = Vars.iconSmall / 4
			local ratio = liquidDrop.fullIcon.width / liquidDrop.fullIcon.height
			Draw.mixcol(Color.darkGray, 1)
			Draw.rect(liquidDrop.fullIcon, dx, dy - 1, s * ratio, s)
			Draw.reset()
			Draw.rect(liquidDrop.fullIcon, dx, dy, s * ratio, s)
		end
	end
end

function Pump.load(self: Pump)
	Block.load(self)
	self.drawer:load(self)
end

function Pump.icons(self: Pump): { any }
	return self.drawer:finalIcons(self)
end

function Pump.canPlaceOn(self: Pump, tile: any, _team: any, _rotation: number): boolean
	if self:isMultiblock() then
		local last = nil
		for _, other in tile:getLinkedTilesAs(self, Block.tempTiles) do
			if other:floor().liquidDrop == nil then
				continue
			end
			if other:floor().liquidDrop ~= last and last ~= nil then
				return false
			end
			last = other:floor().liquidDrop
		end
		return last ~= nil
	else
		return self:canPump(tile)
	end
end

function Pump.setBars(self: Pump)
	Block.setBars(self)

	--replace dynamic output bar with own custom bar
	self:addLiquidBarFunc(function(build: any): any
		return build.liquidDrop
	end)
end

function Pump.canPump(_self: Pump, tile: any): boolean
	return tile ~= nil and tile:floor().liquidDrop ~= nil
end

-- Java's Pump.PumpBuild. Its fields warmup and totalProgress share their names with methods, so they are warmupField
-- and totalProgressField.
local LiquidBuild: any = LiquidBlock.LiquidBuild
local PumpBuild: any = setmetatable({}, LiquidBuild)
PumpBuild.__index = PumpBuild
Pump.PumpBuild = PumpBuild
Pump.buildClass = PumpBuild

function PumpBuild.construct(self: any, block: any)
	LiquidBuild.construct(self, block)
	self.warmupField = 0
	self.totalProgressField = 0
	self.consTimer = 0
	self.amount = 0
	self.liquidDrop = nil
end

function PumpBuild.draw(self: any)
	self.block.drawer:draw(self)
end

function PumpBuild.drawLight(self: any)
	LiquidBuild.drawLight(self)
	self.block.drawer:drawLight(self)
end

function PumpBuild.pickedUp(self: any)
	self.amount = 0
end

function PumpBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.efficiency then
		return if self:shouldConsume() then self.efficiency else 0
	end
	if sensor == LAccess.totalLiquids then
		return if self.liquidDrop == nil then 0 else self.liquids:get(self.liquidDrop)
	end
	return LiquidBuild.sense(self, sensor)
end

function PumpBuild.onProximityUpdate(self: any)
	LiquidBuild.onProximityUpdate(self)

	self.amount = 0
	self.liquidDrop = nil

	for _, other in self.tile:getLinkedTiles(Block.tempTiles) do
		if self.block:canPump(other) then
			self.liquidDrop = other:floor().liquidDrop
			self.amount = f32(self.amount + other:floor().liquidMultiplier)
		end
	end
end
Neighbors.own(PumpBuild.onProximityUpdate)

function PumpBuild.shouldConsume(self: any): boolean
	local liquidDrop = self.liquidDrop
	return liquidDrop ~= nil
		and self.liquids.liquids[liquidDrop.id + 1] < f32(self.block.liquidCapacity - f32(0.01))
		and self.enabled
end

function PumpBuild.updateTile(self: any)
	local block, liquids, liquidDrop = self.block, self.liquids, self.liquidDrop
	local efficiency, warmup = self.efficiency, self.warmupField
	if efficiency > 0 and liquidDrop ~= nil then
		local delta = self:delta()
		local maxPump = Num.min(
			f32(block.liquidCapacity - liquids.liquids[liquidDrop.id + 1]),
			f32(f32(self.amount * block.pumpAmount) * self:edelta())
		)
		liquids:add(liquidDrop, maxPump)

		--does nothing for most pumps, as those do not require items.
		self.consTimer = f32(self.consTimer + delta)
		if self.consTimer >= block.consumeTime then
			self:consume()
			self.consTimer %= 1
		end

		local target = if maxPump > f32(0.001) then 1 else 0
		if warmup ~= target then --from 1 to 1 is 1, and from 0 to 0 is 0
			warmup = Mathf.approachDelta(warmup, target, block.warmupSpeed)
			self.warmupField = warmup
		end
	elseif warmup ~= 0 then
		warmup = Mathf.approachDelta(warmup, 0, block.warmupSpeed)
		self.warmupField = warmup
	end

	self.totalProgressField = f32(self.totalProgressField + f32(warmup * Time.delta))

	if liquidDrop ~= nil then
		self:dumpLiquid(liquidDrop)
	end
end

-- It rests once it is full, or stands still, and nobody takes from it.
function PumpBuild.idleFor(self: any): number
	local liquidDrop = self.liquidDrop
	if
		not self.enabled
		or self.warmupField ~= 0
		or (liquidDrop ~= nil and (self.efficiency > 0 or not Idle.still(self, liquidDrop, 2)))
	then
		return 0
	end
	return Idle.steady(self)
end

-- Its update as LiquidFlow does it, while it only pumps.
function PumpBuild.flowFor(self: any): LiquidFlow.Flow?
	return if self.updateTile == PumpBuild.updateTile then LiquidFlow.ofPump(self) else nil
end

function PumpBuild.warmup(self: any): number
	Idle.settled(self)
	return self.warmupField
end

function PumpBuild.progress(self: any): number
	Idle.settled(self)
	return Mathf.clamp(f32(self.consTimer / self.block.consumeTime))
end

function PumpBuild.totalProgress(self: any): number
	Idle.settled(self)
	return self.totalProgressField
end

-- Whether x is a Pump: its class, or a superclass of its class, is Pump.
function Pump.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Pump then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Pump
