--!strict
-- Rodustry: original file (GPL-3.0).
-- The abilities (src/core/entities/abilities): their defaults and constructors, the data-only behavior
-- (Regen's and ArmorPlate's update, the shields' scaledMax and created, Suppression's init), and every
-- built unit's abilities held to Java's initialized content dump through the content check's compare
-- (tools/content/parity.luau), which "unit" pending whole would otherwise skip.

local assert = require("../../../assert")
local keep = require("../../../keep")
local Ability = require("../../../../src/core/entities/abilities/Ability")
local ArmorPlateAbility = require("../../../../src/core/entities/abilities/ArmorPlateAbility")
local BulletType = require("../../../../src/core/entities/bullet/BulletType")
local Color = require("../../../../src/core/arc/graphics/Color")
local EmptyDataAbility = require("../../../../src/core/entities/abilities/EmptyDataAbility")
local EnergyFieldAbility = require("../../../../src/core/entities/abilities/EnergyFieldAbility")
local ForceFieldAbility = require("../../../../src/core/entities/abilities/ForceFieldAbility")
local Fx = require("../../../../src/core/content/Fx")
local Layer = require("../../../../src/core/graphics/Layer")
local Groups = require("../../../../src/core/gen/Groups")
local LiquidExplodeAbility = require("../../../../src/core/entities/abilities/LiquidExplodeAbility")
local LiquidRegenAbility = require("../../../../src/core/entities/abilities/LiquidRegenAbility")
local Liquids = require("../../../../src/core/content/Liquids")
local MoveEffectAbility = require("../../../../src/core/entities/abilities/MoveEffectAbility")
local MoveLightningAbility = require("../../../../src/core/entities/abilities/MoveLightningAbility")
local Needs = require("../../../../src/core/entities/units/Needs")
local Num = require("../../../../src/core/java/Num")
local Pal = require("../../../../src/core/graphics/Pal")
local PosComp = require("../../../../src/core/entities/comp/PosComp")
local RegenAbility = require("../../../../src/core/entities/abilities/RegenAbility")
local RepairFieldAbility = require("../../../../src/core/entities/abilities/RepairFieldAbility")
local Rules = require("../../../../src/core/game/Rules")
local ShieldArcAbility = require("../../../../src/core/entities/abilities/ShieldArcAbility")
local ShieldRegenFieldAbility = require("../../../../src/core/entities/abilities/ShieldRegenFieldAbility")
local SpawnDeathAbility = require("../../../../src/core/entities/abilities/SpawnDeathAbility")
local StatusEffects = require("../../../../src/core/content/StatusEffects")
local StatusFieldAbility = require("../../../../src/core/entities/abilities/StatusFieldAbility")
local SuppressionFieldAbility = require("../../../../src/core/entities/abilities/SuppressionFieldAbility")
local Team = require("../../../../src/core/game/Team")
local Tile = require("../../../../src/core/world/Tile")
local Time = require("../../../../src/core/arc/util/Time")
local UnitSpawnAbility = require("../../../../src/core/entities/abilities/UnitSpawnAbility")
local UnitType = require("../../../../src/core/type/UnitType")
local Vars = require("../../../../src/core/Vars")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local World = require("../../../../src/core/core/World")
local parity = require("../../../../tools/content/parity")

local f32 = Num.f32

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

return keep({ Vars }, {
	["an ability starts shown with no data, its empty hooks do nothing, and copy clones its fields"] = function()
		local ability = Ability.new()
		assert.equal(ability.display, true)
		assert.equal(ability.data, 0)
		assert.equal(Ability.descriptionWidth, 350)
		ability:update(nil)
		ability:draw(nil)
		ability:death(nil)
		ability:created(nil)
		ability:init(nil)
		ability:displayBars(nil, nil)
		ability.data = 7
		local copy = ability:copy()
		assert.truthy(copy ~= ability, "a new object")
		assert.truthy(Ability.instanceOf(copy))
		assert.equal(copy.data, 7, "the fields are copied")
		copy.data = 8
		assert.equal(ability.data, 7, "shallow, under the same class")
		assert.errors(function()
			ability:addStats(nil)
		end, "not yet ported (stats)")
		assert.errors(function()
			ability:displayTable(nil)
		end, "not yet ported (stats)")
		assert.errors(function()
			ability:localized()
		end, "not yet ported (the bundle)")
	end,

	["EmptyDataAbility is an ability with nothing of its own"] = function()
		local ability = EmptyDataAbility.new()
		assert.truthy(EmptyDataAbility.instanceOf(ability))
		assert.truthy(Ability.instanceOf(ability))
		assert.equal(Ability.instanceOf(Ability.new()), true)
		assert.equal(EmptyDataAbility.instanceOf(Ability.new()), false)
		assert.equal(ability.display, true)
	end,

	["the data defaults are upstream's"] = function()
		build()
		local energy = EnergyFieldAbility.new()
		assert.equal(energy.damage, 1)
		assert.equal(energy.reload, 100)
		assert.equal(energy.range, 60)
		assert.equal(energy.healEffect, Fx.heal)
		assert.equal(energy.hitEffect, Fx.hitLaserBlast)
		assert.equal(energy.damageEffect, Fx.chainLightning)
		assert.equal(energy.status, StatusEffects.electrified)
		assert.equal(energy.statusDuration, 360)
		assert.equal(energy.maxTargets, 25)
		assert.equal(energy.healPercent, 3)
		assert.equal(energy.layer, f32(Layer.bullet - f32(0.001)))
		assert.equal(energy.sectorRad, f32(0.14))
		assert.equal(energy.color, Pal.heal)
		local explode = LiquidExplodeAbility.new()
		assert.equal(explode.liquid, Liquids.water)
		assert.equal(explode.amount, 120)
		assert.equal(explode.noiseMag, f32(6.5))
		local regenLiquid = LiquidRegenAbility.new()
		assert.equal(regenLiquid.liquid, nil)
		assert.equal(regenLiquid.slurpEffect, Fx.heal)
		assert.equal(regenLiquid.slurpEffectChance, f32(0.4))
		local status = StatusFieldAbility.new()
		assert.equal(status.duration, 60)
		assert.equal(status.range, 20)
		assert.equal(status.applyEffect, Fx.none)
		assert.equal(status.activeEffect, Fx.overdriveWave)
		assert.equal(status.color, Pal.accent)
		local suppress = SuppressionFieldAbility.new()
		assert.equal(suppress.reload, 90)
		assert.equal(suppress.range, 200)
		assert.equal(suppress.orbRadius, f32(4.1))
		assert.equal(suppress.color, Pal.suppress)
		assert.equal(suppress.layer, Layer.effect)
		assert.equal(suppress.effectColor, Pal.sapBullet)
		assert.truthy(suppress.particleColor ~= Pal.sap, "a copy of Pal.sap")
		assert.equal(suppress.particleColor:toString(), Pal.sap:toString())
		assert.equal(type(suppress.particleInterp), "function")
		local arc = ShieldArcAbility.new()
		assert.equal(arc.angle, 80)
		assert.equal(arc.width, 6)
		assert.equal(arc.chanceDeflect, -1)
		assert.equal(arc.reflectTime, f32(0.5))
		assert.equal(arc.pushEffect, Fx.circleColorSpark)
		assert.equal(arc.whenShooting, true)
		local plate = ArmorPlateAbility.new()
		assert.equal(plate.plateSuffix, "-armor")
		assert.equal(plate.healthMultiplier, f32(0.2))
		assert.equal(plate.z, -1)
		local lightning = MoveLightningAbility.new()
		assert.equal(lightning.damage, 35)
		assert.equal(lightning.chance, f32(0.15))
		assert.equal(lightning.length, 12)
		assert.equal(lightning.color:toString(), "a9d8ffff")
		assert.equal(lightning.heatRegion, "error")
		assert.equal(lightning.side, 1)
		local spawn = UnitSpawnAbility.new()
		assert.equal(spawn.spawnTime, 60)
		assert.equal(spawn.spawnEffect, Fx.spawn)
	end,

	["the constructors set their arguments over the defaults"] = function()
		local energy = EnergyFieldAbility.new(40, 65, 180)
		assert.equal(energy.damage, 40)
		assert.equal(energy.reload, 65)
		assert.equal(energy.range, 180)
		local field = ForceFieldAbility.new(140, 4, 7000, 480, 8, 0)
		assert.equal(field.radius, 140)
		assert.equal(field.regen, 4)
		assert.equal(field.max, 7000)
		assert.equal(field.cooldown, 480)
		assert.equal(field.sides, 8)
		assert.equal(
			ForceFieldAbility.new(60, f32(0.4), 500, 360).sides,
			6,
			"the four-argument form keeps its defaults"
		)
		local repair = RepairFieldAbility.new(130, 120, 140, 2)
		assert.equal(repair.amount, 130)
		assert.equal(repair.healPercent, 2)
		assert.equal(RepairFieldAbility.new(5, 480, 50).healPercent, 0)
		assert.equal(RepairFieldAbility.targets.capacity, 50)
		local shieldRegen = ShieldRegenFieldAbility.new(25, 250, 60, 60)
		assert.equal(shieldRegen.amount, 25)
		assert.equal(shieldRegen.max, 250)
		local statusEffect = {}
		local status = StatusFieldAbility.new(statusEffect, 360, 360, 60)
		assert.equal(status.effect, statusEffect)
		assert.equal(status.duration, 360)
		local unitType = {}
		local death = SpawnDeathAbility.new(unitType, 5, 11)
		assert.equal(death.unit, unitType)
		assert.equal(death.amount, 5)
		assert.equal(death.spread, 11)
		assert.equal(death.faceOutwards, true)
		local spawner = UnitSpawnAbility.new(unitType, 300, 4, -6)
		assert.equal(spawner.unit, unitType)
		assert.equal(spawner.spawnTime, 300)
		assert.equal(spawner.spawnY, -6)
		local color = Color.valueOf("6d56bf")
		local effect = {}
		local move = MoveEffectAbility.new(0, -7, color, effect, 4)
		assert.equal(move.y, -7)
		assert.equal(move.color, color)
		assert.equal(move.effect, effect)
		assert.equal(move.interval, 4)
		assert.equal(move.display, false, "both constructors hide it")
		assert.equal(MoveEffectAbility.new().display, false)
		assert.equal(MoveEffectAbility.new().minVelocity, f32(0.08))
		local bolt = MoveLightningAbility.new(10, 9, f32(0.2), 3, 1, 2, color, "heat")
		assert.equal(bolt.length, 9)
		assert.equal(bolt.heatRegion, "heat")
		assert.equal(MoveLightningAbility.new(10, 9, f32(0.2), 3, 1, 2, color).heatRegion, "error")
	end,

	["Regen heals its percent and flat amount, scaled by the delta"] = function()
		local healed: any = nil
		local unit = {
			maxHealth = 200,
			heal = function(_self: any, amount: number)
				healed = amount
			end,
		}
		local ability = RegenAbility.new()
		ability.percentAmount = 2
		ability.amount = 3
		local delta = Time.delta
		Time.delta = 2
		ability:update(unit)
		Time.delta = delta
		assert.equal(healed, f32(f32(f32(f32(200 * 2) / 100) + 3) * 2))
	end,

	["ArmorPlate warms up while shooting and adds its health multiplier"] = function()
		local unit = {
			healthMultiplier = 0,
			isShooting = true,
		}
		local ability = ArmorPlateAbility.new()
		local delta = Time.delta
		Time.delta = 1
		ability:update(unit)
		Time.delta = delta
		assert.equal(ability.warmup, f32(0.1))
		assert.equal(unit.healthMultiplier, f32(f32(0.1) * f32(0.2)))
	end,

	["the rules' unit multipliers multiply the team's, and unit health never reaches 0"] = function()
		Vars.init()
		local rules = Vars.state.rules
		assert.equal(Rules.unitHealth(rules, Team.sharded), 1)
		assert.equal(Rules.unitDamage(rules, Team.sharded), 1)
		rules.unitHealthMultiplier = 2
		rules.teams:get(Team.sharded).unitHealthMultiplier = 3
		assert.equal(Rules.unitHealth(rules, Team.sharded), 6)
		rules.unitHealthMultiplier = 0
		assert.equal(Rules.unitHealth(rules, Team.sharded), f32(0.000001))
		rules.unitDamageMultiplier = 2
		rules.unitCrashDamageMultiplier = 3
		rules.teams:get(Team.sharded).unitCrashDamageMultiplier = 5
		assert.equal(Rules.unitCrashDamage(rules, Team.sharded), 30)
		assert.equal(Rules.unitBuildSpeed(rules, Team.crux), 1)
		assert.equal(Rules.unitCost(rules, Team.crux), 1)
		assert.equal(Rules.unitMineSpeed(rules, Team.crux), 1)
	end,

	["the shields scale their max by the rules and fill on creation"] = function()
		Vars.init()
		local unit: any = { team = Team.sharded, shield = 0 }
		local field = ForceFieldAbility.new(60, f32(0.4), 500, 360)
		assert.equal(field:scaledMax(unit), 500)
		field:created(unit)
		assert.equal(unit.shield, 500)
		Vars.state.rules.unitHealthMultiplier = 2
		assert.equal(field:scaledMax(unit), 1000)
		field.radiusScale = f32(0.5)
		assert.equal(field:checkRadius(unit), 30)
		local arc = ShieldArcAbility.new()
		arc.max = 250
		arc:created(unit)
		assert.equal(arc.data, 500)
	end,

	["a suppression field hides itself when inactive, and its timer ends in Damage"] = function()
		local ability = SuppressionFieldAbility.new()
		ability:init(nil)
		assert.equal(ability.display, true, "active: shown")
		ability.active = false
		ability:init(nil)
		assert.equal(ability.display, false, "inactive: hidden")
		ability:update(nil)
		assert.equal(ability.timer, 0, "inactive: no timer")
		ability.active = true
		local delta = Time.delta
		Time.delta = 30
		ability:update(nil)
		assert.equal(ability.timer, 30)
		local unit = { team = Team.sharded, x = 8, y = 16, rotation = 90 }
		local suppressed = 0
		local damage = Needs.Damage
		Needs.Damage = {
			applySuppression = function(team: any)
				assert.equal(team, Team.sharded)
				suppressed += 1
			end,
		}
		ability:update(unit)
		ability:update(unit)
		Needs.Damage = damage
		Time.delta = delta
		assert.equal(suppressed, 1)
	end,

	["what other lanes own isn't ported"] = function()
		build()
		local world = Vars.world
		Vars.world = World.new()
		Vars.world:resize(4, 4)
		for i = 0, 15 do
			Vars.world.tiles:set(i % 4, i // 4, Tile.new(i % 4, i // 4))
		end
		local delta = Time.delta
		Time.delta = 1000
		local unit: any = {
			team = Team.sharded,
			type = { getShieldColor = UnitType.getShieldColor },
			x = 8,
			y = 8,
			rotation = 0,
			hitSize = 60,
			damageMultiplier = 1,
			isShooting = true,
			vel = Vec2.new(5, 0),
			tileX = PosComp.tileX,
			tileY = PosComp.tileY,
			damaged = function()
				return true
			end,
			isFlying = function()
				return false
			end,
			getX = PosComp.getX,
			getY = PosComp.getY,
		}
		local arc = ShieldArcAbility.new()
		arc.data = 1
		local lightning = MoveLightningAbility.new()
		lightning.chance = 1
		lightning.shootEffect = { at = function() end }
		local bullet = MoveLightningAbility.new()
		bullet.chance = 1
		bullet.length = 0
		bullet.shootEffect = lightning.shootEffect
		bullet.bullet = BulletType.new(1, 1)
		local cases: { { any } } = {
			{ lightning, "Lightning.create" },
		}
		for _, case in cases do
			assert.errors(function()
				case[1]:update(unit)
			end, `not yet ported ({case[2]})`)
		end
		Time.delta = delta
		-- the bullets lane's: the ability shoots its bullet
		Groups.clear()
		bullet:update(unit)
		assert.equal(Groups.bullet:size(), 1)
		Groups.clear()
		Vars.world = world
		assert.errors(function()
			ShieldArcAbility.new():draw(nil)
		end, "not yet ported (rendering)")
		assert.errors(function()
			ForceFieldAbility.new():displayBars(nil, nil)
		end, "not yet ported (the UI bars)")
		Vars.world = world
	end,

	["a unit's death spawns what its ability says, on its team and around it"] = function()
		build()
		Vars.initWorld()
		Vars.world:resize(4, 4)
		Vars.world.tiles:fill()
		Groups.clear()
		Vars.state.rules.unitCap = 10
		local ability = SpawnDeathAbility.new(Vars.content:unit("dagger"), 3, 1)
		ability:death({ team = Team.crux, x = 16, y = 16, rotation = 90 })
		Groups.unit:update()
		assert.equal(Groups.unit:size(), 3)
		for _, spawned in Groups.unit do
			assert.equal({ spawned.className, spawned.type.name, spawned.team.id }, { "MechUnit", "dagger", 2 })
			assert.truthy(spawned:within(16, 16, 1.001))
			assert.truthy(not spawned.dead)
		end
		Groups.clear()
		Vars.init()
	end,

	["a client's MoveEffect makes effects, and a server's does nothing"] = function()
		local headless, player = Vars.headless, Vars.player
		local made = 0
		local unit: any = {
			x = 0,
			y = 0,
			rotation = 0,
			vel = Vec2.new(1, 0),
			inFogTo = function(_self: any, team: any): boolean
				return team == Team.crux
			end,
		}
		local ability = MoveEffectAbility.new(0, 0, Color.white, {
			at = function()
				made += 1
			end,
		}, 1)
		local delta = Time.delta
		Time.delta = 2
		Vars.player = { team = Team.sharded }
		Vars.headless = true
		ability:update(unit)
		assert.equal(made, 0)
		assert.equal(ability.counter, 0)
		Vars.headless = false
		ability:update(unit)
		assert.equal(made, 1)
		Vars.player = { team = Team.crux }
		ability:update(unit)
		assert.equal(made, 1, "in the fog")
		Time.delta = delta
		Vars.headless, Vars.player = headless, player
	end,

	["a server's spawns are added and announced, and a client's aren't"] = function()
		build()
		local net, needed = Vars.net, Needs.Units
		local delta = Time.delta
		Time.delta = 1
		local client, added, announced, spawnedAtDeath = false, 0, 0, 0
		local new: any = {
			set = function() end,
			add = function()
				added += 1
			end,
		}
		local spawnedType: any = {
			create = function()
				return new
			end,
			spawn = function()
				spawnedAtDeath += 1
				return {}
			end,
		}
		local unit: any = { team = Team.sharded, x = 0, y = 0, rotation = 0 }
		local ok, err = pcall(function()
			Vars.net = {
				client = function()
					return client
				end,
			} :: any
			Needs.Units = {
				canCreate = function()
					return true
				end,
				notifyUnitSpawn = function(u: any)
					assert.equal(u, new)
					announced += 1
				end,
			} :: any
			local spawn = UnitSpawnAbility.new(spawnedType, 0.5, 0, 0)
			spawn.spawnEffect = { at = function() end }
			local death = SpawnDeathAbility.new(spawnedType, 2, 1)
			for _ = 1, 2 do
				spawn.timer = 1
				spawn:update(unit)
				death:death(unit)
				client = true
			end
		end)
		Vars.net, Needs.Units = net, needed
		Time.delta = delta
		if not ok then
			error(err, 0)
		end
		assert.equal(added, 1)
		assert.equal(announced, 1)
		assert.equal(spawnedAtDeath, 2)
	end,

	["a force field breaks at exactly no shield, and one that is broken or new doesn't break on death"] = function()
		build()
		local shieldBreak, delta = Fx.shieldBreak, Time.delta
		local broke = 0
		Fx.shieldBreak = {
			at = function()
				broke += 1
			end,
		} :: any
		Time.delta = 1
		local unit: any = {
			team = Team.sharded,
			type = { getShieldColor = UnitType.getShieldColor },
			x = 0,
			y = 0,
			shield = 0,
		}
		local ok, err = pcall(function()
			local field = ForceFieldAbility.new(60, 1, 500, 10)
			field:update(unit)
			assert.equal(broke, 0, "a new field starts broken")
			assert.equal(unit.shield, 1)
			unit.shield = 0
			field:update(unit)
			assert.equal(broke, 1)
			assert.equal(unit.shield, -9, "the cooldown's regen, less a tick's")
			unit.shield = 5
			field:death(unit)
			assert.equal(broke, 1, "still broken")
			field:update(unit)
			field:death(unit)
			assert.equal(broke, 2)
		end)
		Fx.shieldBreak, Time.delta = shieldBreak, delta
		if not ok then
			error(err, 0)
		end
	end,

	["a unit's shield has its type's color, or its team's"] = function()
		local unitType: any = { getShieldColor = UnitType.getShieldColor }
		assert.equal(unitType:getShieldColor({ team = Team.crux }), Team.crux.color)
		unitType.shieldColor = Color.white
		assert.equal(unitType:getShieldColor({ team = Team.crux }), Color.white)
	end,

	["every built unit's abilities are upstream's after init"] = function()
		parity.build()
		-- Every type but unit, whose abilities this test holds to the dump.
		local skip = {
			block = true,
			bullet = true,
			effect = true,
			item = true,
			liquid = true,
			planet = true,
			sector = true,
			status = true,
			techtree = true,
			unitCommand = true,
			unitStance = true,
			weather = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the units")
		local wrong = {}
		for _, mismatch in mismatches do
			if mismatch.field == "abilities" then
				table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))
		-- A few by hand, so the classes are the ported ones and not plain dumped tables.
		local content = Vars.content
		local function abilityOf(unitName: string, index: number): any
			return content:unit(unitName).abilities:get(index)
		end
		assert.truthy(ShieldRegenFieldAbility.instanceOf(abilityOf("scepter", 0)))
		assert.equal(abilityOf("scepter", 0).max, 250)
		assert.truthy(RepairFieldAbility.instanceOf(abilityOf("oct", 1)))
		assert.truthy(ForceFieldAbility.instanceOf(abilityOf("quasar", 0)))
		assert.equal(abilityOf("quasar", 0).regen, f32(0.4))
		assert.truthy(StatusFieldAbility.instanceOf(abilityOf("oxynoe", 0)))
		assert.equal(abilityOf("oxynoe", 0).effect, StatusEffects.overclock)
		assert.truthy(EnergyFieldAbility.instanceOf(abilityOf("aegires", 0)))
		assert.truthy(ShieldArcAbility.instanceOf(abilityOf("tecta", 0)))
		assert.equal(abilityOf("tecta", 0).region, "tecta-shield")
		assert.truthy(SpawnDeathAbility.instanceOf(abilityOf("latum", 3)))
		assert.equal(abilityOf("latum", 3).unit, content:unit("renale"))
		assert.truthy(MoveEffectAbility.instanceOf(abilityOf("elude", 0)))
		assert.truthy(RegenAbility.instanceOf(abilityOf("renale", 0)))
		assert.truthy(LiquidExplodeAbility.instanceOf(abilityOf("renale", 1)))
		assert.truthy(LiquidRegenAbility.instanceOf(abilityOf("renale", 2)))
		local disruptSecond = abilityOf("disrupt", 1)
		assert.truthy(SuppressionFieldAbility.instanceOf(disruptSecond))
		assert.equal(disruptSecond.active, false)
		assert.equal(disruptSecond.display, false, "SuppressionFieldAbility.init hid it")
		assert.equal(type(disruptSecond.particleInterp), "function", "the dumped lambda is the port's function")
	end,
})
