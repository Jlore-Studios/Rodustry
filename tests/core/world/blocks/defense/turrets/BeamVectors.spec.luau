--!strict
-- Rodustry: original file (GPL-3.0).
-- The turrets that hold on to something, held to Java's bit for bit (tools/extract/VectorsDefenseBeams.java, which has
-- the same scenarios in the same order): the beams of LaserTurret, ContinuousTurret and ContinuousLiquidTurret, the
-- bullets PointDefenseTurret shoots down, the unit TractorBeamTurret pulls, PayloadAmmoTurret's payloads, and what
-- BuildTurret has its unit build.

local assert = require("../../../../../assert")
local keep = require("../../../../../keep")
local replay: any = require("../../../../../defensereplay")
local Angles: any = require("../../../../../../src/core/arc/math/Angles")
local Blocks: any = require("../../../../../../src/core/content/Blocks")
local BuildPlan: any = require("../../../../../../src/core/entities/units/BuildPlan")
local BuildTurret: any = require("../../../../../../src/core/world/blocks/defense/BuildTurret")
local BulletType: any = require("../../../../../../src/core/entities/bullet/BulletType")
local ByteArrayInputStream = require("../../../../../../src/core/java/ByteArrayInputStream")
local Color: any = require("../../../../../../src/core/arc/graphics/Color")
local ConstructBlock: any = require("../../../../../../src/core/world/blocks/ConstructBlock")
local ConsumeCoolant: any = require("../../../../../../src/core/world/consumers/ConsumeCoolant")
local ContinuousBulletType: any = require("../../../../../../src/core/entities/bullet/ContinuousBulletType")
local ContinuousLiquidTurret: any =
	require("../../../../../../src/core/world/blocks/defense/turrets/ContinuousLiquidTurret")
local ContinuousTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/ContinuousTurret")
local DataInputStream = require("../../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../../src/core/java/DataOutputStream")
local EventType: any = require("../../../../../../src/core/game/EventType")
local Events: any = require("../../../../../../src/core/arc/Events")
local Fx: any = require("../../../../../../src/core/content/Fx")
local Groups: any = require("../../../../../../src/core/gen/Groups")
local Items: any = require("../../../../../../src/core/content/Items")
local ItemModule: any = require("../../../../../../src/core/world/modules/ItemModule")
local LAccess: any = require("../../../../../../src/core/logic/LAccess")
local LaserTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/LaserTurret")
local Liquids: any = require("../../../../../../src/core/content/Liquids")
local Num = require("../../../../../../src/core/java/Num")
local PayloadAmmoTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/PayloadAmmoTurret")
local PointDefenseTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/PointDefenseTurret")
local Queue: any = require("../../../../../../src/core/arc/struct/Queue")
local Reads = require("../../../../../../src/core/arc/util/io/Reads")
local ReusableByteOutStream: any = require("../../../../../../src/core/arc/util/io/ReusableByteOutStream")
local Seq: any = require("../../../../../../src/core/arc/struct/Seq")
local ShootBarrel: any = require("../../../../../../src/core/entities/pattern/ShootBarrel")
local StatusEffects: any = require("../../../../../../src/core/content/StatusEffects")
local Team: any = require("../../../../../../src/core/game/Team")
local Teams: any = require("../../../../../../src/core/game/Teams")
local TractorBeamTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/TractorBeamTurret")
local UnitTypes: any = require("../../../../../../src/core/content/UnitTypes")
local Vars: any = require("../../../../../../src/core/Vars")
local Writes = require("../../../../../../src/core/arc/util/io/Writes")
local turrets: any = require("../../../../../turretreplay")

local f32 = Num.f32
local S, int, row, call, saved, inp = replay.S, replay.int, replay.row, replay.call, replay.saved, replay.inp
local probeEffect, probeSound = replay.probeEffect, replay.probeSound
local foes, foe, field, given, ready, bare =
	turrets.foes, turrets.foe, turrets.field, turrets.given, turrets.ready, turrets.bare
local ammoType, dressed, tick, state, asked, efficient, which =
	turrets.ammoType, turrets.dressed, turrets.tick, turrets.state, turrets.asked, turrets.efficient, turrets.which

local function scenario(name: string, seed: number, body: () -> ())
	turrets.scenario("defense-beams", name, seed, body)
end

--#region bullets that stay

local held: { any } = {}

