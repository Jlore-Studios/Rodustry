--!strict
-- Rodustry: original file (GPL-3.0).
-- Units (src/core/entities/Units.luau): the unit cap against Java's (bullets-caps.json), and what the vectors don't
-- ask. Damage.spec replays Java's searches over random worlds.

local assert = require("../../assert")
local keep = require("../../keep")
local bullets = require("../../bullets")
local BulletType: any = require("../../../src/core/entities/bullet/BulletType")
local Call = require("../../../src/core/gen/Call")
local Core = require("../../../src/core/arc/Core")
local Fx = require("../../../src/core/content/Fx")
local Groups = require("../../../src/core/gen/Groups")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Net: any = require("../../../src/core/net/Net")
local Units = require("../../../src/core/entities/Units")
local UnitSorts = require("../../../src/core/entities/UnitSorts")
local Vars = require("../../../src/core/Vars")
local Vec2: any = require("../../../src/core/arc/math/geom/Vec2")

local bit = bullets.bit

return keep({}, {
	["the unit cap is Java's"] = bullets.headless(function()
		local dagger = Vars.content:unit("dagger")
		for i, row in bullets.vectors("caps") do
			bullets.emptyWorld(3, 3)
			local team, rules = Team.get(row[1]), Vars.state.rules
			rules.waveTeam = Team.get(row[2])
			rules.pvp = row[3] == 1
			rules.disableUnitCap = row[4] == 1
			rules.unitCapVariable = row[5] == 1
			rules.unitCap = row[6]
			dagger.useUnitCap = row[7] == 1
			team:data().unitCap = row[8]
			team:data():updateCount(dagger, row[9])
			assert.equal(
				{ Units.getCap(team), Units.getStringCap(team), bit(Units.canCreate(team, dagger)) } :: { any },
				{ row[10], row[11], row[12] } :: { any },
				`row {i}`
			)
		end
		dagger.useUnitCap = true
	end),

	["a campaign's waves have no cap, even in PvP"] = bullets.headless(function()
		bullets.emptyWorld(3, 3)
		local rules: any = Vars.state.rules
		rules.waveTeam, rules.pvp, rules.unitCap, rules.unitCapVariable = Team.crux, true, 7, false
		assert.equal({ Units.getCap(Team.crux), Units.getCap(Team.sharded) }, { 7, 7 })
		rules.sector = {}
		assert.equal({ Units.getCap(Team.crux), Units.getCap(Team.sharded) }, { 2147483647, 7 })
		-- the string's infinity starts one short of it
		rules.unitCap = 2147483646
		assert.equal(Units.getStringCap(Team.sharded), "∞")
		rules.unitCap = 2147483645
		assert.equal(Units.getStringCap(Team.sharded), "2147483645")
	end),

	["of equals the first is found, and never one that can't be a target"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local dagger = Vars.content:unit("dagger")
		-- three as far from the middle as each other, in one leaf of the tree
		local first = bullets.addUnit(dagger, Team.crux, 74, 64, 0, 8, 100)
		local second = bullets.addUnit(dagger, Team.crux, 54, 64, 0, 8, 100)
		local third = bullets.addUnit(dagger, Team.crux, 64, 74, 0, 8, 100)
		bullets.updateTeams()
		local function any(): boolean
			return true
		end
		local function same(): number
			return 5
		end
		local function searches(): { any }
			return {
				Units.closestEnemy(Team.sharded, 64, 64, 50, any) or false,
				Units.bestEnemy(Team.sharded, 64, 64, 50, any, same) or false,
				Units.closest(Team.crux, 64, 64, any) or false,
				Units.closest(Team.crux, 64, 64, 50, any) or false,
				Units.closest(Team.crux, 64, 64, 50, any, same) or false,
				Units.closestOverlap(Team.crux, 64, 64, 50, any) or false,
			}
		end
		for i, found in searches() do
			assert.truthy(rawequal(found, first), `search {i}`)
		end
		-- a further one that comes first in priority wins, but only for an enemy
		local flare = Vars.content:unit("flare")
		local priority = flare.targetPriority
		flare.targetPriority = dagger.targetPriority + 1
		third.type = flare
		third:set(64, 80)
		bullets.updateTeams()
		local found = searches()
		assert.truthy(rawequal(found[1], third) and rawequal(found[2], third) and rawequal(found[3], first))
		flare.targetPriority = priority
		-- one that can't be a target
		dagger.targetable = false
		third:remove()
		bullets.updateTeams()
		found = searches()
		assert.equal({ found[1], found[2] }, { false, false })
		assert.truthy(rawequal(found[4], first))
		dagger.targetable = true
		-- or that the fog hides
		first.inFogTo = any
		second.inFogTo = any
		found = searches()
		assert.equal({ found[1], found[2] }, { false, false })
	end),

	["nearEnemy finds the other teams' units and turrets, but not the derelict's"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		bullets.addUnit(Vars.content:unit("dagger"), Team.sharded, 64, 64, 0, 8, 100)
		local lost = bullets.addUnit(Vars.content:unit("dagger"), Team.derelict, 64, 64, 0, 8, 100)
		bullets.updateTeams()
		assert.equal(Units.nearEnemy(Team.sharded, 60, 60, 8, 8), false)
		lost.team = Team.crux
		bullets.updateTeams()
		assert.equal(Units.nearEnemy(Team.sharded, 60, 60, 8, 8), true)
		assert.equal(Units.nearEnemy(Team.sharded, 0, 0, 8, 8), false)
	end),

	["a building or a player that isn't there can be interacted with"] = bullets.headless(function()
		local asked: { any } = {}
		local tile = {
			interactable = function(_: any, team: any): boolean
				table.insert(asked, team)
				return team == Team.sharded
			end,
		}
		bullets.emptyWorld(3, 3)
		assert.truthy(Units.canInteract(nil, tile) and Units.canInteract({ team = Team.crux }, nil))
		assert.truthy(Units.canInteract({ team = Team.sharded }, tile))
		assert.truthy(not Units.canInteract({ team = Team.crux }, tile))
		Vars.state.rules.editor = true
		assert.truthy(Units.canInteract({ team = Team.crux }, tile))
		assert.equal(asked, { Team.sharded, Team.crux, Team.crux })
	end),

	["what looks for buildings asks the indexer"] = bullets.headless(function()
		bullets.emptyWorld(3, 3)
		local pred = function(): boolean
			return true
		end
		local asked: { any } = {}
		local function answer(name: string): any
			return function(_: any, ...: any): any
				table.insert(asked, { name, ... })
				return name
			end
		end
		local near, far = bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 1, 1, 5), nil
		far = bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 2, 2, 5)
		Vars.indexer = {
			findEnemyTile = answer("enemy"),
			findTile = answer("ally"),
			allBuildings = answer("all"),
			getDamaged = function(_: any, team: any): any
				assert.equal(team, Team.crux)
				return Seq.with(far, near)
			end,
		}
		local ok, err = pcall(function()
			assert.equal(Units.findDamagedTile(Team.crux, 0, 0), near)
			assert.equal(Units.findEnemyTile(Team.derelict, 1, 2, 3, pred), nil)
			assert.equal(Units.findEnemyTile(Team.crux, 1, 2, 3, pred), "enemy")
			assert.equal(Units.findAllyTile(Team.crux, 1, 2, 3, pred), "ally")
			Units.nearbyBuildings(1, 2, 3, pred)
			assert.equal(
				asked,
				{
					{ "enemy", Team.crux, 1, 2, 3, pred },
					{ "ally", Team.crux, 1, 2, 3, pred },
					{ "all", 1, 2, 3, pred },
				} :: { any }
			)

			-- a target: units first, then buildings
			asked = {}
			assert.equal(Units.closestTarget(Team.derelict, 1, 2, 30), nil)
			assert.equal(Units.closestTarget(Team.crux, 1, 2, 30), "enemy")
			assert.equal(Units.closestTarget(Team.crux, 1, 2, 30, pred, pred), "enemy")
			assert.equal(Units.closestTarget(Team.crux, 1, 2, 30, Team.malis, pred, pred), "enemy")
			assert.equal(Units.bestTarget(Team.crux, 1, 2, 30, pred, pred, UnitSorts.closest), "enemy")
			assert.equal(Units.bestTarget(Team.derelict, 1, 2, 30, pred, pred, UnitSorts.closest), nil)
			assert.equal(#asked, 4)
			assert.equal(asked[1][6], UnitSorts.buildingDefault)
			assert.truthy(asked[1][7](nil))
			assert.equal(asked[2], { "enemy", Team.crux, 1, 2, 30, UnitSorts.buildingDefault, pred } :: { any })
			assert.equal(asked[3][8], Team.malis)
			assert.equal(asked[4], { "enemy", Team.crux, 1, 2, 30, pred } :: { any })

			asked = {}
			local dagger = Vars.content:unit("dagger")
			local unit = bullets.addUnit(dagger, Team.sharded, 5, 5, 0, 8, 100)
			Groups.unit:updatePhysics()
			bullets.updateTeams()
			assert.equal(Units.closestTarget(Team.crux, 1, 2, 30), unit)
			assert.equal(Units.bestTarget(Team.crux, 1, 2, 30, pred, pred, UnitSorts.closest), unit)
			assert.equal(#asked, 0)
			-- without a predicate, only what is still alive
			unit.dead = true
			assert.equal(Units.closestTarget(Team.crux, 1, 2, 30), "enemy")
		end)
		Vars.indexer = nil
		assert.truthy(ok, err)
	end),

	["a unit leaves the way Java's calls say"] = bullets.headless(function()
		bullets.emptyWorld(3, 3)
		local dagger = Vars.content:unit("dagger")
		local heard: { any } = {}
		local function unit(): any
			local u = bullets.addUnit(dagger, Team.sharded, 5, 5, 0, 8, 100)
			function u.killed()
				table.insert(heard, "killed")
			end
			function u.destroy()
				table.insert(heard, "destroyed")
			end
			return u
		end
		local a = unit()
		Units.unitDeath(a.id)
		Units.unitDestroy(a.id)
		Units.unitDeath(-5)
		Units.unitDestroy(-5)
		assert.equal(heard, { "killed", "destroyed" })
		Vars.netClient = {
			addRemovedEntity = function(_: any, id: number)
				table.insert(heard, id)
			end,
		}
		Units.unitDeath(-5)
		Units.unitDestroy(-6)
		Vars.netClient = nil
		assert.equal(heard, { "killed", "destroyed", -5, -6 } :: { any })

		assert.truthy(a:isAdded())
		Units.unitDespawn(a)
		assert.truthy(not a:isAdded())
		local b = unit()
		Units.unitSafeDeath(b)
		assert.truthy(not b:isAdded())
		Units.unitDespawn(nil)
		Units.unitSafeDeath(nil)
		Units.unitCapDeath(nil)
		Units.unitEnvDeath(nil)
		-- What kills a unit over the cap, or out of its environment, destroys it once the frame is over.
		local app, posted = Core.app, {} :: { () -> () }
		Core.app = {
			post = function(_: any, runnable: () -> ())
				table.insert(posted, runnable)
			end,
		} :: any
		for _, death in { Units.unitCapDeath, Units.unitEnvDeath } do
			local dying: any = unit()
			local destroyed = 0
			dying.destroy = function()
				destroyed += 1
			end
			death(dying)
			assert.equal({ dying.dead, #posted, destroyed }, { true, 1, 0 })
			table.remove(posted)()
			assert.equal(destroyed, 1)
		end
		Core.app = app
		-- a local game sends nothing
		local sent: { any } = {}
		local net, unitSpawn = Vars.net, (Call :: any).unitSpawn;
		(Call :: any).unitSpawn = function(container: any)
			table.insert(sent, container.unit)
		end
		Units.notifyUnitSpawn(b)
		assert.equal(#sent, 0)
		-- a server sends the unit
		Vars.net = {
			server = function(): boolean
				return true
			end,
		} :: any
		local ok, err = pcall(Units.notifyUnitSpawn, b)
		Vars.net, (Call :: any).unitSpawn = net, unitSpawn
		assert.truthy(ok, err)
		assert.truthy(#sent == 1 and rawequal(sent[1], b))
		assert.equal(Units.UnitSyncContainer.new(b).unit, b)
	end),

	["a server tells of units that spawn and of bullets, and a local game sends nothing"] = bullets.headless(function()
		bullets.emptyWorld(3, 3)
		Vars.state.rules.disableUnitCap = true -- adding a unit over the cap kills it
		local sent: { any } = {}
		local provider: any = setmetatable({}, Net.NetProvider)
		function provider.sendAllServer(_: any, packet: any, _reliable: boolean)
			table.insert(sent, packet)
		end
		local was = Vars.net
		local unit, type_ = {}, BulletType.new(1, 5)
		-- a bullet that is a unit, and one that leaves a unit behind
		local launches, leaves = BulletType.new(1, 5), BulletType.new(1, 5)
		launches.spawnUnit, leaves.despawnUnit = Vars.content:unit("flare"), Vars.content:unit("dagger")
		local ok, err = pcall(function()
			for _, serves in { false, true } do
				Vars.net = Net.new(provider)
				Vars.net.serverField = serves
				Vars.net.activeField = serves
				Units.notifyUnitSpawn(unit)
				type_:createNet(Team.crux, 8, 9, 10, 11, 1, 1)
				launches:create(nil, Team.crux, 8, 9, 0)
				leaves:createUnits(Groups.bullet:index(0), 8, 9)
			end
		end)
		Vars.net = was
		assert.truthy(ok, tostring(err))
		-- each made its bullet here
		assert.equal(Groups.bullet:size(), 2)
		local calls = {}
		for i, packet in sent do
			calls[i] = packet.call
		end
		assert.equal(calls, { "unitSpawn", "createBullet", "unitSpawn", "unitSpawn" })
		assert.equal(
			{ sent[3].container.unit.type.name, sent[4].container.unit.type.name, Groups.unit:size() } :: { any },
			{ "flare", "dagger", 4 } :: { any }
		)
		assert.truthy(rawequal(sent[1].container.unit, unit))
		assert.truthy(rawequal(sent[2].type, type_))
		assert.equal({ sent[2].x, sent[2].y, sent[2].angle, sent[2].damage }, { 8, 9, 10, 11 })
	end),

	["a unit that goes shows it"] = bullets.headless(function()
		bullets.emptyWorld(3, 3)
		local dagger = Vars.content:unit("dagger")
		local unit = bullets.addUnit(dagger, Team.sharded, 5, 6, 0, 24, 100)
		local names = { "unitDespawn", "dynamicExplosion" }
		assert.equal(dagger.deathExplosionEffect, Fx.dynamicExplosion)
		assert.equal(
			bullets.shown(names, function()
				Units.unitDespawn(unit)
			end),
			{ { "unitDespawn", 5, 6, 0, unit } } :: { any }
		)
		unit = bullets.addUnit(dagger, Team.sharded, 5, 6, 0, 24, 100)
		local shake = dagger.deathShake
		assert.equal(
			bullets.shown(names, function()
				Units.unitSafeDeath(unit)
			end),
			{
				{ "dynamicExplosion", 5, 6, 3 },
				{ "shake", if shake < 0 then 8 else shake, if shake < 0 then 8 else shake, unit },
			} :: { any }
		)
	end),

	["a target is invalid for each of Java's reasons"] = bullets.headless(function()
		bullets.emptyWorld(6, 6)
		local dagger = Vars.content:unit("dagger")
		local unit = bullets.addUnit(dagger, Team.sharded, 20, 0, 0, 8, 100)
		local wall = bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 1, 1, 5)
		assert.truthy(Units.invalidateTarget(nil, Team.crux, 0, 0))
		assert.truthy(not Units.invalidateTarget(unit, Team.crux, 0, 0))
		assert.truthy(Units.invalidateTarget(unit, Team.sharded, 0, 0))
		assert.truthy(not Units.invalidateTarget(unit, Team.crux, 0, 0, 16.5))
		assert.truthy(Units.invalidateTarget(unit, Team.crux, 0, 0, 16))
		-- a place that has no size
		assert.truthy(Units.invalidateTarget(Vec2.new(20, 0), Team.crux, 0, 0, 19.5))
		assert.truthy(not Units.invalidateTarget(unit, wall, 100))
		unit.dead = true
		assert.truthy(Units.invalidateTarget(unit, Team.crux, 0, 0))
		unit.dead = false
		dagger.targetable = false
		assert.truthy(Units.invalidateTarget(unit, Team.crux, 0, 0))
		dagger.targetable = true
		assert.truthy(not Units.isHittable(nil, true, true))
		assert.truthy(Units.isHittable(wall, false, true) and not Units.isHittable(wall, true, false))
		-- something that is neither
		assert.truthy(not Units.isHittable({}, true, true))
	end),
})
