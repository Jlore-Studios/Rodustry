--!strict
-- Rodustry: original file (GPL-3.0).
-- The turrets' buildings at work, held to Java's bit for bit (tools/extract/VectorsDefenseTurrets.java, which has the
-- same scenarios in the same order). Each drives one turret against foes that move around it, through the real Units
-- and Predict. The bullet types log what they are asked to make.
--
-- A turret makes itself a unit (UnitTypes.block's). turretreplay's gunner stands in for it here, and for the one in Java, so
-- that a player can take it over.

local assert = require("../../../../../assert")
local keep = require("../../../../../keep")
local replay: any = require("../../../../../defensereplay")
local Blocks: any = require("../../../../../../src/core/content/Blocks")
local ByteArrayInputStream = require("../../../../../../src/core/java/ByteArrayInputStream")
local ConsumeCoolant: any = require("../../../../../../src/core/world/consumers/ConsumeCoolant")
local ConsumeItemFilter: any = require("../../../../../../src/core/world/consumers/ConsumeItemFilter")
local ContentData: any = require("../../../../../../src/core/content/ContentData")
local ContentType: any = require("../../../../../../src/core/ctype/ContentType")
local DataInputStream = require("../../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../../src/core/java/DataOutputStream")
local Effect: any = require("../../../../../../src/core/entities/Effect")
local Fires: any = require("../../../../../../src/core/entities/Fires")
local Items: any = require("../../../../../../src/core/content/Items")
local LAccess: any = require("../../../../../../src/core/logic/LAccess")
local LiquidTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/LiquidTurret")
local Liquids: any = require("../../../../../../src/core/content/Liquids")
local Num = require("../../../../../../src/core/java/Num")
local PowerTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/PowerTurret")
local Reads = require("../../../../../../src/core/arc/util/io/Reads")
local ReusableByteOutStream: any = require("../../../../../../src/core/arc/util/io/ReusableByteOutStream")
local ShootAlternate: any = require("../../../../../../src/core/entities/pattern/ShootAlternate")
local ShootBarrel: any = require("../../../../../../src/core/entities/pattern/ShootBarrel")
local ShootHelix: any = require("../../../../../../src/core/entities/pattern/ShootHelix")
local ShootPattern: any = require("../../../../../../src/core/entities/pattern/ShootPattern")
local ShootSpread: any = require("../../../../../../src/core/entities/pattern/ShootSpread")
local Team: any = require("../../../../../../src/core/game/Team")
local Turret: any = require("../../../../../../src/core/world/blocks/defense/turrets/Turret")
local UnitSorts: any = require("../../../../../../src/core/entities/UnitSorts")
local UnitTypes: any = require("../../../../../../src/core/content/UnitTypes")
local Vars: any = require("../../../../../../src/core/Vars")
local Writes = require("../../../../../../src/core/arc/util/io/Writes")
local turrets: any = require("../../../../../turretreplay")

local f32 = Num.f32
local S, int, row, put, saved, inp, indexed, probeEffect =
	replay.S, replay.int, replay.row, replay.put, replay.saved, replay.inp, replay.indexed, replay.probeEffect
local foes, foe, field, given, made, ready =
	turrets.foes, turrets.foe, turrets.field, turrets.given, turrets.made, turrets.ready
local ammoType, dressed, tick, state, asked, efficient =
	turrets.ammoType, turrets.dressed, turrets.tick, turrets.state, turrets.asked, turrets.efficient
local item, run, crux = turrets.item, turrets.run, turrets.crux

local function scenario(name: string, seed: number, body: () -> ())
	turrets.scenario("defense-turrets", name, seed, body)
end

local tests: { [string]: () -> () } = {}

tests["Each turret and bullet of the game prefers the units Java's does"] = function()
	scenario("sorts", 99, function()
		local sorts =
			{ UnitSorts.closest, UnitSorts.farthest, UnitSorts.strongest, UnitSorts.weakest, UnitSorts.groupedField }
		-- The game's own, without the ones the other tests here make.
		local function own(typeName: string): { any }
			local list = {}
			for id = 0, #ContentData.entries(typeName) - 1 do
				table.insert(list, Vars.content:getByID(ContentType[typeName], id))
			end
			return list
		end
		for _, block in own("block") do
			if Turret.instanceOf(block) then
				row(S, int(block.id), int((table.find(sorts, block.unitSort) or 0) - 1))
			end
		end
		for _, bullet in own("bullet") do
			row(S, int(bullet.id), int((table.find(sorts, bullet.unitSort) or 0) - 1))
		end
	end)
end

tests["ItemTurret tracks what is near, turns to it and fires"] = function()
	scenario("turret-plain", 100, function()
		local copper, graphite = ammoType(2.5, 9, 110), ammoType(3.5, 18, 126)
		copper.ammoMultiplier = 2
		copper.inaccuracy = 1
		graphite.ammoMultiplier = 4.5
		graphite.reloadMultiplier = f32(0.6)
		graphite.rangeChange = 16
		graphite.inaccuracy = 2
		local block = item("vectors-plain", { Items.copper, copper, Items.graphite, graphite })
		block.range = 110
		block.reload = 14
		block.inaccuracy = 4
		block.velocityRnd = f32(0.1)
		block.lifeRnd = f32(0.15)
		block.xRand = 2
		block.recoil = 1.5
		block.recoils = 1
		block.rotateSpeed = 14
		block:init()
		local b = ready(block, 1100)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.flare, false, false)
		foe(UnitTypes.fortress, true, false)
		crux(Blocks.copperWall, 200, 160)
		run(b, 200, { Items.copper, Items.graphite }, function(i)
			if i >= 80 and i < 110 then
				for _, unit in foes do
					unit.seen = false
				end
			end
		end)
	end)
end

-- One that holds still as it charges, one that moves and reloads meanwhile, and one that aims without the delay.
local function charge(kind: number)
	scenario(`turret-charge-{kind}`, 110 + kind, function()
		local ammo = ammoType(4, 30, 150)
		ammo.ammoMultiplier = 3
		ammo.scaleLife = true
		ammo.minRangeChange = 5
		ammo.rangeChange = -10
		local block = item(`vectors-charge-{kind}`, { Items.copper, ammo })
		block.range = 150
		block.minRange = 40
		block.reload = 30
		block.extraLife = f32(0.05)
		block.extraVelocity = f32(0.2)
		block.scaleLifetimeOffset = f32(0.1)
		block.moveWhileCharging = kind == 1
		block.reloadWhileCharging = kind == 1
		block.accurateDelay = kind ~= 2
		block.targetBlocks = kind ~= 1
		ammo.targetBlocks = kind ~= 2
		block.shootCone = 30
		block.shoot = ShootPattern.new()
		block.shoot.firstShotDelay = 12
		block.shoot.shotDelay = 5
		block.shoot.shots = 3
		block:init()
		local b = ready(block, 1101)
		crux(Blocks.copperWall, 240, 160)
		foe(UnitTypes.mace, true, false)
		foe(UnitTypes.horizon, false, false)
		run(b, 220, { Items.copper }, function(i)
			b.dead = i > 200
		end)
	end)
end

tests["A turret that charges holds still, and its shots come late"] = function()
	charge(0)
end

tests["A turret that charges can move and reload meanwhile"] = function()
	charge(1)
end

tests["A turret that charges can aim as if it didn't"] = function()
	charge(2)
end

tests["A turret's barrels take turns, each with its recoil"] = function()
	scenario("turret-barrels", 102, function()
		local ammo, other = ammoType(5, 12, 100), ammoType(0, 12, 100)
		ammo.ammoMultiplier = 5
		other.ammoMultiplier = 1
		other.shootPattern = ShootSpread.new(3, 7)
		local block = item("vectors-barrels", { Items.graphite, ammo, Items.silicon, other })
		block.range = 100
		block.reload = 9
		block.maxAmmo = 24
		block.shoot = ShootAlternate.new()
		block.shoot.spread, block.shoot.barrels, block.shoot.shots, block.shoot.shotDelay = 4, 3, 2, 3
		block.recoils = 3
		block.recoilTime = 20
		block.consumeAmmoOnce = false
		block.ammoPerShot = 2
		block.linearWarmup = true
		block.shootWarmupSpeed = f32(0.05)
		block.minWarmup = f32(0.6)
		block.warmupMaintainTime = 15
		block.shootX = 1.5
		block.shootY = 3
		block.ammoEjectBack = 5
		block.shake = 2
		block.shootSoundVolume = f32(0.7)
		block.shootEffect = probeEffect(15)
		block.smokeEffect = probeEffect(16)
		block.rotate = false
		block:init()
		local b = ready(block, 1102)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.flare, false, true)
		b:applyBoost(1.5, 100)
		-- A shake reaches only a client's camera, so Java's says nothing here.
		local shake, shaken = Effect.shake, 0
		Effect.shake = function(intensity: number, duration: number, at: any)
			assert.truthy(intensity == 2 and duration == 2 and rawequal(at, b))
			shaken += 1
		end
		local ok, err = pcall(run, b, 240, { Items.graphite, Items.silicon, Items.silicon }, function() end)
		Effect.shake = shake
		assert.truthy(ok, err)
		assert.equal(shaken, b.totalShots, "each shot shakes")
		b.reloadCounter = block.reload
		b.isShootingField = false
		state(b)
	end)
end

tests["A heated turret for the air tracks past its range, and tells the fog"] = function()
	scenario("turret-heat", 103, function()
		local ammo, far = ammoType(3, 12, 90), ammoType(0.8, 12, 90)
		ammo.unitSort = UnitSorts.strongest
		far.rangeChange = 24
		local block = item("vectors-heat", { Items.copper, ammo, Items.graphite, far })
		block.range = 90
		block.trackingRange = 150
		block.rotateSpeed = 12
		block.reload = 16
		block.targetGround = false
		block.heatRequirement = 10
		block.maxHeatEfficiency = 2
		block.activationTime = 25
		block.fogRadiusMultiplier = 0.5
		block.targetInterval = 3
		block.newTargetInterval = 25
		block:init()
		local b = ready(block, 1103)
		local told, changed, last = 0, 0, 0
		Vars.state.rules.fog = true
		Vars.fogControl = {
			forceUpdate = function(_self: any, team: any, build: any)
				assert.equal(team, Team.sharded)
				assert.truthy(rawequal(build, b))
				told += 1
			end,
		}
		foe(UnitTypes.flare, false, false)
		foe(UnitTypes.horizon, false, false)
		foe(UnitTypes.dagger, true, false)
		b:placed()
		for _, amount in { 0, 4, 10, 15, 35 } do
			for cheat = 0, 1 do
				b.heatReq = amount
				given.cheats = cheat == 1
				b.efficiency = f32(0.8)
				b:updateEfficiencyMultiplier()
				row(S, b.efficiency)
			end
		end
		given.cheats = false
		b.heatReq = 0
		run(b, 320, { Items.copper, Items.copper, Items.graphite }, function(i)
			given.heat = if i % 80 < 10 then 0 else 3 + i % 40
			row(S, b.lastRangeChange)
			if b.lastRangeChange ~= last then
				last = b.lastRangeChange
				changed += 1
			end
		end)
		if b.lastRangeChange ~= last then
			changed += 1
		end
		assert.truthy(told > 0, "the fog was told")
		assert.equal(told, changed, "once for each change")
	end)
end

