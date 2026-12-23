--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/BaseTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The base of every turret: a range, a rotation speed and an optional coolant consumer.
--
-- The building's float rotation hides Building's int one in Java. Here it is rotationField, and rotation stays Building's.
-- init gives the dumped consumers their classes first (Block.convertConsumers), since the coolant lookup
-- reads them before Block's init runs; upstream's are born instances.
local Bar = require("../../../../ui/Bar")
local Core: any = require("../../../../arc/Core")
local Block = require("../../../Block")
local BlockStatus = require("../../../meta/BlockStatus")
local Building: any = require("../../../../entities/Building")
local BlockFlag = require("../../../meta/BlockFlag")
local BlockGroup = require("../../../meta/BlockGroup")
local ConsumeCoolant = require("../../../consumers/ConsumeCoolant")
local Drawf = require("../../../../graphics/Drawf")
local EnumSet = require("../../../../arc/struct/EnumSet")
local Fx = require("../../../../content/Fx")
local Mathf = require("../../../../arc/math/Mathf")
local Num = require("../../../../java/Num")
local Pal = require("../../../../graphics/Pal")
local Ranged = require("../../../../logic/Ranged")
local RotBlock = require("../../RotBlock")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local TargetPriority = require("../../../../entities/TargetPriority")
local Vars = require("../../../../Vars")

local f32 = Num.f32

local BaseTurret = setmetatable({}, Block)
BaseTurret.__index = BaseTurret

export type BaseTurret = any

function BaseTurret.construct(self: BaseTurret, name: string)
	Block.construct(self, name)
	self.range = 80
	self.placeOverlapMargin = 8 * 7
	self.rotateSpeed = 5
	self.fogRadiusMultiplier = 1
	self.disableOverlapCheck = false
	-- How much time to start shooting after placement.
	self.activationTime = 0

	-- Effect displayed when coolant is used.
	self.coolEffect = Fx.fuelburn
	-- How much reload is lowered by for each unit of liquid of heat capacity.
	self.coolantMultiplier = 5
	-- If not null, this consumer will be used for coolant.
	self.coolant = nil

	self.update = true
	self.solid = true
	self.outlineIcon = true
	self.attacks = true
	self.priority = TargetPriority.turret
	self.group = BlockGroup.turrets
	self.flags = EnumSet.of(BlockFlag.turret)
end

function BaseTurret.new(name: string): BaseTurret
	local self = setmetatable({}, BaseTurret)
	BaseTurret.construct(self, name)
	return self
end

function BaseTurret.init(self: BaseTurret)
	self:convertConsumers()

	if self.coolant == nil then
		self.coolant = self:findConsumer(function(c: any): boolean
			return ConsumeCoolant.instanceOf(c)
		end)
	end

	self:checkInitCoolant()

	if not self.disableOverlapCheck then
		self.placeOverlapRange = Num.max(self.placeOverlapRange, f32(self.range + self.placeOverlapMargin))
	end
	self.fogRadius =
		math.max(Mathf.round(f32(f32(self.range / Vars.tilesize) * self.fogRadiusMultiplier)), self.fogRadius)
	Block.init(self)
end

function BaseTurret.reinitializeConsumers(self: BaseTurret)
	self:checkInitCoolant()

	Block.reinitializeConsumers(self)
end

-- Package-private upstream.
function BaseTurret.checkInitCoolant(self: BaseTurret)
	if self.coolant ~= nil then
		self.coolant.update = false
		self.coolant.booster = true
		self.coolant.optional = true

		-- json parsing does not add to consumes
		if not self:hasConsumer(self.coolant) then
			self:consume(self.coolant)
		end
	end
end

function BaseTurret.drawPlace(self: BaseTurret, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local centerX, centerY = x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset
	Drawf.dashCircle(centerX, centerY, self.range, Pal.placing)

	if self.fogRadiusMultiplier < f32(0.99) and (Vars :: any).state.rules.fog then
		Drawf.dashCircle(centerX, centerY, self.range * self.fogRadiusMultiplier, Pal.lightishGray)
	end
end

function BaseTurret.setStats(self: BaseTurret)
	Block.setStats(self)

	self.stats:add(Stat.shootRange, f32(self.range / Vars.tilesize), StatUnit.blocks)
	if self.activationTime > 0 then
		self.stats:add(Stat.activationTime, f32(self.activationTime / 60), StatUnit.seconds)
	end
end

function BaseTurret.setBars(self: BaseTurret)
	Block.setBars(self)

	if self.activationTime > 0 then
		self:addBar("activationtimer", function(entity: any): any
			return Bar.new(function(): string
				return if entity.activationTimer > 0
					then Core.bundle:format("bar.activationtimer", { Mathf.ceil(f32(entity.activationTimer / 60)) })
					else Core.bundle:get("bar.activated")
			end, function(): any
				return if entity.activationTimer > 0 then Pal.lightOrange else Pal.techBlue
			end, function(): number
				return f32(1 - f32(entity.activationTimer / self.activationTime))
			end)
		end)
	end
end

-- Upstream's inner class BaseTurretBuild (Ranged, RotBlock).
local BaseTurretBuild: any = setmetatable({}, Building)
BaseTurretBuild.__index = BaseTurretBuild
BaseTurret.BaseTurretBuild = BaseTurretBuild
BaseTurret.buildClass = BaseTurretBuild
BaseTurretBuild[Ranged :: any] = true
BaseTurretBuild[RotBlock :: any] = true

function BaseTurretBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.rotationField = 90
	self.activationTimer = 0
end

function BaseTurretBuild.placed(self: any)
	Building.placed(self)
	self.activationTimer = self.block.activationTime
end

function BaseTurretBuild.range(self: any): number
	return self.block.range
end

function BaseTurretBuild.buildRotation(self: any): number
	return self.rotationField
end

function BaseTurretBuild.drawSelect(self: any)
	Drawf.dashCircle(self.x, self.y, self:range(), self.team.color)
end

function BaseTurretBuild.estimateDps(_self: any): number
	return 0
end

function BaseTurretBuild.status(self: any): any
	return if self.activationTimer <= 0 then Building.status(self) else BlockStatus.inactive
end

-- Whether x is a BaseTurret: its class, or a superclass of its class, is BaseTurret.
function BaseTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BaseTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BaseTurret