-- A bullet that says whether it is there.
local function holdable(type_: any, team: any, x: number, y: number, damage: number): any
	local out = replay.probeBullet(type_, team, x, y, damage)
	local remove, rotationOf = out.remove, out.rotation
	out.here = true
	out.keepAlive = false
	out.isAdded = function(self: any): boolean
		return self.here
	end
	out.damageMultiplier = function(): number
		return 1.25
	end
	out.remove = function(self: any)
		remove(self)
		self.here = false
	end
	out.set = function(self: any, toX: number, toY: number)
		self.x, self.y = toX, toY
	end
	-- BulletComp's rotation() and rotation(angle).
	out.rotation = function(self: any, angle: number?): number?
		if angle == nil then
			return rotationOf(self)
		end
		self.vel:setAngle(angle)
		return nil
	end
	return out
end

local function hold(
	type_: any,
	owner: any,
	team: any,
	x: number,
	y: number,
	angle: number,
	lifetimeScl: number,
	aimX: number,
	aimY: number
): any
	local out = holdable(type_, team, x, y, type_.damage)
	out.owner = owner
	out.vel:trns(angle, 2)
	out.lifetime = f32(type_.lifetime * lifetimeScl)
	out.aimX, out.aimY = aimX, aimY
	table.insert(held, out)
	return out
end

local function keeps(type_: any, logged: boolean): any
	local create = type_.create
	type_.create = function(self: any, owner: any, team: any, x: any, y: any, angle: any, ...: any): any
		if logged then
			create(self, owner, team, x, y, angle, ...)
		end
		local _, _, lifetimeScl, _, _, aimX, aimY = ...
		return hold(self, owner, team, x, y, angle, lifetimeScl, aimX, aimY)
	end
	return type_
end

local function beamType(speed: number, damage: number, range: number): any
	return keeps(ammoType(speed, damage, range), true)
end

local function beam(bullets: any)
	row(S, int(bullets.size))
	for _, entry in bullets do
		local b = entry.bullet
		row(
			S,
			int((table.find(held, b) or 0) - 1),
			entry.x,
			entry.y,
			entry.rotation,
			entry.life,
			b.x,
			b.y,
			b.vel.x,
			b.vel.y,
			b.time,
			b.keepAlive,
			b.aimX,
			b.aimY,
			b.damage
		)
		b.keepAlive = false
	end
end

-- Now and then, what ends a beam before its time.
local function ends(i: number, bullets: any)
	if bullets.size == 0 then
		return
	end
	local b = bullets:first().bullet
	if i % 100 == 45 or i % 37 == 20 then
		b.here = false
	elseif i % 100 == 70 then
		b.owner = nil
	elseif i % 100 == 95 then
		b.type = nil
	end
end

local function barrels(shots: number, shotDelay: number): any
	local out = ShootBarrel.new()
	out.barrels = { -3, 1.5, 5, 3, 2, -5 }
	out.shots, out.shotDelay = shots, shotDelay
	return out
end

-- What a turret here answers itself: all of turretreplay's but handleBullet, which these take.
local CHEATS = {
	cheating = function(): boolean
		return given.cheats
	end,
}

local function reads(bytes: buffer): any
	return Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes)))
end

--#endregion

local tests: { [string]: () -> () } = {}

local function laser(wet: boolean)
	scenario(`laser-{wet}`, if wet then 201 else 200, function()
		local beamed = beamType(0, 30, 120)
		beamed.lifetime = 50
		beamed.optimalLifeFract = f32(0.4)
		local block = dressed(LaserTurret.new(`vectors-laser-{wet}`))
		block.shootType = beamed
		block.range = 120
		block.reload = 30
		block.shootDuration = 25
		block.firingMoveFract = f32(0.4)
		block.rotateSpeed = 9
		block.shootX = 1
		block.minWarmup = f32(0.2)
		block:consumePower(3)
		block.shoot = barrels(2, if wet then 4 else 0)
		if wet then
			block.liquidCapacity = 30
			block.hasLiquids = true
			block.coolantMultiplier = 2
			block:consume(ConsumeCoolant.new(f32(0.4))):updateBool(false)
		end
		block.activationTime = 12
		block:init()
		table.clear(held)
		local b = ready(block, 1200, CHEATS)
		row(S, block.coolant ~= nil)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.flare, false, false)
		b:placed()
		for i = 0, 259 do
			tick()
			if i == 60 then
				b:applyBoost(1.5, 100)
			end
			field(i)
			efficient(b, i)
			b.power.status = b.efficiency
			given.cheats = i % 90 > 75
			if wet and i % 5 == 0 and i % 130 < 100 then
				b.liquids:add(if i < 130 then Liquids.water else Liquids.cryofluid, 1.5)
			end
			ends(i, b.bullets)
			b:updateTile()
			state(b)
			beam(b.bullets)
			if wet then
				row(S, b.liquids:currentAmount())
			end
			if i % 10 == 5 then
				asked(b)
			end
		end
	end)
end

tests["LaserTurret holds its beam, then waits out its reload"] = function()
	laser(false)
end

tests["LaserTurret's reload is paid for in coolant, where it takes any"] = function()
	laser(true)
end

local function continuous(wet: boolean)
	scenario(`continuous-{wet}`, if wet then 203 else 202, function()
		local beamed: any
		if wet then
			beamed = beamType(0, 30, 120)
		else
			-- One of upstream's own continuous types, for its damage interval.
			beamed = keeps(ContinuousBulletType.new(), false)
			beamed.shootEffect, beamed.smokeEffect = Fx.none, Fx.none
			beamed.speed = 0
		end
		beamed.damage = 30
		beamed.lifetime = 40
		beamed.optimalLifeFract = f32(0.6)
		local block = dressed(ContinuousTurret.new(`vectors-continuous-{wet}`))
		block.shootType = beamed
		block.range = 110
		block.rotateSpeed = 6
		block.shootY = 3
		block.recoil = 2.5
		block.minWarmup = f32(0.3)
		if wet then
			block.aimChangeSpeed = 1.5
			block.scaleDamageEfficiency = true
			block.liquidCapacity = 10
			block:consumeLiquid(Liquids.water, f32(0.1))
			block.shoot = barrels(2, 0)
		end
		block:init()
		table.clear(held)
		local b = ready(block, 1202, CHEATS)
		row(S, b.lastLength)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.flare, false, false)
		for i = 0, 239 do
			tick()
			if i == 60 then
				b:applyBoost(1.5, 100)
			end
			field(i)
			efficient(b, i)
			if i % 30 > 20 then
				b.efficiency = f32(b.efficiency * f32(1.6))
			end
			if wet and i % 8 == 0 then
				b.liquids:set(Liquids.water, i % 80 / 8)
			end
			ends(i, b.bullets)
			b:updateTile()
			state(b)
			beam(b.bullets)
			row(S, b.lastLength, b:useAmmo() == beamed, b:peekAmmo() == beamed)
			if i % 10 == 5 then
				asked(b)
			end
		end
		saved(b)
		local other = turrets.made(block, CHEATS)
		for revision = 1, 3, 2 do
			other:read(reads(buffer.fromstring("\64\0\0\0\65\0\0\0\66\0\0\0")), revision)
			row(S, other.reloadCounter, other.rotationField, other.lastLength)
		end
	end)
end

tests["ContinuousTurret keeps its bullet alive while it fires"] = function()
	continuous(false)
end

tests["ContinuousTurret's point follows its target at its own speed"] = function()
	continuous(true)
end