tests["A healing turret aims at hurt blocks, and coolant speeds it up"] = function()
	scenario("turret-heal", 104, function()
		local ammo = ammoType(3, 12, 120)
		ammo.collidesTeam = true
		ammo.healPercent = 5
		ammo.reloadMultiplier = f32(1.3)
		local block = item("vectors-heal", { Items.silicon, ammo })
		block.range = 120
		block.reload = 25
		block.targetHealing = true
		block.liquidCapacity = 15
		block.hasLiquids = true
		block.coolant = block:consume(ConsumeCoolant.new(f32(0.2)))
		block.coolantMultiplier = 3
		block:init()
		local b = ready(block, 1104)
		foe(UnitTypes.dagger, true, false)
		for k = 0, 1 do
			local hurt = put(Blocks.copperWall, Team.sharded, 120 + k * 80, 176)
			hurt.health = 40
			table.insert(indexed, hurt)
		end
		run(b, 220, { Items.silicon }, function(i)
			foes[1].seen = foes[1].seen and i % 90 < 45
			if i == 120 then
				indexed[1].health = indexed[1].maxHealth
			end
			b.optionalEfficiency = if i % 50 < 44 then b.efficiency else 1
			if i % 20 == 2 and i < 160 then
				b:handleLiquid(nil, if i < 100 then Liquids.water else Liquids.cryofluid, if i == 102 then 0 else 3)
				if i == 82 then
					b.liquids:clear()
				end
			end
			row(S, b.liquids:currentAmount())
		end)
	end)
end

tests["A turret that always shoots needs no target"] = function()
	scenario("turret-always", 105, function()
		local ammo = ammoType(3, 12, 100)
		ammo.targetMissiles = false
		local block = item("vectors-always", { Items.copper, ammo })
		block.range = 100
		block.reload = 12
		block.alwaysShooting = true
		block.predictTarget = false
		block.targetAir = false
		block.targetUnderBlocks = false
		block.unitSort = UnitSorts.farthest
		block.unitFilter = function(u: any): boolean
			return u.type ~= UnitTypes.fortress
		end
		block.shoot = ShootHelix.new()
		block.shootWarmupSpeed = f32(0.2)
		block:init()
		local b = ready(block, 1105)
		foe(UnitTypes.dagger, true, true)
		foe(UnitTypes.fortress, true, false)
		foe(UnitTypes.dagger, true, false)
		foe(UnitTypes.mace, true, false)
		foe(UnitTypes.flare, false, false)
		crux(Blocks.conveyor, 176, 160)
		crux(Blocks.copperWall, 176, 176)
		b:onProximityAdded()
		row(S, int(b.totalAmmo))
		given.cheats = true
		b:onProximityAdded()
		row(S, int(b.totalAmmo))
		run(b, 160, { Items.copper }, function(i)
			given.cheats = i % 60 < 20
			if i == 100 then
				b.rotationField = 0 / 0
			elseif i == 120 then
				b.reloadCounter = 0 / 0
			end
			if i > 90 then
				for _, unit in foes do
					unit.seen = false
				end
			end
		end)
	end)
end

tests["Logic and a player can take a turret over"] = function()
	scenario("turret-controlled", 106, function()
		local ammo = ammoType(3, 12, 100)
		local block = item("vectors-controlled", { Items.copper, ammo })
		block.range = 100
		block.reload = 12
		block.playerControllable = false
		block.shoot = ShootBarrel.new()
		block.shoot.barrels = { -3, 1.5, 0, 4, -2.5, 10 }
		block.warmupMaintainTime = 5
		block:init()
		local b = ready(block, 1106)
		local unit = b:ownUnit()
		foe(UnitTypes.dagger, true, false)
		run(b, 220, { Items.copper }, function(i)
			if i == 0 then
				-- Before it has ammo, a target is nothing to it.
				b:controlObject(LAccess.shootp, foes[1], 0, 0, 0)
			elseif i == 40 then
				b:control(LAccess.shoot, 12.5, 30.25, 1, 0)
			elseif i == 60 then
				b:control(LAccess.shoot, 25, 21, 0, 0)
			elseif i == 80 then
				b:controlObject(LAccess.shootp, foes[1], 1, 0, 0)
			elseif i == 100 then
				b:controlObject(LAccess.shootp, "none", 1, 0, 0)
			elseif i == 110 then
				b:control(LAccess.enabled, 0, 0, 0, 0)
			end
			unit.player = i >= 130 and i < 190
			if unit.player then
				unit.aimX = f32(160 + inp:range(60))
				unit.aimY = f32(160 + inp:range(60))
				unit.isShooting = i % 30 < 20
			end
			if i == 140 then
				b:control(LAccess.shoot, 1, 1, 1, 0)
			elseif i == 150 then
				b:controlObject(LAccess.shootp, foes[1], 1, 0, 0)
			end
		end)
	end)
