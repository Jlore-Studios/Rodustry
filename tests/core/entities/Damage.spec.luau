--!strict
-- Rodustry: original file (GPL-3.0).
-- Damage and Units (src/core/entities), over random worlds of units and buildings, against Java's (bullets-area.json):
-- which of them each kind of area damage reaches, in what order and by how much, and what each search finds.

local assert = require("../../assert")
local keep = require("../../keep")
local bullets = require("../../bullets")
local Bullet: any = require("../../../src/core/entities/Bullet")
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local BlockFlag = require("../../../src/core/world/meta/BlockFlag")
local Bullets = require("../../../src/core/content/Bullets")
local Damage = require("../../../src/core/entities/Damage")
local EventType = require("../../../src/core/game/EventType")
local ExplosionShield = require("../../../src/core/world/blocks/ExplosionShield")
local Fire: any = require("../../../src/core/entities/Fire")
local Fires = require("../../../src/core/entities/Fires")
local Fx = require("../../../src/core/content/Fx")
local Groups = require("../../../src/core/gen/Groups")
local Lightning: any = require("../../../src/core/entities/Lightning")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Pal = require("../../../src/core/graphics/Pal")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../src/core/arc/struct/Seq")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Units = require("../../../src/core/entities/Units")
local UnitSorts = require("../../../src/core/entities/UnitSorts")
local Vars = require("../../../src/core/Vars")

local float, bit, indexOf = bullets.float, bullets.bit, bullets.indexOf
local f32 = Num.f32

local TEAMS = { Team.sharded, Team.crux, Team.derelict, Team.malis }

local function build(case: any, c: number)
	bullets.emptyWorld(26, 22)
	for _, row in case.start do
		local team = Team.get(row[3])
		if row[1] == "unit" then
			bullets.addUnit(
				Vars.content:unit(row[2]),
				team,
				float(row[4]),
				float(row[5]),
				float(row[6]),
				float(row[7]),
				float(row[8])
			)
		else
			bullets.addBuild(Vars.content:block(row[2]), team, row[4], row[5], float(row[6]))
		end
	end
	Groups.unit:updatePhysics()
	bullets.updateTeams()
	for _, team in TEAMS do
		local tree = QuadTree.new(Vars.world:getQuadBounds(Rect.new()))
		for _, b in bullets.builds do
			if b.team == team then
				tree:insert(b)
			end
		end
		if not (team == Team.malis and c % 2 == 1) then
			team:data().buildingTree = tree
		end
	end
end

local function replayDamage(op: any, bulletType: any): number
	local kind, team = op[1], Team.get(op[2])
	local x, y, radius, amount = float(op[3]), float(op[4]), float(op[5]), float(op[6])
	local air, ground, complete, scaled = op[7] == 1, op[8] == 1, op[9] == 1, op[10] == 1
	local anyTeam: any = if complete then nil else team
	if kind == 0 then
		Damage.damage(x, y, radius, amount)
	elseif kind == 1 then
		Damage.damage(team, x, y, radius, amount)
	elseif kind == 2 then
		Damage.damage(team, x, y, radius, amount, air, ground)
	elseif kind == 3 then
		Damage.damage(team, x, y, radius, amount, complete)
	elseif kind == 4 then
		Damage.damage(team, x, y, radius, amount, complete, air, ground)
	elseif kind == 5 then
		Damage.damage(anyTeam, x, y, radius, amount, complete, air, ground, scaled, nil)
	elseif kind == 6 then
		local source = { type = bulletType, team = team }
		Damage.damage(team, x, y, radius, amount, complete, air, ground, scaled, source, 0.5)
	elseif kind == 7 then
		Damage.status(anyTeam, x, y, radius, StatusEffects.burning, amount, air, ground)
	elseif kind == 8 then
		Damage.status(team, x, y, radius, StatusEffects.wet, amount, air, ground, f32(0.4))
	elseif kind == 9 then
		Damage.damageUnits(anyTeam, x, y, radius, amount, function(u: any): boolean
			return scaled or u:isGrounded()
		end, function(u: any)
			bullets.log("accepted", indexOf(u))
		end)
	elseif kind == 10 then
		local toTile = (require :: any)("../../../src/core/core/World").toTile
		Damage.tileDamage(anyTeam, toTile(x), toTile(y), f32(radius / 8), amount)
	elseif kind == 11 then
		Damage.dynamicExplosion(x, y, 0, amount, 0, radius, air)
		return 60
	elseif kind == 12 then
		Damage.dynamicExplosion(x, y, amount, amount, 0, radius, true, air, if complete then team else nil)
		return 60
	else
		Damage.dynamicExplosion(x, y, 80, amount, 900, radius, false, Fx.dynamicExplosion, 4)
		return 60
	end
	return 1
