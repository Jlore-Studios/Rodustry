--!strict
-- Rodustry: original file (GPL-3.0).
-- BulletType and its kin (src/core/entities/bullet/): the data and constructors of every kind, init's flags,
-- estimateDPS, calculateRange and the data-only methods. What a bullet does is tests/core/entities/Bullet.spec.luau.

local assert = require("../../../assert")
local BulletType = require("../../../../src/core/entities/bullet/BulletType")
local BasicBulletType = require("../../../../src/core/entities/bullet/BasicBulletType")
local ArtilleryBulletType = require("../../../../src/core/entities/bullet/ArtilleryBulletType")
local BombBulletType = require("../../../../src/core/entities/bullet/BombBulletType")
local EmpBulletType = require("../../../../src/core/entities/bullet/EmpBulletType")
local EmptyBulletType = require("../../../../src/core/entities/bullet/EmptyBulletType")
local ExplosionBulletType = require("../../../../src/core/entities/bullet/ExplosionBulletType")
local FireBulletType = require("../../../../src/core/entities/bullet/FireBulletType")
local FlakBulletType = require("../../../../src/core/entities/bullet/FlakBulletType")
local InterceptorBulletType = require("../../../../src/core/entities/bullet/InterceptorBulletType")
local LaserBoltBulletType = require("../../../../src/core/entities/bullet/LaserBoltBulletType")
local LaserBulletType = require("../../../../src/core/entities/bullet/LaserBulletType")
local LightningBulletType = require("../../../../src/core/entities/bullet/LightningBulletType")
local LiquidBulletType = require("../../../../src/core/entities/bullet/LiquidBulletType")
local MassDriverBolt = require("../../../../src/core/entities/bullet/MassDriverBolt")
local MissileBulletType = require("../../../../src/core/entities/bullet/MissileBulletType")
local MultiBulletType = require("../../../../src/core/entities/bullet/MultiBulletType")
local PointBulletType = require("../../../../src/core/entities/bullet/PointBulletType")
local PointLaserBulletType = require("../../../../src/core/entities/bullet/PointLaserBulletType")
local RailBulletType = require("../../../../src/core/entities/bullet/RailBulletType")
local SapBulletType = require("../../../../src/core/entities/bullet/SapBulletType")
local ShrapnelBulletType = require("../../../../src/core/entities/bullet/ShrapnelBulletType")
local SpaceLiquidBulletType = require("../../../../src/core/entities/bullet/SpaceLiquidBulletType")
local ContinuousBulletType = require("../../../../src/core/entities/bullet/ContinuousBulletType")
local ContinuousFlameBulletType = require("../../../../src/core/entities/bullet/ContinuousFlameBulletType")
local ContinuousLaserBulletType = require("../../../../src/core/entities/bullet/ContinuousLaserBulletType")
local Bullets = require("../../../../src/core/content/Bullets")
local Fx = require("../../../../src/core/content/Fx")
local Interp = require("../../../../src/core/arc/math/Interp")
local Layer = require("../../../../src/core/graphics/Layer")
local Num = require("../../../../src/core/java/Num")
local Pal = require("../../../../src/core/graphics/Pal")
local sounds = require("../../../sounds")
local StatusEffects = require("../../../../src/core/content/StatusEffects")
local UnitSorts = require("../../../../src/core/entities/UnitSorts")
local Vars = require("../../../../src/core/Vars")

local f32 = Num.f32

-- Status effects and content for the constructors and init: shocked, none and the waters.
local function loadBase()
	Vars.init()
	StatusEffects.load()
end

return {
	["a bullet starts with upstream's defaults"] = function()
		loadBase()
		local b = BulletType.new()
		assert.equal(b.speed, 1)
		assert.equal(b.damage, 1)
		assert.equal(b.lifetime, 40)
		assert.equal(b.hitSize, 4)
		assert.equal(b.drawSize, 40)
		assert.equal(b.pierceCap, -1)
		assert.equal(b.maxDamageFraction, -1)
		assert.equal(b.removeAfterPierce, true)
		assert.equal(b.laserAbsorb, true)
		assert.equal(b.layer, Layer.bullet)
		assert.equal(b.hitEffect, Fx.hitBulletSmall)
		assert.equal(b.shootPattern, nil)
		assert.equal(b.chargeEffect, Fx.none)
		assert.equal(sounds.name(b.shootSound), "none")
		assert.equal(b.hitSoundPitchRange, f32(0.1))
		assert.equal(b.ammoMultiplier, 2)
		assert.equal(b.splashDamage, 0)
		assert.equal(b.status, StatusEffects.none)
		assert.equal(b.statusDuration, 480)
		assert.equal(b.unitSort, UnitSorts.closest)
		assert.equal(b.collides, true)
		assert.equal(b.collideFloor, false)
		assert.equal(b.keepVelocity, true)
		assert.equal(b.scaleLife, false)
		assert.equal(b.hittable, true)
		assert.equal(b.reflectable, true)
		assert.equal(b.absorbable, true)
		assert.equal(b.createChance, 1)
		assert.equal(b.maxRange, -1)
		assert.equal(b.range, 0)
		assert.equal(b.minRangeChange, 0)
		assert.equal(b.healSoundVolume, f32(0.9))
		assert.equal(b.despawnHit, false)
		assert.equal(b.fragOnHit, true)
		assert.equal(b.fragBullets, 9)
		assert.equal(b.fragVelocityMin, f32(0.2))
		assert.equal(b.fragOffsetMax, 7)
		assert.equal(b.pierceFragCap, -1)
		assert.equal(b.intervalBullet, nil)
		assert.equal(b.bulletInterval, 20)
		assert.equal(b.intervalDelay, -1)
		assert.equal(b.hitColor, require("../../../../src/core/arc/graphics/Color").white)
		assert.equal(b.healColor, Pal.heal)
		assert.equal(b.spawnBullets.size, 0)
		assert.equal(b.spawnUnit, nil)
		assert.equal(b.despawnUnitRadius, f32(0.1))
		assert.equal(b.parts.size, 0)
		assert.equal(b.trailColor, Pal.missileYellowBack)
		assert.equal(b.trailChance, f32(-0.0001))
		assert.equal(b.trailInterp, Interp.one)
		assert.equal(b.trailLength, -1)
		assert.equal(b.trailWidth, 2)
		assert.equal(b.circleShooterRadius, 13)
		assert.equal(b.circleShooterRotateSpeed, f32(0.3))
		assert.equal(b.splashDamageRadius, -1)
		assert.equal(b.incendSpread, 8)
		assert.equal(b.incendChance, 1)
		assert.equal(b.homingRange, 50)
		assert.equal(b.homingDelay, -1)
		assert.equal(b.suppressionRange, -1)
		assert.equal(b.suppressionDuration, 480)
		assert.equal(b.suppressionEffectChance, 50)
		assert.equal(b.suppressColor, Pal.sapBullet)
		assert.equal(b.lightning, 0)
		assert.equal(b.lightningLength, 5)
		assert.equal(b.lightningDamage, -1)
		assert.equal(b.lightningCone, 360)
		assert.equal(b.weaveScale, 1)
		assert.equal(b.weaveRandom, true)
		assert.equal(b.puddles, 0)
		assert.equal(b.puddleAmount, 5)
		assert.equal(b.displayAmmoMultiplier, true)
		assert.equal(b.lightRadius, -1)
		assert.equal(b.lightOpacity, f32(0.3))
		assert.equal(b.lightColor, Pal.powerLight)
		assert.equal(b.cachedDps, -1)
		assert.truthy(BulletType.instanceOf(b))
		assert.truthy(not BulletType.instanceOf({}))

		local aimed = BulletType.new(2.5, 9)
		assert.equal(aimed.speed, 2.5)
		assert.equal(aimed.damage, 9)
	end,

	["init sets pierce, despawnHit, flags, light, size and range"] = function()
		loadBase()
		Bullets.damageLightning = BulletType.new(0.0001, 0)
		Bullets.damageLightningGround = BulletType.new(0.0001, 0)
		Bullets.damageLightningAir = BulletType.new(0.0001, 0)

		local b = BasicBulletType.new(2.5, 9)
		b:init()
		assert.equal(b.pierce, false)
		assert.equal(b.despawnHit, false)
		assert.truthy(b.lightningType == Bullets.damageLightning)
		assert.equal(b.lightRadius, 20)
		assert.equal(b.drawSize, 40)
		assert.equal(b.range, 100)

		local piercing = BasicBulletType.new(1, 1)
		piercing.pierceCap = 2
		piercing:init()
		assert.equal(piercing.pierce, true)

		local splashy = BasicBulletType.new(1, 1)
		splashy.splashDamageRadius = 34
		splashy:init()
		assert.equal(splashy.despawnHit, true)

		local sparky = BasicBulletType.new(1, 1)
		sparky.lightning = 2
		sparky:init()
		assert.equal(sparky.despawnHit, true)
		assert.truthy(sparky.status == StatusEffects.shocked)

		local fraggy = BasicBulletType.new(1, 1)
		fraggy.fragBullet = BasicBulletType.new(1, 1)
		fraggy:init()
		assert.equal(fraggy.despawnHit, true)
		assert.equal(fraggy.fragBullet.keepVelocity, false)
		assert.equal(fraggy.fragBullet.scaleKeepVelocity, false)

		local ground = BasicBulletType.new(1, 1)
		ground.collidesAir = false
		ground:init()
		assert.truthy(ground.lightningType == Bullets.damageLightningGround)

		local air = BasicBulletType.new(1, 1)
		air.collidesGround = false
		air:init()
		assert.truthy(air.lightningType == Bullets.damageLightningAir)

		local lit = BasicBulletType.new(1, 1)
		lit.lightRadius = 30
		lit:init()
		assert.equal(lit.lightRadius, 30)

		-- the least of each: one pierced, one bolt, a splash under a unit wide, and a light no smaller than 18
		local least = BasicBulletType.new(3, 1)
		least.pierceCap, least.lightning, least.hitSize, least.trailLength = 1, 1, 1, 10
		least:init()
		assert.equal(least.pierce, true)
		assert.truthy(least.status == StatusEffects.shocked)
		assert.equal(least.lightRadius, 18)
		assert.equal(least.drawSize, 60)
		local small = BasicBulletType.new(1, 1)
		small.splashDamageRadius = 0.5
		small:init()
		assert.equal(small.despawnHit, true)
	end,

	["what isn't ported says so"] = function()
		loadBase()
		local b = BulletType.new()
		for _, name in { "draw", "drawTrail", "drawParts", "drawLight" } do
			assert.errors(function()
				b[name](b, {})
			end, "not yet ported (rendering)")
		end
		assert.errors(function()
			b:load()
		end, "DrawPart")
		-- the kinds that draw themselves; those with their own light draw none
		for _, kind in
			{
				ContinuousFlameBulletType,
				ContinuousLaserBulletType,
				FireBulletType,
				LaserBulletType,
				LiquidBulletType,
				PointLaserBulletType,
				SapBulletType,
				ShrapnelBulletType,
				SpaceLiquidBulletType,
			} :: { any }
		do
			local made = kind.new()
			assert.errors(function()
				made:draw({})
			end, "not yet ported (rendering)")
		end
		for _, kind in
			{ ContinuousFlameBulletType, ContinuousLaserBulletType, LaserBulletType, SapBulletType } :: { any }
		do
			kind.new():drawLight({})
		end
		local pointed = PointLaserBulletType.new()
		pointed.trailLength = 4
		assert.errors(function()
			pointed:updateTrail({})
		end, "not yet ported (Trail)")
		-- a client's trail
		b.trailLength = 4
		assert.errors(function()
			b:updateTrail({})
		end, "not yet ported (Trail)")
		b.spawnUnit = {}
		assert.errors(function()
			b:create(nil, nil, 0, 0, 0)
		end, "not yet ported (a bullet that is a unit)")
	end,

	["what a bullet does to buildings and shields is its damage by the type's multipliers"] = function()
		loadBase()
		local b = BulletType.new()
		b.shieldDamageMultiplier = 3
		assert.equal(b:buildingDamage({ damage = 10, buildingDamageMultiplier = 0.25 }), 2.5)
		assert.equal(b:shieldDamage({ damage = 10 }), 30)
		assert.equal(b:damageMultiplier({}), 1)
		-- no type, no bullet: what a client is sent for a type it doesn't have
		BulletType.createBullet(nil, nil, 0, 0, 0, 0, 0, 0)
	end,

	["copy clones the class and registers the copy"] = function()
		loadBase()
		local b = FlakBulletType.new(2, 3)
		local out: any = b:copy()
		assert.truthy(FlakBulletType.instanceOf(out))
		assert.truthy(BasicBulletType.instanceOf(out))
		assert.truthy(BulletType.instanceOf(out))
		assert.equal(out.speed, 2)
		assert.equal(out.damage, 3)
		assert.equal(out.width, 8)
		assert.equal(out.id, 1)
		assert.truthy(out ~= b)

		out:afterPatch()
		assert.equal(out.range, out:calculateRange())
	end,

	["estimateDPS sums damage, splash, frags and spawn bullets"] = function()
		loadBase()
		local plain = BasicBulletType.new(1, 10)
		assert.equal(plain:estimateDPS(), 10)
		assert.equal(plain.cachedDps, 10)

		local piercing = BasicBulletType.new(1, 10)
		piercing.pierce = true
		assert.equal(piercing:estimateDPS(), 20)

		local fraggy = BasicBulletType.new(1, 10)
		fraggy.fragBullet = BasicBulletType.new(1, 4)
		fraggy.fragBullets = 4
		-- 10 + 4 * 4 / 2
		assert.equal(fraggy:estimateDPS(), 18)

		local splashy = BasicBulletType.new(1, 8)
		splashy.splashDamage = 4
		assert.equal(splashy:estimateDPS(), 8 + 3)

		local spawny = BasicBulletType.new(1, 1)
		local other = BasicBulletType.new(1, 7)
		spawny.spawnBullets:add(other)
		assert.equal(spawny:estimateDPS(), 1 + 7)

		local spawnUnit = BasicBulletType.new(1, 1)
		spawnUnit.spawnUnit = {
			estimateDps = function()
				return 42
			end,
		}
		assert.equal(spawnUnit:estimateDPS(), 42)
	end,

	["each kind holds its data"] = function()
		loadBase()
		local artillery = ArtilleryBulletType.new(1, 2)
		assert.equal(artillery.sprite, "shell")
		assert.equal(artillery.collidesTiles, false)
		assert.equal(artillery.scaleLife, true)
		assert.equal(artillery.hitShake, 1)
		assert.equal(artillery.shrinkX, f32(0.15))
		assert.equal(artillery.shrinkInterp, require("../../../../src/core/arc/math/Interp").slope)
		assert.equal(artillery.trailMult, 1)
		assert.truthy(BasicBulletType.instanceOf(artillery))

		local bomb = BombBulletType.new(5, 10)
		assert.equal(bomb.splashDamage, 5)
		assert.equal(bomb.splashDamageRadius, 10)
		assert.equal(bomb.damage, 0)
		assert.equal(bomb.sprite, "shell")
		assert.equal(bomb.lifetime, 30)
		local bombDefault = BombBulletType.new()
		assert.equal(bombDefault.splashDamage, 1)
		assert.equal(bombDefault.splashDamageRadius, 1)

		local emp = EmpBulletType.new()
		assert.equal(emp.radius, 100)
		assert.equal(emp.timeIncrease, f32(2.5))
		assert.equal(emp.timeDuration, 600)
		assert.equal(emp.powerDamageScl, 2)
		assert.equal(emp.hitUnits, true)
		assert.equal(emp.unitDamageScl, f32(0.7))

		local empty = EmptyBulletType.new()
		assert.equal(empty.speed, 0)
		assert.equal(empty.hittable, false)
		-- Only the per-axis flags clear: collides itself stays true, as upstream's does.
		assert.equal(empty.collides, true)
		assert.equal(empty.collidesTiles, false)
		assert.equal(empty.keepVelocity, false)

		local boom = ExplosionBulletType.new(10, 20)
		assert.equal(boom.splashDamage, 10)
		assert.equal(boom.splashDamageRadius, 20)
		assert.equal(boom.rangeOverride, 20)
		assert.equal(boom.instantDisappear, true)
		assert.equal(boom.killShooter, true)
		assert.equal(boom.lifetime, 1)

		local fire = FireBulletType.new(3, 4)
		assert.equal(fire.speed, 3)
		assert.equal(fire.damage, 4)
		assert.equal(fire.velMin, f32(0.6))
		assert.equal(fire.trailEffect2, Fx.ballfire)
		assert.equal(fire.pierce, true)
		assert.equal(fire.drag, f32(0.03))

		local flak = FlakBulletType.new(2, 3)
		assert.equal(flak.speed, 2)
		assert.equal(flak.splashDamage, 15)
		assert.equal(flak.splashDamageRadius, 34)
		assert.equal(flak.explodeRange, 30)
		assert.equal(flak.width, 8)
		assert.equal(flak.collidesGround, false)

		local interceptor = InterceptorBulletType.new(4, 5, "missile")
		assert.equal(interceptor.sprite, "missile")

		local bolt = LaserBoltBulletType.new()
		assert.equal(bolt.speed, 1)
		assert.equal(bolt.laserBullet, true)
		assert.equal(bolt.width, 2)
		assert.equal(bolt.height, 7)

		local missile = MissileBulletType.new()
		assert.equal(missile.sprite, "missile")
		assert.equal(missile.homingPower, f32(0.08))
		assert.equal(missile.trailChance, f32(0.2))
		assert.equal(missile.lifetime, 52)

		local driver = MassDriverBolt.new()
		assert.equal(driver.damage, 75)
		assert.equal(driver.sprite, "shell")
		assert.equal(driver.lifetime, 1)

		local point = PointBulletType.new()
		assert.equal(point.scaleLife, true)
		assert.equal(point.lifetime, 100)
		assert.equal(point.trailSpacing, 10)

		local rail = RailBulletType.new()
		assert.equal(rail.pierceBuilding, true)
		assert.equal(rail.length, 100)
		assert.equal(rail:calculateRange(), 100)
		assert.equal(rail:testCollision({ team = 1 }, { team = 1 }), false)
		assert.equal(rail:testCollision({ team = 1 }, { team = 2 }), true)

		local space = SpaceLiquidBulletType.new()
		assert.equal(space.speed, 3.5)
		assert.equal(space.lifetime, 90)
		assert.equal(space.drag, f32(0.002))
		assert.equal(space.orbSize, 5.5)
	end,

	["lasers, shrapnel, lightning and sap compute their range"] = function()
		loadBase()
		local laser = LaserBulletType.new(5)
		assert.equal(laser.damage, 5)
		assert.equal(laser.speed, 0)
		assert.equal(laser.largeHit, false)
		assert.equal(laser:calculateRange(), 160)
		laser:init()
		assert.equal(laser.drawSize, 320)
		assert.equal(laser.range, 160)
		-- The laser pierces with no cap: base 5, times 2, times 3.
		assert.equal(laser:estimateDPS(), 30)

		local shrap = ShrapnelBulletType.new()
		assert.equal(shrap.serrations, 7)
		shrap:init()
		assert.equal(shrap.drawSize, 200)
		assert.equal(shrap:calculateRange(), 100)

		local lightning = LightningBulletType.new()
		assert.equal(lightning.damage, 1)
		assert.truthy(lightning.status == StatusEffects.shocked)
		assert.equal(lightning:calculateRange(), 150)

		local sap = SapBulletType.new()
		assert.equal(sap.sapStrength, f32(0.5))
		assert.equal(sap.width, f32(0.4))
		assert.equal(sap:calculateRange(), 100)
		assert.errors(function()
			sap:load()
		end, "rendering")

		local liquid = LiquidBulletType.new()
		assert.equal(liquid.speed, 3.5)
		assert.equal(liquid.ammoMultiplier, 1)
		assert.equal(liquid.displayAmmoMultiplier, false)
		local stub = { effect = "E", color = "C", lightColor = { a = 0.5 } }
		local wet = LiquidBulletType.new(stub)
		assert.truthy(wet.liquid == stub)
		assert.equal(wet.status, "E")
		assert.equal(wet.hitColor, "C")
		assert.equal(wet.lightColor, stub.lightColor)
	end,

	["continuous bullets damage per second"] = function()
		loadBase()
		local line = ContinuousBulletType.new()
		assert.equal(line.length, 220)
		assert.equal(line.continuous, true)
		assert.equal(line:continuousDamage(), line.damage / 5 * 60)
		assert.equal(line:estimateDPS(), line.damage * 100 / 5 * 3)
		assert.equal(line:calculateRange(), 220)
		line:init()
		assert.equal(line.drawSize, 440)

		line.continuous = false
		assert.equal(line:continuousDamage(), -1)

		local flame = ContinuousFlameBulletType.new(10)
		assert.equal(flame.damage, 10)
		assert.equal(flame.length, 120)
		assert.equal(flame.width, f32(3.7))
		assert.equal(flame.divisions, 25)
		assert.equal(#flame.colors, 5)
		assert.equal(#flame.lengthWidthPans, 15)
		assert.equal(flame.lightOpacity, f32(0.7))
		assert.equal(flame.pierceArmor, true)
		assert.truthy(flame.hitColor ~= flame.colors[2])
		flame:init()
		assert.equal(flame.drawSize, 420)

		local beam = ContinuousLaserBulletType.new()
		assert.equal(beam.shake, 1)
		assert.equal(beam.largeHit, true)
		assert.equal(beam.strokeTo, f32(0.5))
		assert.equal(#beam.colors, 4)
		assert.truthy(beam.hitColor == beam.colors[3])
		assert.errors(function()
			beam:draw({})
		end, "rendering")

		local point = PointLaserBulletType.new()
		assert.equal(point.drawSize, 1000)
		assert.equal(point.beamEffectInterval, 3)
		assert.equal(point:continuousDamage(), point.damage / 5 * 60)
		assert.equal(point:estimateDPS(), point.damage * 100 / 5 * 3)
	end,

	["multi bullets fan out over their array"] = function()
		loadBase()
		local a = BasicBulletType.new(1, 6)
		local b = BasicBulletType.new(1, 8)
		local multi = MultiBulletType.new({ a, b })
		assert.equal(multi["repeat"], 1)
		assert.equal({ MultiBulletType.instanceOf(multi), MultiBulletType.instanceOf(a) }, { true, false })
		assert.equal(multi:estimateDPS(), 14)
		assert.equal(multi:calculateRange(), 40)

		local rep = MultiBulletType.new(3, { a })
		assert.equal(rep["repeat"], 3)
		assert.truthy(rep.bullets[1] == a)

		local none = MultiBulletType.new()
		assert.equal(#none.bullets, 0)
		assert.equal(none:estimateDPS(), 0)
		assert.equal(none:calculateRange(), 0)
	end,

	["each kind knows its own, and what extends it"] = function()
		-- a kind, and the one upstream's extends
		local PARENTS = {
			ArtilleryBulletType = "BasicBulletType",
			BasicBulletType = "BulletType",
			BombBulletType = "BasicBulletType",
			ContinuousBulletType = "BulletType",
			ContinuousFlameBulletType = "ContinuousBulletType",
			ContinuousLaserBulletType = "ContinuousBulletType",
			EmpBulletType = "BasicBulletType",
			EmptyBulletType = "BulletType",
			ExplosionBulletType = "BulletType",
			FireBulletType = "BulletType",
			FlakBulletType = "BasicBulletType",
			InterceptorBulletType = "BasicBulletType",
			LaserBoltBulletType = "BasicBulletType",
			LaserBulletType = "BulletType",
			LightningBulletType = "BulletType",
			LiquidBulletType = "BulletType",
			MassDriverBolt = "BasicBulletType",
			MissileBulletType = "BasicBulletType",
			MultiBulletType = "BulletType",
			PointBulletType = "BulletType",
			PointLaserBulletType = "BulletType",
			RailBulletType = "BulletType",
			SapBulletType = "BulletType",
			ShrapnelBulletType = "BulletType",
			SpaceLiquidBulletType = "BulletType",
		}
		local classes: { [string]: any } = { BulletType = BulletType }
		for name in PARENTS do
			classes[name] = (require :: any)(`../../../../src/core/entities/bullet/{name}`)
		end
		for name, class in classes do
			-- an instance is a table whose metatable is its class
			local instance = setmetatable({}, class)
			local above: { [string]: boolean } = {}
			local at: string? = name
			while at ~= nil do
				above[at] = true
				at = (PARENTS :: any)[at]
			end
			for other, otherClass in classes do
				assert.equal(otherClass.instanceOf(instance), above[other] == true, `a {name} is a {other}`)
			end
			assert.equal(class.instanceOf({}), false, name)
		end
	end,

	["heals reads the heal fields, and Bullets.load names the six"] = function()
		loadBase()
		Bullets.load()
		local b = BulletType.new()
		assert.equal(b:heals(), false)
		b.healPercent = 5
		assert.equal(b:heals(), true)

		for id, name in
			{
				"placeholder",
				"damageLightning",
				"damageLightningGround",
				"damageLightningAir",
				"fireball",
				"spaceLiquid",
			}
		do
			local found = Bullets[name]
			assert.truthy(found ~= nil, name)
			assert.equal(found.id, id - 1)
		end
	end,
}