tests["ContinuousLiquidTurret fires what its liquid makes"] = function()
	scenario("continuous-liquid", 204, function()
		local water, slag = beamType(0, 3, 80), beamType(0, 8, 80)
		water.ammoMultiplier = f32(0.7)
		water.rangeChange = 12
		slag.ammoMultiplier = 2
		water.lifetime, slag.lifetime = 40, 40
		local block = dressed(ContinuousLiquidTurret.new("vectors-continuous-liquid"))
		block.shootEffect = probeEffect(15)
		block.smokeEffect = probeEffect(16)
		block:ammo({ Liquids.water, water, Liquids.slag, slag })
		block.range = 90
		block.rotateSpeed = 8
		block.liquidConsumed = 0.25
		block.liquidCapacity = 8
		block:init()
		table.clear(held)
		local b = ready(block, 1204, CHEATS)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.flare, false, false)
		local fed = { Liquids.water, Liquids.slag, Liquids.oil, Liquids.water }
		for i = 0, 279 do
			tick()
			field(i)
			efficient(b, i)
			for _, liquid in { Liquids.water, Liquids.slag, Liquids.oil } do
				row(S, b:acceptLiquid(nil, liquid))
			end
			local liquid = fed[(i // 70) % 4 + 1]
			if i % 70 < 45 and i % 3 == 0 and b:acceptLiquid(nil, liquid) then
				b:handleLiquid(nil, liquid, f32(0.9))
			end
			-- What none of its bullets take, as a payload could have held it.
			if i == 140 then
				b.liquids:clear()
				b.liquids:add(Liquids.oil, 1)
			elseif i == 160 then
				b.liquids:clear()
			end
			b.liquids:remove(b.liquids:current(), math.min(0.25, b.liquids:currentAmount()))
			ends(i, b.bullets)
			b:updateTile()
			state(b)
			beam(b.bullets)
			row(
				S,
				b.liquids:currentAmount(),
				b:hasCorrectAmmo(),
				b:hasAmmo(),
				b:shouldActiveSound(),
				b:getAmmoFraction(),
				b:getAmmoContent() == Liquids.slag,
				b:getAmmoContent() == nil,
				b:senseObject(LAccess.currentAmmoType) == Liquids.water,
				b:useAmmo() == b:peekAmmo(),
				b:peekAmmo() == nil,
				b:acceptItem(nil, Items.copper)
			)
			if i % 10 == 5 then
				asked(b)
			end
		end
	end)
end

tests["PayloadAmmoTurret fires the payloads it holds, in their order"] = function()
	scenario("payload", 205, function()
		local light, heavy = ammoType(4, 30, 120), ammoType(3, 80, 120)
		local block = dressed(PayloadAmmoTurret.new("vectors-payload"))
		block:ammo({ Blocks.copperWall, light, Blocks.titaniumWall, heavy })
		block.range = 120
		block.reload = 14
		block.rotateSpeed = 12
		block.maxAmmo = 4
		block:init()
		-- Java's map hands its keys back by their address, so a run's order is its own.
		assert.equal(#block.ammoKeys, 2)
		block.ammoKeys = { Blocks.copperWall, Blocks.titaniumWall }
		local b = ready(block, 1205)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.flare, false, false)
		local walls = { Blocks.titaniumWall, Blocks.copperWall, Blocks.thoriumWall }
		for i = 0, 199 do
			tick()
			field(i)
			efficient(b, i)
			if i % 6 == 2 and i % 80 < 60 then
				local wall = walls[inp:randomInt(2) + 1]
				local payload = {
					content = function(): any
						return wall
					end,
				}
				local takes = b:acceptPayload(nil, payload)
				row(S, takes)
				if takes then
					b:handlePayload(nil, payload)
				end
			end
			given.cheats = i % 50 > 45
			b:updateTile()
			state(b)
			row(
				S,
				int(b.payloads:total()),
				b:getPayloads() == b.payloads,
				b:currentAmmo() == nil,
				b:currentAmmo() == Blocks.copperWall,
				b:getAmmoContent() == b:currentAmmo(),
				b:peekAmmo() == heavy,
				b:peekAmmo() == light,
				block.consumers[1]:efficiency(b)
			)
			if i % 10 == 5 then
				asked(b)
			end
		end
		b.payloads:clear()
		row(S, b:useAmmo() == nil, b:peekAmmo() == nil, b:getAmmoContent() == nil)
		b.payloads:add(Blocks.titaniumWall, 2)
		-- One kind, since the order of more is again the map's.
		saved(b)
		b.payloads:add(Blocks.copperWall, 1)
		b.payloads:add(Blocks.thoriumWall, 1)
		local out: any = ReusableByteOutStream.new(64)
		b:write(Writes.new(DataOutputStream.new(out)))
		local other = turrets.made(block)
		other:read(reads(out:toByteArray()), b:version())
		row(
			S,
			int(other.payloads:total()),
			int(other.payloads:get(Blocks.titaniumWall)),
			int(other.payloads:get(Blocks.thoriumWall))
		)
	end)
end

local function pointDefense(wet: boolean)
	scenario(`point-defense-{wet}`, if wet then 207 else 206, function()
		local block = PointDefenseTurret.new(`vectors-point-defense-{wet}`)
		block.range = 90
		block.reload = 7
		block.rotateSpeed = 12
		block.shootCone = 8
		block.bulletDamage = 25
		block.shootLength = 4.5
		block.color = Color.valueOf("12345678")
		block.beamEffect = probeEffect(20)
		block.shootEffect = probeEffect(21)
		block.hitEffect = probeEffect(22)
		block.coolEffect = probeEffect(14)
		block.shootSound = probeSound()
		if wet then
			block.liquidCapacity = 30
			block.hasLiquids = true
			block.coolant = block:consume(ConsumeCoolant.new(f32(0.3)))
		end
		block:init()
		-- The bullets, by where they were asked for.
		local flying: { any } = {}
		Groups.bullet = {
			intersect = function(_self: any, x: number, y: number, width: number, height: number): any
				call(replay.INTERSECT, x, y, width, height)
				return Seq.with(table.unpack(flying))
			end,
		}
		Vars.state.rules.blockDamageMultiplier = f32(1.2)
		local b = bare(block, 1206)
		local plain, tough = BulletType.new(), BulletType.new()
		tough.hittable = false
		for i = 0, 239 do
			tick()
			efficient(b, i)
			b.optionalEfficiency = b.efficiency
			if i % 12 == 0 then
				table.clear(flying)
				for _ = 1, 4 do
					local type_ = if inp:chance(0.2) then tough else plain
					local team = if inp:chance(0.2) then Team.sharded else Team.crux
					local x, y = f32(160 + inp:range(100)), f32(160 + inp:range(100))
					table.insert(flying, holdable(type_, team, x, y, inp:random(1, 80)))
				end
			end
			if b.target ~= nil then
				if i % 40 == 17 then
					b.target.here = false
				elseif i % 40 == 27 then
					b.target.team = Team.sharded
				end
				if i % 80 == 37 then
					b.target.type = tough
				elseif i % 80 == 77 then
					-- A bullet given back to its pool has no type, and is in no group.
					local at = table.find(flying, b.target)
					if at ~= nil then
						table.remove(flying, at)
					end
					b.target.type = nil
				end
			end
			if wet and i % 5 == 0 then
				b.liquids:add(Liquids.water, f32(1.2))
			end
			b:updateTile()
			row(
				S,
				int(if b.target == nil then -1 else (table.find(flying, b.target) or 0) - 1),
				if b.target == nil then 0 else b.target.damage,
				b.rotationField,
				b.reloadCounter,
				b:shouldConsume(),
				b:estimateDps(),
				b:range(),
				b:buildRotation(),
				if wet then b.liquids:currentAmount() else 0
			)
		end
		saved(b)
		b:read(reads(buffer.fromstring("\66\0\0\0")), 0)
		row(S, b.rotationField)
	end)
end

tests["PointDefenseTurret shoots down the nearest bullet it can"] = function()
	pointDefense(false)
end

tests["PointDefenseTurret reloads faster with coolant"] = function()
	pointDefense(true)
end

local function tractor(wet: boolean)
	scenario(`tractor-{wet}`, if wet then 209 else 208, function()
		local headless, before = Vars.headless, Vars.control
		local block = TractorBeamTurret.new(`vectors-tractor-{wet}`)
		block.range = 110
		block.rotateSpeed = 11
		block.force = 4
		block.targetGround = wet
		block.shootSound = probeSound()
		block.shootSoundVolume = f32(0.6)
		block.coolEffect = probeEffect(14)
		if wet then
			block.scaledForce = 6
			block.damage = f32(0.3)
			block.status = StatusEffects.burning
			block.statusDuration = 40
			block.statusChance = f32(0.4)
			block.liquidCapacity = 30
			block.hasLiquids = true
			block.coolant = block:consume(ConsumeCoolant.new(3))
		else
			block.activationTime = 20
		end
		block:init()
		Vars.state.rules.blockDamageMultiplier = f32(1.2)
		local b = bare(block, 1208)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.flare, false, false)
		foe(UnitTypes.horizon, false, false)
		-- Wide enough that how far its edge reaches matters.
		for _, unit in foes do
			unit.hitSize = 45
		end
		b:placed()
		-- A client's beam can be heard. Only the update runs as a client's.
		local control = {
			sound = {
				loop = function(_: any, sound: any, pos: any, volume: number)
					call(replay.BEAM, sound == block.shootSound, pos:getX(), pos:getY(), volume)
				end,
			},
		}
		for i = 0, 259 do
			tick()
			if i == 60 then
				b:applyBoost(1.5, 100)
			end
			field(i)
			efficient(b, i)
			if i % 50 == 30 then
				b.efficiency = f32(0.02)
			end
			if b.target ~= nil and i % 60 == 57 then
				b.target.team = Team.sharded
			end
			if b.target ~= nil and i % 60 == 59 then
				for _, unit in foes do
					unit.team = Team.crux
				end
			end
			if wet and i % 5 == 0 and i % 130 < 100 then
				b.liquids:add(if i < 130 then Liquids.water else Liquids.cryofluid, if i % 60 < 30 then f32(1.2) else 9)
			end
			Vars.headless, Vars.control = i % 7 > 4, control
			local ok, err = pcall(b.updateTile, b)
			Vars.headless, Vars.control = headless, before
			if not ok then
				error(err, 0)
			end
			row(
				S,
				which(b.target),
				b.rotationField,
				b.lastX,
				b.lastY,
				b.strength,
				b.any,
				b.coolantMultiplier,
				b.activationTimer,
				b:shouldConsume(),
				b:estimateDps(),
				int(b:status().ordinal),
				if wet then b.liquids:currentAmount() else 0
			)
		end
		saved(b)
		b:read(reads(buffer.fromstring("\66\0\0\0")), 0)
		row(S, b.rotationField)
	end)
end

tests["TractorBeamTurret pulls what flies"] = function()
	tractor(false)
end

tests["TractorBeamTurret wears down and sets alight what it holds, harder with coolant"] = function()
	tractor(true)
end

--#region a unit that builds

-- What a unit asked to build does, in codes past the turrets'.
local LOGIC = 45

-- The unit a build turret holds.
local Builder: any = {}
Builder.__index = Builder

function Builder.isPlayer(self: any): boolean
	return self.player
end
function Builder.setTile(self: any, tile: any)
	self.tile = tile
	self.maxHealth = tile.block.health
	self.health = tile.health
	self.x, self.y = tile.x, tile.y
end
function Builder.setTeam(self: any, team: any)
	self.team = team
end
function Builder.buildPlan(self: any): any
	return if self.plans.size == 0 then nil else self.plans:first()
end
function Builder.addBuild(self: any, plan: any)
	-- BuilderComp's: it can't while its speed is 0, and takes the place of a plan at the same one.
	if self.buildSpeedMultiplier <= 0 then
		return
	end
	self.plans:removeBoolf(function(other: any): boolean
		return other.x == plan.x and other.y == plan.y
	end)
	self.plans:addLast(plan)
end
function Builder.activelyBuilding(self: any): boolean
	return self.active and self.plans.size > 0