end

local function replayAsk(ask: any, i: number, bulletType: any): { any }
	local team = Team.get(ask[1])
	local x, y, range = float(ask[2]), float(ask[3]), float(ask[4])
	local w, h, angle = float(ask[5]), float(ask[6]), float(ask[7])
	local air, ground = ask[8] == 1, ask[9] == 1
	local function odd(u: any): boolean
		return indexOf(u) % 3 ~= 0
	end
	local found: { number } = {}
	local function find(u: any)
		table.insert(found, indexOf(u))
	end
	Units.nearby(team, x, y, w, h, find)
	table.insert(found, -1)
	Units.nearby(nil, x, y, w, h, find)
	table.insert(found, -1)
	Units.nearby(team, x, y, range, find)
	table.insert(found, -1)
	Units.nearby(x, y, w, h, find)
	table.insert(found, -1)
	Units.nearby(Rect.new(x, y, w, h), find)
	table.insert(found, -1)
	Units.nearbyEnemies(team, x, y, w, h, find)
	table.insert(found, -1)
	Units.nearbyEnemies(team, x, y, range, find)
	table.insert(found, -1)
	Units.nearbyEnemies(team, Rect.new(x, y, w, h), find)

	local target = if ask[29] >= 1000 then bullets.builds[ask[29] - 999] else bullets.units[ask[29] + 1]
	local hitter = {
		team = team,
		type = setmetatable({ collidesAir = air, collidesGround = ground }, { __index = bulletType }),
	}
	local tile = Vars.world:tile(i, i)
	return {
		indexOf(Damage.linecast(hitter, x, y, angle, range)),
		indexOf(Damage.findAbsorber(team, x, y, f32(x + f32(w * 2)), f32(y - h))),
		indexOf(Units.closestEnemy(team, x, y, range, odd)),
		indexOf(Units.bestEnemy(team, x, y, range, odd, UnitSorts.weakest)),
		indexOf(Units.closest(team, x, y, odd)),
		indexOf(Units.closest(team, x, y, range, odd)),
		indexOf(Units.closest(team, x, y, range, odd, UnitSorts.strongest)),
		indexOf(Units.closestOverlap(team, x, y, range, odd)),
		indexOf(Units.closestBuilding(team, x, y, range, odd)),
		Units.count(x, y, w, odd),
		Units.count(x, y, w, h, odd),
		bit(Units.any(x, y, w, h, odd)),
		bit(Units.nearEnemy(team, x, y, w, h)),
		bit(Units.anyEntities(x, y, w)),
		bit(Units.anyEntities(x, y, w, h)),
		bit(Units.anyEntities(x, y, w, h, ground)),
		bit(Units.anyEntities(x, y, w, h, odd)),
		bit(Units.anyEntities(tile)),
		bit(Units.anyEntities(tile, false)),
		indexOf(target),
		bit(Units.isHittable(target, air, ground)),
		bit(Units.invalidateTarget(target, team, x, y)),
		bit(Units.invalidateTarget(target, team, x, y, range)),
		bit(Units.invalidateTarget(target, bullets.units[1], range)),
		found,
	}
end

return keep({}, {
	["random worlds are damaged and searched as Java's are"] = bullets.headless(function()
		bullets.listen(EventType.UnitDamageEvent, function(e: any)
			bullets.log("damaged", indexOf(e.unit))
		end)
		bullets.listen(EventType.UnitBulletDestroyEvent, function(e: any)
			bullets.log("destroyed", indexOf(e.unit))
		end)
		local bulletType = setmetatable(
			{ buildingDamageMultiplier = f32(0.3) },
			{ __index = Vars.content:unit("dagger").weapons:first().bullet }
		)
		function Bullets.fireball.create(_: any, _owner: any, team: any, ...: any)
			local row: { any } = { "fireball", team.id }
			-- up to the data, which is nil
			for _, value in { ... } do
				table.insert(row, bullets.bits(value))
			end
			bullets.log(table.unpack(row))
		end
		-- no block shields a team here
		Vars.indexer = {
			getEnemy = function(): any
				return Seq.new()
			end,
		}
		for c, case in bullets.vectors("area") do
			build(case, c)
			Mathf.rand:setSeed(c - 1)
			for i, op in case.ops do
				for _ = 1, replayDamage(op, bulletType) do
					Time.update()
				end
				assert.equal(bullets.takeLog(), op[11], `case {c}, op {i} (kind {op[1]}): what happened`)
				assert.equal(bullets.state(), op[12], `case {c}, op {i} (kind {op[1]}): the state after`)
			end
			for i, ask in case.asks do
				assert.equal(
					replayAsk(ask, i - 1, bulletType),
					table.move(ask, 10, #ask, 1, {}),
					`case {c}, search {i}`
				)
			end
			assert.equal(bullets.bits(Mathf.random()), case.rand, `case {c}: the random numbers drawn`)
		end
		Vars.indexer = nil
	end),

	["an explosion that spares a team asks its enemies' shields"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		local wall = bullets.addBuild(Vars.content:block("copper-wall"), Team.sharded, 3, 3, 1000)
		local absorbs = true
		local shield: any = { [ExplosionShield] = true }
		function shield.absorbExplosion(_: any, x: number, y: number, amount: number): boolean
			bullets.log("shield", x, y, amount)
			return absorbs
		end
		local shields = Seq.with({}, shield)
		Vars.indexer = {
			getEnemy = function(_: any, team: any, flag: any): any
				assert.equal(team, Team.crux)
				assert.equal(flag, BlockFlag.shield)
				return shields
			end,
		}
		local ok, err = pcall(function()
			local function explode(): { any }
				Damage.dynamicExplosion(24, 24, 0, 22, 0, 8, true, false, Team.crux)
				for _ = 1, 10 do
					Time.update()
				end
				return bullets.takeLog()
			end
			-- two waves, both absorbed
			assert.equal(explode(), { { "shield", 24, 24, 11 }, { "shield", 24, 24, 11 } } :: { any })
			assert.equal(wall.health, 1000)
			absorbs = false
			assert.equal(#explode(), 4)
			assert.truthy(wall.health < 1000)
			shields = Seq.new()
			assert.equal(#explode(), 2)
		end)
		Vars.indexer = nil
		assert.truthy(ok, err)
	end),

	["a client seeks out what was suppressed, now and then"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		local wall = bullets.addBuild(Vars.content:block("thorium-wall-large"), Team.sharded, 3, 3, 1000)
		function wall.applyHealSuppression() end
		function wall.wasRecentlyHealed(): boolean
			return true
		end
		local count = 1
		Vars.indexer = {
			eachBlock = function(_: any, _: any, _: number, _: number, _: number, _: any, cons: any)
				for _ = 1, count do
					cons(wall)
				end
			end,
		}
		local function suppress(chance: number): { any }
			return bullets.shown({ "regenSuppressSeek" }, function()
				Damage.applySuppression(Team.crux, 1, 2, 3, 40, 0, chance, wall)
				Time.update()
			end)
		end
		Vars.headless = false
		local ok, err = pcall(function()
			-- half the time asked for left on it, or less, counts as new
			Time.setInternalTime(100)
			wall.healSuppressionTime = 120
			Mathf.rand:setSeed(5)
			local shown = suppress(1)
			Mathf.rand:setSeed(5)
			Mathf.random(1) -- the delay: a chance of 1 draws nothing
			local x = f32(wall.x + Mathf.range(8))
			local y = f32(wall.y + Mathf.range(8))
			assert.equal(#shown, 1)
			assert.truthy(rawequal(table.remove(shown[1]), wall))
			assert.equal(shown[1], { "regenSuppressSeek", x, y, 0, Pal.sapBullet } :: { any })
			wall.healSuppressionTime = 200
			assert.equal(#suppress(1), 0)
			-- the more buildings, the less of a chance each
			wall.healSuppressionTime = 0
			count = 4
			local total = 0
			for _ = 1, 200 do
				total += #suppress(1)
			end
			assert.truthy(total > 150 and total < 250, `{total} of 800`)
		end)
		Vars.headless = true
		Vars.indexer = nil
		assert.truthy(ok, err)
	end),

	["incendiaries light tiles around"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		Mathf.rand:setSeed(9)
		Damage.createIncend(64, 60, 30, 6)
		local lit = {}
		for _, tile in Vars.world.tiles do
			if Fires.get(tile) ~= nil then
				lit[`{tile.x} {tile.y}`] = true
			end
		end
		-- the same draws, and a new fire's own two
		Groups.clear()
		Mathf.rand:setSeed(9)
		local want = {}
		for _ = 1, 6 do
			local x = f32(64 + Mathf.range(30))
			local tile = Vars.world:tileWorld(x, f32(60 + Mathf.range(30)))
			if want[`{tile.x} {tile.y}`] == nil then
				want[`{tile.x} {tile.y}`] = true
				Fire.create()
			end
		end
		assert.equal(lit, want)
		-- off the world there is nothing to light
		Damage.createIncend(-900, -900, 1, 5)
	end),

	["armor takes its part of a blast, and one without a radius hits what it is on in full"] = bullets.headless(
		function()
			bullets.emptyWorld(8, 8)
			local unit = bullets.addUnit(Vars.content:unit("dagger"), Team.crux, 32, 32, 1, 8, 1000)
			unit.armor = 10
			Groups.unit:updatePhysics()
			bullets.updateTeams()
			local source: any = { type = { buildingDamageMultiplier = 1 }, team = Team.sharded }
			local function hit(radius: number, scaled: boolean, armorMult: number?): number
				unit.health = 1000
				Damage.damage(Team.sharded, 32, 32, radius, 30, false, true, false, scaled, source, armorMult)
				return 1000 - unit.health
			end
			assert.equal(hit(20, false), 20)
			assert.equal(hit(20, false, 0.5), 25)
			assert.equal(hit(20, false, 0), 30)
			assert.equal(hit(0, true), 20)
			unit.health = 1000
			Damage.damage(32, 32, 20, 30)
			assert.equal(unit.health, 980)
		end
	),

	["a player in a blast past everything triggers its achievement"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		local unit = bullets.addUnit(Vars.content:unit("dagger"), Team.crux, 32, 32, 0, 8, 1000)
		Groups.unit:updatePhysics()
		bullets.updateTeams()
		local deaths = 0
		local function count()
			deaths += 1
		end
		bullets.listen(EventType.Trigger.exclusionDeath, count)
		local function blast(damage: number, complete: boolean): number
			deaths = 0
			Damage.damage(Team.sharded, 32, 32, 20, damage, complete)
			return deaths
		end
		assert.equal(blast(9999999, true), 0)
		function unit.isPlayer(): boolean
			return true
		end
		assert.equal(blast(9999999, true), 1)
		assert.equal(blast(9999998, true), 0)
		assert.equal(blast(9999999, false), 0)
	end),

	["an explosion has its limits"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local fires = 0
		function Bullets.fireball.create()
			fires += 1
		end
		local function explode(flammability: number, explosiveness: number): number
			fires = 0
			return #bullets.shown({ "blockExplosionSmoke" }, function()
				Damage.dynamicExplosion(8, 8, flammability, explosiveness, 0, 16, true)
				for _ = 1, 80 do
					Time.update()
				end
			end) - 1
		end
		assert.equal({ explode(119, 0), fires }, { 0, 30 })
		assert.equal({ explode(400, 0), fires }, { 0, 30 })
		assert.equal({ explode(9, 0), fires }, { 0, 3 })
		assert.equal({ explode(0, 270), fires }, { 24, 0 })
		assert.equal({ explode(0, 400), fires }, { 25, 0 })
		assert.equal({ explode(0, 3), fires }, { 1, 0 })
	end),

	["a laser ends at the first enemy wall that takes it in"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local function wall(block: string, team: any, x: number): any
			return bullets.addBuild(Vars.content:block(block), team, x, 5, 1000)
		end
		wall("copper-wall", Team.crux, 4)
		wall("plastanium-wall", Team.sharded, 6)
		assert.equal(Damage.findAbsorber(Team.sharded, 8, 40, 120, 40), nil)
		local first = wall("plastanium-wall", Team.crux, 9)
		wall("plastanium-wall", Team.crux, 11)
		assert.truthy(rawequal(Damage.findAbsorber(Team.sharded, 8, 40, 120, 40), first))
		assert.equal(Damage.findAbsorber(Team.sharded, 8, 48, 120, 48), nil)

		local type_: any = BulletType.new(2, 10)
		type_:init()
		local b = Bullet.create()
		b.type, b.team = type_, Team.sharded
		b:set(8, 40)
		b:initVel(0, 1)
		bullets.updateTeams()
		-- a cap of 0 is no cap: only a laser is cut short
		assert.equal({ Damage.findLength(b, 100, true, 0), Damage.findLength(b, 100, false, 0) }, { 64, 100 })
		-- the first of two pierced, then the wall that takes a laser in
		assert.equal({ Damage.findLength(b, 100, true, 1), Damage.findLength(b, 100, true, 3) }, { 24, 64 })
		assert.equal(Damage.findLength(b, 100, false, 3), 80)
	end),

	["a line passes over what lies low, until it is past what it was aimed at"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		bullets.addBuild(Vars.content:block("conveyor"), Team.crux, 8, 5, 1000)
		bullets.addBuild(Vars.content:block("conveyor"), Team.crux, 11, 5, 1000)
		bullets.updateTeams()
		local type_: any = BulletType.new(2, 10)
		type_.pierce = true
		type_:init()
		local b = Bullet.create()
		b.type, b.team = type_, Team.sharded
		b:set(8, 40)
		b.originX, b.originY, b.damage = 8, 40, 10
		b:initVel(0, 1)
		b.aimX, b.aimY, b.aimTile = 80, 40, Vars.world:tile(10, 5)
		assert.equal({ Damage.findPierceLength(b, 1, 110), Damage.findPierceLength(b, 2, 110) }, { 80, 110 })
		bullets.takeLog()
		Damage.collideLine(b, Team.sharded, 8, 40, 0, 110)
		local hits = {}
		for _, row in bullets.takeLog() do
			table.insert(hits, row[2])
		end
		assert.equal(hits, { 1 })
	end),

	["a line hits no more than its cap, in order of distance"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local dagger = Vars.content:unit("dagger")
		-- in each other, so the length the cap leaves reaches them all
		for i = 0, 3 do
			bullets.addUnit(dagger, Team.crux, 60 + i, 40, 0, 12, 1000)
		end
		Groups.unit:updatePhysics()
		bullets.updateTeams()
		local type_: any = BulletType.new(2, 10)
		type_.pierce = true
		type_:init()
		local function heard(cap: number?, damage: number): { number }
			local b = type_:create(nil, Team.sharded, 8, 40, 0)
			b.damage = damage
			bullets.takeLog()
			Damage.collideLine(b, Team.sharded, 8, 40, 0, 100, false, true, cap)
			local out = {}
			for _, row in bullets.takeLog() do
				if row[1] == "heard" then
					table.insert(out, row[2])
				end
			end
			return out
		end
		assert.equal(heard(2, 10), { 0, 1 })
		assert.equal(heard(1, 0.5), { 0 })
		for _, cap in { 0, -1 } do
			assert.equal(#heard(cap, 10), 4)
		end
		assert.equal(#heard(nil, 10), 4)
		assert.equal(#heard(3, 0), 0)
	end),

	["damage to tiles reaches no further than a hundred of them"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		local wall = bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 6, 1, 1e6)
		bullets.updateTeams()
		local function hit(radius: number): number
			wall.health = 1e6
			Damage.tileDamage(Team.sharded, 1, 1, radius, 5000)
			Time.update()
			return 1e6 - wall.health
		end
		local most = hit(100)
		assert.truthy(most > 0 and hit(99) < most)
		assert.equal(hit(150), most)
		assert.equal(hit(1000), most)
	end),

	["an explosion shows what Java's does"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local FX = { "dynamicExplosion", "shockwave", "bigShockwave", "blockExplosionSmoke", "massiveExplosion" }
		local function explode(explosiveness: number, ...: any): { any }
			local args = { ... }
			return bullets.shown(FX, function()
				Damage.dynamicExplosion(10, 20, 0, explosiveness, 0, 16, table.unpack(args))
				for _ = 1, 10 do
					Time.update()
				end
			end)
		end
		local shockwave, big = { "shockwave", 10, 20 }, { "bigShockwave", 10, 20 }
		local explosion = { "dynamicExplosion", 10, 20, 2 }
		assert.equal(explode(15, false), { { "shake", 6.75, 6.75, 10, 20 }, explosion } :: { any })
		assert.equal(explode(16, false), { shockwave, { "shake", 7, 7, 10, 20 }, explosion } :: { any })
		-- the shake is 9 at most
		assert.equal(explode(30, false), { shockwave, { "shake", 9, 9, 10, 20 }, explosion } :: { any })
		assert.equal(explode(31, false), { shockwave, big, { "shake", 9, 9, 10, 20 }, explosion } :: { any })
		local massive = { "massiveExplosion", 10, 20, 2 }
		assert.equal(explode(4, false, Fx.massiveExplosion), { { "shake", 4, 4, 10, 20 }, massive } :: { any })
		assert.equal(explode(4, false, Fx.massiveExplosion, 1), { { "shake", 2, 2, 10, 20 }, massive } :: { any })
		assert.equal(
			explode(4, false, true, nil, Fx.massiveExplosion, 1),
			{ { "shake", 2, 2, 10, 20 }, massive } :: { any }
		)

		-- one smoke a wave, and no wave at 2 or less
		assert.equal(#explode(2, true), 2)
		local waves = explode(33, true)
		assert.equal(#waves, 7)
		for i = 5, 7 do
			assert.equal(waves[i][1], "blockExplosionSmoke")
			assert.truthy(math.abs(waves[i][2] - 10) <= 16 and math.abs(waves[i][3] - 20) <= 16)
		end
	end),

	["an explosion with power throws lightning"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local thrown: { any } = {}
		local create = Lightning.create
		Lightning.create = function(...: any)
			table.insert(thrown, { ... })
		end
		local ok, err = pcall(function()
			-- one for each 700, 8 at most, the first within 4 ticks
			Damage.dynamicExplosion(8, 9, 0, 0, 1, 8, true)
			for _ = 1, 5 do
				Time.update()
			end
			assert.equal(#thrown, 1)
			local first = thrown[1]
			assert.equal({ first[1], first[2], first[3] }, { Team.derelict, Pal.power, 4 } :: { any })
			assert.equal({ first[4], first[5] }, { 8, 9 })
			assert.truthy(first[7] >= 4 and first[7] <= 8, `{first[7]} long`)
			Damage.dynamicExplosion(8, 9, 0, 0, 1401, 8, true)
			Damage.dynamicExplosion(8, 9, 0, 0, 90000, 8, true)
			for _ = 1, 12 do
				Time.update()
			end
			assert.equal(#thrown, 12)
			Damage.dynamicExplosion(8, 9, 0, 0, 90000, 8, false)
			for _ = 1, 12 do
				Time.update()
			end
			assert.equal(#thrown, 12)
		end)
		Lightning.create = create
		assert.truthy(ok, err)
	end),

	["suppression reaches the other teams' buildings"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		local wall = bullets.addBuild(Vars.content:block("copper-wall"), Team.sharded, 3, 3, 1000)
		local own = bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 5, 5, 1000)
		function wall.applyHealSuppression(_: any, amount: number, color: any)
			bullets.log("suppressed", amount, color)
		end
		function wall.wasRecentlyHealed(_: any, duration: number): boolean
			bullets.log("asked", duration)
			return true
		end
		Vars.indexer = {
			eachBlock = function(_: any, team: any, x: number, y: number, range: number, pred: any, cons: any)
				assert.equal({ x, y, range }, { 1, 2, 3 })
				assert.truthy(team == nil and pred(wall) and not pred(own))
				cons(wall)
			end,
		}
		local ok, err = pcall(function()
			Damage.applySuppression(Team.crux, 1, 2, 3, 40, 5, 1, nil)
			assert.equal(bullets.takeLog(), { { "suppressed", 41, Pal.sapBullet }, { "asked", 720 } } :: { any })
			-- a client seeks out what it suppressed for the first time
			local shown = 0
			local at: any = rawget(Fx.regenSuppressSeek :: any, "at");
			(Fx.regenSuppressSeek :: any).at = function(_: any, x: number, y: number)
				assert.truthy(math.abs(x - wall.x) <= 4 and math.abs(y - wall.y) <= 4)
				shown += 1
			end
			Vars.headless = false
			Damage.applySuppression(Team.crux, 1, 2, 3, 40, 5, 1, nil, Pal.power)
			assert.equal(bullets.takeLog()[1], { "suppressed", 41, Pal.power } :: { any })
			wall.healSuppressionTime = 21
			Damage.applySuppression(Team.crux, 1, 2, 3, 40, 5, 1, nil)
			for _ = 1, 6 do
				Time.update()
			end
			(Fx.regenSuppressSeek :: any).at = at
			assert.equal(shown, 1)
		end)
		Vars.headless = true
		Vars.indexer = nil
		assert.truthy(ok, err)
	end),
})
