--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/BaseShield.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the statics are module fields, and turrets that aim at who is pushed out are told (Marks.lost).

-- A campaign base's shield dome: it absorbs enemy bullets inside its radius and pushes enemy
-- units out, killing any stuck deep inside.
--
-- The translation: the protected statics paramBuild, bulletConsumer and unitConsumer are module
-- fields, as statics are.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Marks = require("../../../entities/Marks")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BaseShield = setmetatable({}, Block)
BaseShield.__index = BaseShield

export type BaseShield = any

-- The entity groups, required on first use.
local function groups(): any
	return (require :: any)("../../../gen/Groups")
end

-- Units is the bullets lane's, and required on first use.
local function units(): any
	return (require :: any)("../../../entities/Units")
end

-- The building whose update runs the consumers.
BaseShield.paramBuild = nil :: any
--protected static Effect paramEffect
BaseShield.bulletConsumer = function(bullet: any)
	local paramBuild = BaseShield.paramBuild
	if bullet.team ~= paramBuild.team and bullet.type.absorbable and bullet:within(paramBuild, paramBuild:radius()) then
		bullet:absorb()
		--paramEffect.at(bullet);

		--TODO effect, shield health go down?
		--paramBuild.hit = 1f;
		--paramBuild.buildup += bullet.damage;
	end
end

BaseShield.unitConsumer = function(unit: any)
	local paramBuild = BaseShield.paramBuild
	--if this is positive, repel the unit; if it exceeds the unit radius * 2, it's inside the forcefield and must be killed
	local overlapDst = f32(f32(f32(unit.hitSize / 2) + paramBuild:radius()) - unit:dst(paramBuild))

	if overlapDst > 0 then
		if overlapDst > f32(unit.hitSize * 1.5) then
			--instakill units that are stuck inside the shield (TODO or maybe damage them instead?)
			unit:kill()
		else
			--stop
			unit.vel:setZero()
			--get out
			-- turrets that rest while they aim at it take it for where it was before the buildings' updates
			Marks.lost(unit)
			unit:move(Tmp.v1:set(unit):sub(paramBuild):setLength(f32(overlapDst + f32(0.01))))

			if Mathf.chanceDelta(f32(f32(0.12) * Time.delta)) then
				(Fx :: any).circleColorSpark:at(unit.x, unit.y, paramBuild.team.color)
			end
		end
	end
end

function BaseShield.construct(self: BaseShield, name: string)
	Block.construct(self, name)
	--TODO game rule? or field? should vary by base.
	self.radius = 200
	self.sides = 24

	self.shieldColor = nil

	self.hasPower = true
	self.update = true
	self.solid = true
	self.rebuildable = false
	self.allowedInPayloads = false
end

function BaseShield.new(name: string): BaseShield
	local self = setmetatable({}, BaseShield)
	BaseShield.construct(self, name)
	return self
end

function BaseShield.init(self: BaseShield)
	Block.init(self)

	self:updateClipRadius(self.radius)
end

function BaseShield.drawPlace(self: BaseShield, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	Drawf.dashCircle(
		x * Vars.tilesize + self.offset,
		y * Vars.tilesize + self.offset,
		self.radius,
		Vars.player.team.color
	)
end

-- Upstream's inner class BaseShieldBuild. radius() is the method, and the block's radius the field.
local BaseShieldBuild: any = setmetatable({}, Building)
BaseShieldBuild.__index = BaseShieldBuild
BaseShield.BaseShieldBuild = BaseShieldBuild
BaseShield.buildClass = BaseShieldBuild

function BaseShieldBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.broken = false
	self.hit = 0
	self.smoothRadius = 0
end

function BaseShieldBuild.updateTile(self: any)
	self.smoothRadius = Mathf.lerpDelta(self.smoothRadius, f32(self.block.radius * self.efficiency), f32(0.05))

	local rad = self:radius()

	if rad > 1 then
		BaseShield.paramBuild = self
		--paramEffect = absorbEffect;
		groups().bullet:intersect(
			f32(self.x - rad),
			f32(self.y - rad),
			f32(rad * 2),
			f32(rad * 2),
			BaseShield.bulletConsumer
		)
		units().nearbyEnemies(self.team, self.x, self.y, f32(rad + 10), BaseShield.unitConsumer)
	end
end

function BaseShieldBuild.radius(self: any): number
	return self.smoothRadius
end

function BaseShieldBuild.drawSelect(self: any)
	Building.drawSelect(self)

	Drawf.dashCircle(self.x, self.y, self.block.radius, self.team.color)
end

function BaseShieldBuild.draw(self: any)
	Building.draw(self)

	self:drawShield()
end

--always visible due to their shield nature
function BaseShieldBuild.inFogTo(_self: any, _viewer: any): boolean
	return false
end

function BaseShieldBuild.drawShield(self: any)
	if not self.broken then
		local block = self.block
		local radius = self:radius()

		Draw.z(Layer.shields)

		Draw.color(
			if block.shieldColor == nil then self.team.color else block.shieldColor,
			Color.white,
			Mathf.clamp(self.hit)
		)

		if Vars.renderer.animateShields then
			Fill.poly(self.x, self.y, block.sides, radius)
		else
			Lines.stroke(1.5)
			Draw.alpha(f32(f32(0.09) + Mathf.clamp(f32(f32(0.08) * self.hit))))
			Fill.poly(self.x, self.y, block.sides, radius)
			Draw.alpha(1)
			Lines.poly(self.x, self.y, block.sides, radius)
			Draw.reset()
		end
	end

	Draw.reset()
end

function BaseShieldBuild.version(_self: any): number
	return 1
end

function BaseShieldBuild.write(self: any, write: any)
	Building.write(self, write)

	write:f(self.smoothRadius)
	write:bool(self.broken)
end

-- Upstream calls super.read(read), an entity's and not a building's. Neither reads anything.
function BaseShieldBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, 0)

	if revision >= 1 then
		self.smoothRadius = read:f()
		self.broken = read:bool()
	end
end

-- Whether x is a BaseShield: its class, or a superclass of its class, is BaseShield.
function BaseShield.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BaseShield then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BaseShield