end
function Builder.lookAt(self: any, angle: number)
	call(replay.LOOK, angle)
	self.rotation = Angles.moveToward(self.rotation, angle, 12)
end
function Builder.updateBuildLogic(self: any)
	call(
		LOGIC,
		self.updateBuilding,
		self.buildSpeedMultiplier,
		self.speedMultiplier,
		self.rotation,
		int(self.plans.size),
		int(self.team.id),
		self.x
	)
end
function Builder.sense(_self: any, sensor: any): number
	return if sensor == LAccess.buildX then 7 else 8
end
function Builder.senseObject(_self: any, sensor: any): any
	return if sensor == LAccess.building then Blocks.copperWall else Blocks.titaniumWall
end

-- Another unit that builds.
local function friend(x: number, y: number): any
	local out = replay.unitOf(UnitTypes.poly, Team.sharded)
	out.valid, out.able, out.active = true, true, true
	out.plan = nil
	out.hitSize = 9
	out.isValid = function(self: any): boolean
		return self.valid
	end
	out.canBuild = function(self: any): boolean
		return self.able
	end
	out.activelyBuilding = function(self: any): boolean
		return self.active
	end
	out.buildPlan = function(self: any): any
		return self.plan
	end
	out:set(x, y)
	return out
end

local function construct(x: number, y: number, current: any)
	local block = ConstructBlock.get(1)
	replay.put(block, Team.sharded, x * 8, y * 8).current = current
end

local function indexIn(all: { any }, plan: any): any
	return int((table.find(all, plan) or 0) - 1)
end

local function buildState(b: any, all: { any }, friendly: any)
	row(
		S,
		b.rotationField,
		b.warmupField,
		if b.lastPlan == nil then int(-1) else indexIn(all, b.lastPlan),
		b.following ~= nil,
		b.following == friendly,
		b.efficiency,
		b.potentialEfficiency,
		b:shouldConsume(),
		b:buildRotation(),
		b:warmup(),
		b:isControlled()
	)
	b.unitField.plans:each(function(plan: any)
		local id = if plan.block == nil then -1 else plan.block.id
		row(S, int(plan.x), int(plan.y), int(plan.rotation), plan.breaking, int(id))
	end)
	Team.sharded:data().plans:each(function(plan: any)
		row(S, indexIn(all, plan))
	end)
end

tests["BuildTurret rebuilds what was destroyed, and follows units that build"] = function()
	scenario("building", 210, function()
		local block = BuildTurret.new("vectors-build")
		block.range = 110
		block.size = 1
		block.health = 300
		block.targetInterval = 6
		-- It makes the unit's type last, which the units lane brings. The type here is a stand-in's.
		pcall(block.init, block)
		block.unitType = {
			create = function(_self: any, team: any): any
				return setmetatable({
					team = team,
					plans = Queue.new(),
					player = false,
					active = false,
					rotation = 0,
					updateBuilding = false,
					buildSpeedMultiplier = 1,
					speedMultiplier = 1,
				}, Builder)
			end,
		}
		local b = bare(block, 1210)
		local unit = b.unitField
		row(S, b:buildRotation(), b:canControl(), b:unit() == unit, unit.maxHealth, unit.x, unit.y, block.elevation)
		local data = Team.sharded:data()
		local rules, world = Vars.state.rules, Vars.world
		local cores, present = data.cores, data.plans
		data.cores = Seq.with({ items = ItemModule.new(), team = Team.sharded })
		data.plans = Queue.new()
		data.cores:first().items:add(Items.copper, 1000)
		world:tile(15, 20):setFloor(Blocks.deepwater)
		-- Pathfinder listens for this itself, and Java's probe is one.
		local function changed(event: any)
			Vars.pathfinder:updateTile(event.tile)
		end
		Events.on(EventType.TileChangeEvent, changed)
		world:tile(17, 17):setBlock(Blocks.copperWall, Team.sharded, 0)
		Events.remove(EventType.TileChangeEvent, changed)
		construct(23, 18, Blocks.copperWall)
		construct(2, 3, Blocks.copperWall)
		local all = {
			Teams.BlockPlan.new(2, 2, 0, Blocks.copperWall, nil),
			Teams.BlockPlan.new(15, 20, 0, Blocks.copperWall, nil),
			Teams.BlockPlan.new(22, 20, 0, Blocks.copperWall, nil),
			Teams.BlockPlan.new(20, 25, 0, Blocks.titaniumWall, nil),
			Teams.BlockPlan.new(24, 24, 1, Blocks.copperWall, nil),
			Teams.BlockPlan.new(25, 14, 3, Blocks.copperWall, nil),
		}
		for _, plan in all do
			data.plans:addLast(plan)
		end
		-- Beside the third, each with one of its coordinates.
		table.insert(all, Teams.BlockPlan.new(22, 24, 0, Blocks.copperWall, nil))
		table.insert(all, Teams.BlockPlan.new(24, 20, 0, Blocks.copperWall, nil))
		local friendly, other, breaker = friend(170, 150), friend(120, 180), friend(0, 0)
		local someone = {
			builder = true,
			isBuilder = function(self: any): boolean
				return self.builder
			end,
			unit = function(): any
				return breaker
			end,
		}
		local ok, err = pcall(function()
			for i = 0, 899 do
				tick()
				efficient(b, i)
				unit.active = i % 17 > 3
				unit.player = i >= 370 and i < 385
				rules.infiniteResources = i >= 60 and i < 100
				rules.teams:get(Team.sharded).infiniteResources = i >= 200 and i < 215
				if i == 60 then
					b:applyBoost(1.5, 100)
				end
				if i == 30 or i == 260 then
					b:applyHealSuppression(15)
				end
				if i == 90 then
					unit.plans:addFirst(BuildPlan.new(20, 20, 0, Blocks.copperWall))
				end
				if i % 30 == 29 and unit.plans.size > 0 then
					unit.plans:removeFirst()
				end
				if i % 50 == 45 and b.lastPlan ~= nil then
					b.lastPlan.removed = true
				end
				if i % 50 == 48 then
					for _, plan in all do
						plan.removed = false
					end
				end
				if i == 105 or i == 235 then
					unit.plans:clear()
					unit.plans:add(BuildPlan.new(17, 17))
				end
				if i == 112 then
					world:tile(17, 17).build.team = Team.crux
				elseif i == 220 then
					world:tile(17, 17).build.team = Team.sharded
				end
				-- Ground that turns to water under what is being built.
				if i == 123 or i == 135 then
					for k = 3, 6 do
						world:tile(all[k].x, all[k].y):setFloor(if i == 123 then Blocks.deepwater else Blocks.stone)
					end
				end
				-- Someone breaks what it builds.
				if i == 140 then
					data.players:add(someone)
				elseif i == 200 then
					data.players:clear()
				end
				someone.builder = i % 20 > 5
				breaker.active = i % 9 > 2
				breaker.plan = if unit.plans.size > 0 and i % 7 > 1
					then BuildPlan.new(unit.plans:first().x, unit.plans:first().y)
					else BuildPlan.new(1, 1)
				if i % 13 < 4 then
					breaker.plan = BuildPlan.new(breaker.plan.x, breaker.plan.y, 0, Blocks.copperWall)
				end
				-- Nothing left to rebuild: it follows a unit that builds.
				if i == 240 then
					data.plans:clear()
				elseif i == 330 then
					data.plans:addLast(all[3])
					data.plans:addLast(all[1])
				end
				friendly.valid = i % 90 < 86 and (i < 100 or i > 125)
				friendly.active = i % 70 < 64
				friendly.able = i < 300 or i > 310
				friendly.plan = if i % 40 < 33
					then BuildPlan.new(23, 18, 0, Blocks.copperWall)
					elseif i % 40 < 36 then BuildPlan.new(2, 3, 0, Blocks.copperWall)
					elseif i % 80 < 40 then BuildPlan.new(21, 21, 0, Blocks.copperWall)
					else BuildPlan.new(17, 17, 0, Blocks.copperWall)
				other.plan = BuildPlan.new(23, 18, 2, if i % 100 < 50 then Blocks.copperWall else Blocks.titaniumWall)
				other.active = i % 60 > 30
				if i >= 420 then
					-- Its own plans, some on a block half built over water, with someone breaking them.
					if i == 420 then
						world:tile(23, 18):setFloor(Blocks.deepwater)
						data.players:add(someone)
					elseif i == 880 then
						data.players:clear()
					end
					if i % 80 == 40 then
						data.plans:clear()
						for _, k in { 7, 3, 8, 1 } do
							data.plans:addLast(all[k])
						end
					end
					if i % 20 == 0 then
						unit.plans:clear()
						unit.plans:add(
							if i % 80 == 0
								then BuildPlan.new(23, 18, 0, Blocks.copperWall)
								elseif i % 80 == 20 then BuildPlan.new(23, 18, 0, Blocks.titaniumWall)
								else BuildPlan.new(22, if i % 80 == 40 then 20 else 24, 0, Blocks.copperWall)
						)
					end
					if i % 160 < 120 and unit.plans.size > 0 then
						someone.builder, breaker.active = true, true
						breaker.plan = BuildPlan.new(unit.plans:first().x, unit.plans:first().y)
					end
					friendly.valid, other.valid, friendly.able, other.able = false, false, false, false
				end
				data.unitTree = nil
				data:tree():insert(friendly)
				data:tree():insert(other)
				if i % 100 == 95 then
					unit.team = Team.derelict
					unit.x, unit.y = 0, 0
				end
				b:updateTile()
				buildState(b, all, friendly)
				if i % 60 == 40 then
					saved(b)
				end
			end
			unit.plans:clear()
			unit.plans:add(BuildPlan.new(17, 17))
			unit.plans:add(BuildPlan.new(22, 20, 1, Blocks.sorter, Items.lead))
			b.rotationField = 77
			saved(b)
			local read = replay.put(block, Team.sharded, 160, 160)
			read.unitField.plans:add(BuildPlan.new(1, 1))
			replay.load(b, read, 0)
			buildState(read, all, friendly)
			row(S, read.unitField.plans:last().config == Items.lead)
			row(
				S,
				b:sense(LAccess.buildX),
				b:sense(LAccess.buildY),
				b:sense(LAccess.maxHealth),
				b:sense(LAccess.x),
				b:senseObject(LAccess.building) == Blocks.copperWall,
				b:senseObject(LAccess.breaking) == Blocks.titaniumWall,
				b:senseObject(LAccess.type) == block
			)
			unit.team = Team.derelict
			row(S, b:unit() == b.unitField, int(b:unit().team.id), b:isControlled())
		end)
		data.cores, data.plans, data.unitTree = cores, present, nil
		data.players:clear()
		rules.infiniteResources = false
		rules.teams:get(Team.sharded).infiniteResources = false
		if not ok then
			error(err, 0)
		end
	end)
end

--#endregion

return keep({}, tests)