end

tests["ItemTurret holds, spends and saves its ammo by item"] = function()
	scenario("turret-ammo", 107, function()
		local items = { Items.copper, Items.graphite, Items.pyratite, Items.silicon }
		local copper, pyratite, silicon = ammoType(3, 12, 100), ammoType(3, 12, 100), ammoType(3, 12, 100)
		copper.ammoMultiplier = 2.5
		pyratite.ammoMultiplier = f32(0.4)
		silicon.ammoMultiplier = 5
		local block = item("vectors-ammo", { Items.copper, copper, Items.pyratite, pyratite, Items.silicon, silicon })
		block.maxAmmo = 30
		block.ammoPerShot = 3
		block:init()
		local filter = block:findConsumer(function(c: any): boolean
			return ConsumeItemFilter.instanceOf(c)
		end)
		local function place(it: any): any
			return int((table.find(items, it) or 0) - 1)
		end
		local function held(b: any)
			row(S, int(b.totalAmmo), int(b.ammo.size))
			for _, entry in b.ammo.items do
				row(S, place(entry.item), int(entry.amount))
			end
			row(
				S,
				place(b:senseObject(LAccess.currentAmmoType)),
				place(b:getAmmoContent()),
				b:senseObject(LAccess.type) == b.block,
				b:hasAmmo(),
				b:getAmmoFraction(),
				filter:efficiency(b)
			)
		end
		local b = ready(block, 1107)
		b.potentialEfficiency = 1
		held(b)
		for i = 0, 119 do
			local it = items[inp:randomInt(3) + 1]
			given.cheats = i % 40 > 36
			local amount = inp:randomInt(1, 6)
			row(S, b:acceptItem(nil, it), int(b:acceptStack(it, amount, nil)))
			if i % 5 == 0 then
				b:handleStack(it, b:acceptStack(it, amount, nil), nil)
			elseif b:acceptItem(nil, it) or i % 30 == 7 then
				b:handleItem(nil, it)
			end
			if i % 3 == 1 and b:hasAmmo() then
				row(S, b:useAmmo() == copper, b:peekAmmo() == nil)
			end
			if i % 25 == 3 then
				row(S, int(b:removeStack(it, 2)))
			end
			held(b)
		end
		given.cheats = false
		b.rotationField = 77.5
		b.reloadCounter = 3.25
		saved(b)

		local function reads(fill: (any) -> ()): any
			local out: any = ReusableByteOutStream.new(64)
			fill(Writes.new(DataOutputStream.new(out)))
			return Reads.new(DataInputStream.new(ByteArrayInputStream.new(out:toByteArray())))
		end
		for revision = 0, 2 do
			local other = made(block)
			other:handleItem(nil, Items.silicon)
			other:read(
				reads(function(write)
					if revision > 0 then
						write:f(4.5)
						write:f(33)
					end
					write:b(3)
					for _, it in { Items.silicon, Items.coal, Items.copper } do
						if revision < 2 then
							write:b(it.id)
						else
							write:s(it.id)
						end
						write:s(if it == Items.copper then 90 else 7)
					end
				end),
				revision
			)
			other.potentialEfficiency = 1
			row(S, other.rotationField, other.reloadCounter)
			held(other)
		end
		b.health = 123
		local whole = reads(function(write)
			b:writeAll(write)
		end)
		local other = made(block)
		other.rotationField = 12
		other.reloadCounter = 1
		other:readSync(whole, b:version())
		row(S, other.rotationField, other.reloadCounter, other.health, int(other.totalAmmo))
		-- Placed facing a way, it starts turned that way.
		other.tile.build = other
		other.rotation = 3
		block:placeEnded(other.tile, nil, 3, nil)
		row(S, other.rotationField)
		block.rotate = false
		other.rotation = 1
		block:placeEnded(other.tile, nil, 1, nil)
		row(S, other.rotationField)
	end)
end

tests["PowerTurret fires while it has power"] = function()
	scenario("turret-power", 108, function()
		local ammo = ammoType(0, 40, 90)
		local block = dressed(PowerTurret.new("vectors-power"))
		block.shootType = ammo
		block.range = 90
		block.reload = 20
		block:consumePower(2)
		block.rotateSpeed = 15
		block.heatRequirement = 4
		block:init()
		local cold = dressed(PowerTurret.new("vectors-power-cold"))
		cold.shootType = ammo
		cold.reload = 20
		cold:init()
		local b = ready(block, 1108)
		foe(UnitTypes.dagger, true, false)
		for i = 0, 139 do
			tick()
			field(i)
			efficient(b, i)
			given.heat = i % 40
			b.power.status = b.efficiency
			b:updateTile()
			state(b)
			if i % 10 == 5 then
				asked(b)
			end
		end
		local other = ready(cold, 1109)
		asked(other)
		row(S, other.power ~= nil, other:useAmmo() == ammo, b:useAmmo() == ammo)
		b.power = nil
		asked(b)
	end)
end

tests["LiquidTurret spends its liquid, and puts out the nearest fire first"] = function()
	scenario("turret-liquid", 109, function()
		local water, slag = ammoType(3, 1, 90), ammoType(3, 6, 90)
		water.ammoMultiplier = f32(0.4)
		slag.ammoMultiplier = 3
		local block = dressed(LiquidTurret.new("vectors-liquid"))
		block:ammo({ Liquids.water, water, Liquids.slag, slag })
		block.range = 60
		block.reload = 5
		block.liquidCapacity = 20
		block:init()
		local b = ready(block, 1110)
		foe(UnitTypes.dagger, true, false)
		put(Blocks.copperWall, Team.crux, 176, 160)
		put(Blocks.copperWall, Team.sharded, 168, 184)
		local fed = { Liquids.water, Liquids.water, Liquids.slag, Liquids.water }
		local burning: { any } = {}
		for _, at in { { 16, 18 }, { 24, 23 }, { 22, 20 }, { 20, 20 }, { 21, 23 } } do
			local fire = replay.unitOf(UnitTypes.dagger, nil)
			fire.tile = Vars.world:tile(at[1], at[2])
			fire.x, fire.y = fire.tile:worldx(), fire.tile:worldy()
			fire.time, fire.hitSize = 0, nil
			fire.components = table.freeze({ EntityComp = true, PosComp = true, TimedComp = true, FireComp = true })
			fire.fin = function(self: any): number
				return f32(self.time / 100)
			end
			table.insert(burning, fire)
		end
		for i = 0, 259 do
			tick()
			field(i)
			efficient(b, i)
			-- The fires come one at a time, the nearest last, and then go out.
			if i >= 40 and i % 15 == 0 and (i - 40) // 15 < #burning then
				Fires.register(burning[(i - 40) // 15 + 1])
			end
			if i == 118 then
				burning[5].time = 200
			elseif i == 180 then
				for _, fire in burning do
					Fires.remove(fire.tile)
				end
			end
			for _, liquid in { Liquids.water, Liquids.slag, Liquids.oil } do
				row(S, b:acceptLiquid(nil, liquid))
			end
			local liquid = fed[(i // 65) % 4 + 1]
			if i % 4 == 0 and b:acceptLiquid(nil, liquid) then
				b:handleLiquid(nil, liquid, 4)
			end
			-- A shot's worth more or less, now and then.
			if i % 11 == 5 then
				b.liquids:set(b.liquids:current(), inp:random(4))
			end
			if i == 200 then
				b.liquids:clear()
				b.liquids:add(Liquids.oil, 1)
			end
			block.extinguish = i < 122 or i > 126
			given.cheats = i % 90 > 80
			b:updateTile()
			state(b)
			row(
				S,
				b.liquids:currentAmount(),
				b:shouldActiveSound(),
				b:getAmmoFraction(),
				b:senseObject(LAccess.currentAmmoType) == Liquids.slag,
				b:getAmmoContent() == nil,
				b:acceptItem(nil, Items.copper),
				b:hasAmmo()
			)
		end
	end)
end

return keep({}, tests)
