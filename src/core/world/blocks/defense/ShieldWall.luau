--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ShieldWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- A wall with a shield of its own: damage drains the shield first, the shield regrows while it is up,
-- and a drained shield stays down for breakCooldown.
--
-- The translation: glowColor's a(0.5) is Color's aFloat beside its a field.
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (the building's
-- draw; the glow region stays nil, as every block's regions do).
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")
local Wall = require("./Wall")

local f32 = Num.f32

local ShieldWall = setmetatable({}, Wall)
ShieldWall.__index = ShieldWall

export type ShieldWall = any

function ShieldWall.construct(self: ShieldWall, name: string)
	Wall.construct(self, name)
	self.shieldHealth = 900
	self.breakCooldown = 60 * 10
	self.regenSpeed = 2

	self.glowColor = Color.valueOf("ff7531"):aFloat(f32(0.5))
	self.glowMag = f32(0.6)
	self.glowScl = 8

	self.glowRegion = nil

	self.update = true
end

function ShieldWall.new(name: string): ShieldWall
	local self = setmetatable({}, ShieldWall)
	ShieldWall.construct(self, name)
	return self
end

function ShieldWall.setStats(self: ShieldWall)
	Wall.setStats(self)

	self.stats:add(Stat.shieldHealth, self.shieldHealth)
end

function ShieldWall.init(self: ShieldWall)
	Wall.init(self)
	self.drawDynamic = true
end

-- Upstream's inner class ShieldWallBuild.
local ShieldWallBuild: any = setmetatable({}, Wall.WallBuild)
ShieldWallBuild.__index = ShieldWallBuild
ShieldWall.ShieldWallBuild = ShieldWallBuild
ShieldWall.buildClass = ShieldWallBuild

function ShieldWallBuild.construct(self: any, block: any)
	Wall.WallBuild.construct(self, block)
	self.shield = block.shieldHealth
	self.shieldRadius = 0
	self.breakTimer = 0
end

function ShieldWallBuild.draw(self: any)
	if self.shieldRadius > 0 then
		local block = self.block
		local radius = self.shieldRadius * Vars.tilesize * block.size / 2

		Draw.z(Layer.shields)

		Draw.color(self.team.color, Color.white, Mathf.clamp(self.hit))

		if (Vars :: any).renderer.animateShields then
			Fill.square(self.x, self.y, radius)
		else
			Lines.stroke(1.5)
			Draw.alpha(0.09 + Mathf.clamp(0.08 * self.hit))
			Fill.square(self.x, self.y, radius)
			Draw.alpha(1)
			Lines.poly(self.x, self.y, 4, radius, 45)
			Draw.reset()
		end

		Draw.reset()

		local glow = (1 - block.glowMag + Mathf.absin(block.glowScl, block.glowMag)) * self.shieldRadius
		Drawf.additive(block.glowRegion, block.glowColor, glow, self.x, self.y, 0, Layer.blockAdditive)
	end
end

function ShieldWallBuild.updateTile(self: any)
	local block = self.block
	if self.breakTimer > 0 then
		self.breakTimer = f32(self.breakTimer - Time.delta)
	else
		--regen when not broken
		self.shield = Mathf.clamp(f32(self.shield + f32(block.regenSpeed * self:edelta())), 0, block.shieldHealth)
	end

	if self.hit > 0 then
		self.hit = f32(self.hit - f32(Time.delta / 10))
		self.hit = Num.max(self.hit, 0)
	end

	self.shieldRadius = Mathf.lerpDelta(self.shieldRadius, if self:broken() then 0 else 1, f32(0.12))
end

function ShieldWallBuild.broken(self: any): boolean
	return self.breakTimer > 0 or not self:canConsume()
end

function ShieldWallBuild.pickedUp(self: any)
	self.shieldRadius = 0
end

-- Upstream overrides damage(float) alone, so damage(float, boolean) goes on to the superclass's, which comes back here.
function ShieldWallBuild.damage(self: any, amount: number, withEffect: boolean?)
	if withEffect ~= nil then
		Wall.WallBuild.damage(self, amount, withEffect)
		return
	end

	local shieldTaken = if self:broken() then 0 else Num.min(self.shield, amount)

	self.shield = f32(self.shield - shieldTaken)
	if shieldTaken > 0 then
		self.hit = 1
	end

	--shield was destroyed, needs to go down
	if self.shield <= f32(0.00001) and shieldTaken > 0 then
		self.breakTimer = self.block.breakCooldown
	end

	if f32(amount - shieldTaken) > 0 then
		Wall.WallBuild.damage(self, f32(amount - shieldTaken))
	end
end

function ShieldWallBuild.write(self: any, write: any)
	Wall.WallBuild.write(self, write)
	write:f(self.shield)
end

function ShieldWallBuild.read(self: any, read: any, revision: number)
	Wall.WallBuild.read(self, read, revision)
	self.shield = read:f()
	if self.shield > 0 then
		self.shieldRadius = 1
	end
end

-- Whether x is a ShieldWall: its class, or a superclass of its class, is ShieldWall.
function ShieldWall.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShieldWall then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShieldWall
