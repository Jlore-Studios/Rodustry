--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ShockwaveTower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- Emits a damaging shockwave at enemy bullets in range: each bullet loses wave damage, split past
-- falloffCount bullets, and dies if that covers its own.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (drawPlace, and the
-- building's draws; the heat region stays nil). The shoot sound is nil, as every sound is, but its random pitch is still
-- drawn from the game's random numbers.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Effect = require("../../../entities/Effect")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local f32 = Num.f32

local ShockwaveTower = setmetatable({}, Block)
ShockwaveTower.__index = ShockwaveTower

export type ShockwaveTower = any

-- The entity groups, required on first use.
local function groups(): any
	return (require :: any)("../../../gen/Groups")
end

function ShockwaveTower.construct(self: ShockwaveTower, name: string)
	Block.construct(self, name)
	self.timerCheck = self.timers
	self.timers += 1

	self.range = 110
	self.reload = 60 * 1.5
	self.bulletDamage = 160
	self.falloffCount = 20
	self.shake = 2
	--checking for bullets every frame is costly, so only do it at intervals even when ready.
	self.checkInterval = 8
	self.shootSound = nil -- Sounds.shockwaveTower (sounds aren't ported)
	self.waveColor = Pal.accent
	self.heatColor = Pal.turretHeat
	self.shapeColor = Color.valueOf("f29c83")
	self.cooldownMultiplier = 1
	self.hitEffect = Fx.hitSquaresColor
	self.waveEffect = Fx.pointShockwave

	--TODO switch to drawers eventually or something
	self.shapeRotateSpeed = 1
	self.shapeRadius = 6
	self.shapeSides = 4

	self.heatRegion = nil

	self.update = true
	self.solid = true
end

function ShockwaveTower.new(name: string): ShockwaveTower
	local self = setmetatable({}, ShockwaveTower)
	ShockwaveTower.construct(self, name)
	return self
end

function ShockwaveTower.setStats(self: ShockwaveTower)
	Block.setStats(self)

	self.stats:add(Stat.damage, self.bulletDamage, StatUnit.none)
	self.stats:add(Stat.range, f32(self.range / Vars.tilesize), StatUnit.blocks)
	self.stats:add(Stat.reload, f32(60 / self.reload), StatUnit.perSecond)
end

function ShockwaveTower.drawPlace(self: ShockwaveTower, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	Drawf.dashCircle(x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset, self.range, self.waveColor)
end

-- Upstream's inner class ShockwaveTowerBuild.
local ShockwaveTowerBuild: any = setmetatable({}, Building)
ShockwaveTowerBuild.__index = ShockwaveTowerBuild
ShockwaveTower.ShockwaveTowerBuild = ShockwaveTowerBuild
ShockwaveTower.buildClass = ShockwaveTowerBuild

function ShockwaveTowerBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.reloadCounter = Mathf.random(block.reload)
	self.heat = 0
	self.targets = Seq.new()
end

function ShockwaveTowerBuild.updateTile(self: any)
	local block = self.block
	local ready = false
	if self.potentialEfficiency > 0 then
		self.reloadCounter = f32(self.reloadCounter + self:edelta())
		ready = self.reloadCounter >= block.reload and self:timer(block.timerCheck, block.checkInterval)
	end
	if ready then
		local targets, range = self.targets, block.range
		targets:clear()
		groups().bullet:intersect(
			f32(self.x - range),
			f32(self.y - range),
			f32(range * 2),
			f32(range * 2),
			function(b: any)
				if b.team ~= self.team and b.type.hittable and b:within(self.x, self.y, f32(range + 1)) then
					targets:add(b)
				end
			end
		)

		if targets.size > 0 then
			self.heat = 1
			self.reloadCounter = 0
			block.waveEffect:at(self.x, self.y, range, block.waveColor)
			-- The pitch is drawn from the game's random numbers, whether or not there is a sound to play.
			local pitch = f32(1 + Mathf.range(f32(0.15)))
			if block.shootSound ~= nil then
				block.shootSound:at(self.x, self.y, pitch, 1)
			end
			(Effect :: any).shake(block.shake, block.shake, self)
			local waveDamage =
				Num.min(block.bulletDamage, f32(f32(block.bulletDamage * block.falloffCount) / targets.size))

			for _, target in targets do
				if target.damage > waveDamage then
					target.damage = f32(target.damage - waveDamage)
				else
					target:remove()
				end
				block.hitEffect:at(target.x, target.y, block.waveColor)
			end

			if self.team == Vars.state.rules.defaultTeam then
				Events.fire(EventType.Trigger.shockwaveTowerUse)
			end
		end
	end

	self.heat = Mathf.clamp(f32(self.heat - f32(f32(Time.delta / block.reload) * block.cooldownMultiplier)))
end

function ShockwaveTowerBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.progress then
		return f32(self.reloadCounter / self.block.reload)
	elseif sensor == LAccess.heat then
		return self.heat
	end
	return Building.sense(self, sensor)
end

function ShockwaveTowerBuild.warmup(self: any): number
	return self.heat
end

function ShockwaveTowerBuild.shouldConsume(self: any): boolean
	return self.reloadCounter < self.block.reload
end

function ShockwaveTowerBuild.draw(self: any)
	Building.draw(self)
	local block = self.block
	Drawf.additive(block.heatRegion, block.heatColor, self.heat, self.x, self.y, 0, Layer.blockAdditive)

	Draw.z(Layer.effect)
	Draw.color(block.shapeColor, block.waveColor, Mathf.pow(self.heat, 2))
	Fill.poly(
		self.x,
		self.y,
		block.shapeSides,
		block.shapeRadius * self.potentialEfficiency,
		Time.time * block.shapeRotateSpeed
	)
	Draw.color()
end

function ShockwaveTowerBuild.drawSelect(self: any)
	Drawf.dashCircle(self.x, self.y, self.block.range, self.block.waveColor)
end

-- Whether x is a ShockwaveTower: its class, or a superclass of its class, is ShockwaveTower.
function ShockwaveTower.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShockwaveTower then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShockwaveTower
