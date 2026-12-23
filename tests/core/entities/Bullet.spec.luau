--!strict
-- Rodustry: original file (GPL-3.0).
-- Bullets (src/core/entities/Bullet, bullet/BulletType, Lightning and Damage's lines), step by step against Java's:
-- random bullet types shot at random worlds (bullets-flight.json), and what lasers reach and hit (bullets-lines.json).
-- After each step every bullet, unit and building is compared to the bit, and so is the random source.

local assert = require("../../assert")
local bullets = require("../../bullets")
local Bullet: any = require("../../../src/core/entities/Bullet")
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local Damage = require("../../../src/core/entities/Damage")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local Events = require("../../../src/core/arc/Events")
local EventType: any = require("../../../src/core/game/EventType")
local Fire: any = require("../../../src/core/entities/Fire")
local Fires = require("../../../src/core/entities/Fires")
local Fx = require("../../../src/core/content/Fx")
local Groups = require("../../../src/core/gen/Groups")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Lightning = require("../../../src/core/entities/Lightning")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Pools = require("../../../src/core/arc/util/pooling/Pools")
local Puddle: any = require("../../../src/core/entities/Puddle")
local Puddles = require("../../../src/core/entities/Puddles")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local float, bits, bit, indexOf = bullets.float, bullets.bits, bullets.bit, bullets.indexOf
local f32 = Num.f32

local TEAMS = { Team.sharded, Team.crux, Team.derelict, Team.malis }
local listening = false

-- What the vectors' listeners log: Java's stay from one set of vectors to the next.
local function listen()
	if listening then
		return
	end
	listening = true
	Events.on(EventType.UnitDamageEvent, function(e: any)
		bullets.log("damaged", indexOf(e.unit))
	end)
	Events.on(EventType.UnitBulletDestroyEvent, function(e: any)
		bullets.log("destroyed", indexOf(e.unit))
	end)
	local Trigger = EventType.Trigger
	for _, trigger in { Trigger.fireCreate, Trigger.fireExtinguish, Trigger.neoplasmReact } do
		Events.run(trigger, function()
			bullets.log("trigger", trigger.ordinal)
		end)
	end
end

local SENSED = {
	"rotation",
	"health",
	"maxHealth",
	"x",
	"y",
	"velocityX",
	"velocityY",
	"dead",
	"team",
	"range",
	"shootX",
	"shootY",
	"speed",
	"size",
	"bulletLifetime",
	"bulletTime",
	"color",
	"ammo",
}
local SET = {
	"health",
	"x",
	"y",
	"velocityX",
	"velocityY",
	"rotation",
	"team",
	"speed",
	"bulletLifetime",
	"bulletTime",
	"ammo",
}

-- The type a case describes: [kind, name, value] for each field it sets.
local function makeType(rows: { any }): any
	local type_: any = BulletType.new()
	for _, row in rows do
		local kind, name, value = row[1], row[2], row[3]
		if kind == "f" then
			type_[name] = float(value)
		elseif kind == "i" then
			type_[name] = value
		elseif kind == "b" then
			type_[name] = value == 1
		elseif kind == "status" then
			type_[name] = (StatusEffects :: any)[value]
		elseif kind == "liquid" then
			type_[name] = Vars.content:liquid(value)
		elseif kind == "bullet" then
			type_[name] = makeType(value)
		elseif kind == "spawn" then
			type_[name]:add(makeType(value))
		end
	end
	type_:init()
	return type_
end

local function furnish(start: { any })
	bullets.emptyWorld(16, 16)
	for _, row in start do
		if row[1] == "unit" then
			local unit = bullets.addUnit(
				Vars.content:unit(row[2]),
				Team.get(row[3]),
				float(row[4]),
				float(row[5]),
				float(row[6]),
				float(row[7]),
				float(row[8])
			)
			unit.vel:set(float(row[9]), float(row[10]))
			unit.armor, unit.shield, unit.rotation = float(row[11]), float(row[12]), float(row[13])
			unit.aimX, unit.aimY = float(row[14]), float(row[15])
			unit.maxHealth, unit.damageMultiplier = float(row[16]), float(row[17])
		elseif row[1] == "build" then
			local build = bullets.addBuild(Vars.content:block(row[2]), Team.get(row[3]), row[4], row[5], float(row[6]))
			build.maxHealth = float(row[7])
		else
			local wall = row[4] == 1
			bullets.setTile(row[2], row[3], if wall then "stone" else "space", if wall then "stone-wall" else "air")
		end
	end
end

local firstId = 0

local function ready(c: number)
	Groups.unit:updatePhysics()
	bullets.updateTeams()
	for _, team in TEAMS do
		local tree = QuadTree.new(Vars.world:getQuadBounds(Rect.new()))
		for _, b in bullets.builds do
			if b.team == team then
				tree:insert(b)
			end
		end
		team:data().buildingTree = tree
	end
	Vars.indexer = bullets.plainIndexer
	Groups.updatePooling()
	Lightning.resetSeed()
	-- each case its own ids, which a type can weave by, and nothing in the pools: a new fire or puddle draws on the
	-- random source, and one used again doesn't
	for _, class in { Bullet, Fire, Puddle } do
		class.create()
		Pools.get(class, class.create):clear()
	end
	firstId = c * 100000
	EntityGroup.checkNextId(firstId - 1)
	Mathf.rand:setSeed(c - 1)
end

local function at(index: number): any?
	if index < 0 then
		return nil
	end
	return if index >= 1000 then bullets.builds[index - 999] else bullets.units[index + 1]
end

local function mover(b: any)
	b:moveRelative(0.25, 0.5)
end

local function shoot(type_: any, row: any): any?
	local form, owner: any, team = row[2], at(row[3]), Team.get(row[4])
	local x, y, angle, damage = float(row[5]), float(row[6]), float(row[7]), float(row[8])
	local velocity, life, aimX, aimY = float(row[9]), float(row[10]), float(row[11]), float(row[12])
	if form == 0 then
		return type_:create(owner, x, y, angle)
	elseif form == 1 then
		return type_:create(owner, team, x, y, angle)
	elseif form == 2 then
		return type_:create(owner, team, x, y, angle, velocity)
	elseif form == 3 then
		return type_:create(owner, team, x, y, angle, velocity, life)
	elseif form == 4 then
		return type_:create(owner, team, x, y, angle, velocity, life, mover)
	elseif form == 5 then
		return type_:create(owner, team, x, y, angle, damage, velocity, life, nil)
	elseif form == 6 then
		return type_:create(owner, team, x, y, angle, damage, velocity, life, nil, mover)
	elseif form == 7 then
		return type_:create(owner, team, x, y, angle, damage, velocity, life, nil, nil, aimX, aimY)
	elseif form == 8 then
		local first = bullets.units[1]
		return type_:create(owner, first, team, x, y, angle, damage, velocity, life, nil, nil, aimX, aimY)
	end
	local target = at(row[13])
	return type_:create(owner, nil, team, x, y, angle, damage, velocity, life, nil, mover, aimX, aimY, target)
end

local function bulletState(): { any }
	local out: { any } = { Groups.bullet:size() }
	for _, b in Groups.bullet do
		if #out > 10 then -- the count, and ten of them
			break
		end
		table.insert(out, {
			b.id - firstId,
			b.team.id,
			bits(b.x),
			bits(b.y),
			bits(b.vel.x),
			bits(b.vel.y),
			bits(b:rotation()),
			bits(b.time),
			bits(b.lifetime),
			bits(b.damage),
			bit(b.hit),
			bit(b.absorbed),
			b.frags,
			b.collided.size,
			indexOf(b.stickyTarget),
			indexOf(b.owner),
			indexOf(b.shooter),
		})
	end
	return out
end

local function spilled(): { any }
	local puddles, amount, fires = 0, 0, 0
	for _, tile in Vars.world.tiles do
		local puddle = Puddles.get(tile)
		if puddle ~= nil then
			puddles += 1
			amount = f32(amount + puddle.amount)
		end
		if Fires.get(tile) ~= nil then
			fires += 1
		end
	end
	return { puddles, bits(amount), fires }
end

local function randomState(): number
	local rand: any = Mathf.rand
	return Num.int32(bit32.bxor(rand.seed0lo, rand.seed1lo))
end

local function compare(where: string, row: { any }, first: number)
	assert.equal(bulletState(), row[first + 1], `{where}: the bullets`)
	assert.equal(bullets.state(), row[first + 2], `{where}: the units and buildings`)
	assert.equal(spilled(), row[first + 3], `{where}: the puddles and fires`)
	assert.equal(bullets.takeLog(), row[first], `{where}: what happened`)
	assert.equal(randomState(), row[first + 4], `{where}: the random source`)
end

local function senses(b: any): { string }
	local out: { string } = {}
	for i, name in SENSED do
		local value = b:sense(LAccess[name])
		local buf = buffer.create(8)
		buffer.writef64(buf, 0, value)
		local hi, lo = buffer.readu32(buf, 4), buffer.readu32(buf, 0)
		out[i] = if value ~= value
			then "nan"
			elseif hi == 0 then string.format("%x", lo)
			else string.format("%x%08x", hi, lo)
	end
	return out
end

local function act(row: any, b: any)
	local what, value = row[2], float(row[4])
	if what == 0 then
		b:absorb()
	elseif what == 1 then
		b:remove()
	elseif what == 2 then
		b.keepAlive = true
	elseif what == 3 then
		b:turn(f32(value / 40), f32(-value / 60))
	elseif what == 4 then
		b:rotation(f32(value * 9))
	else
		b:setPropObject(LAccess.team, Team.crux)
	end
end

return {
	["bullets fly, hit and burst as Java's do, step by step"] = bullets.headless(function()
		listen()
		for c, case in bullets.vectors("flight") do
			furnish(case.start)
			if c % 4 == 2 then
				Vars.state.rules.unitDamageMultiplier = f32(1.3)
				Vars.state.rules.blockDamageMultiplier = f32(0.7)
			end
			local type_ = makeType(case.type)
			ready(c)
			for i, op in case.ops do
				local where = `case {c}, step {i}`
				Time.delta = float(op[1])
				local chosen: any = nil
				for _, row in op[2] do
					if row[1] == "shoot" then
						assert.equal(bit(shoot(type_, row) ~= nil), row[14], `{where}: whether one was made`)
					elseif row[1] == "do" or row[1] == "set" then
						chosen = Groups.bullet:index(row[3])
						if row[1] == "do" then
							act(row, chosen)
						else
							chosen:setProp(LAccess[SET[row[2] + 1]], float(row[4]))
						end
					else
						local want = table.clone(row[2])
						for s, text in want do
							want[s] = if text == "7ff8000000000000" then "nan" else text
						end
						assert.equal(senses(chosen), want, `{where}: what logic senses`)
					end
				end
				for _, unit in bullets.units do
					unit:set(f32(unit.x + f32(unit.vel.x * Time.delta)), f32(unit.y + f32(unit.vel.y * Time.delta)))
					unit.rotation = f32(unit.rotation + 2)
				end
				Groups.updatePooling()
				Groups.bullet:updatePhysics()
				Groups.unit:updatePhysics()
				bullets.updateTeams()
				Groups.bullet:update()
				Groups.bullet:collide()
				Time.update()
				compare(where, op, 3)
			end
		end
	end),

	["lasers reach and hit what Java's do"] = bullets.headless(function()
		listen()
		for c, case in bullets.vectors("lines") do
			furnish(case.start)
			local type_ = makeType(case.type)
			type_.laserAbsorb = case.laserAbsorb == 1
			ready(c + 1000)
			for i, op in case.ops do
				local kind = op[1]
				local where = `case {c}, step {i} (kind {kind})`
				local x, y, angle, length = float(op[2]), float(op[3]), float(op[4]), float(op[5])
				local large, laser, cap = op[6] == 1, op[7] == 1, op[8]
				local b: any = shoot(type_, op[11][1])
				local result = 0
				if b ~= nil then
					if kind < 6 then
						b:set(x, y)
						b:rotation(angle)
					end
					if kind == 0 then
						result = Damage.findLaserLength(b, length)
					elseif kind == 1 then
						result = Damage.findLength(b, length, laser, cap)
					elseif kind == 2 then
						result = Damage.findPierceLength(b, cap, length)
					elseif kind == 3 then
						result = Damage.findPierceLength(b, cap, laser, length)
					elseif kind == 4 then
						result = Damage.collideLaser(b, length, large, laser, -1)
					elseif kind == 5 then
						result = Damage.collideLaser(b, length, large, laser, cap)
					elseif kind == 6 then
						Damage.collideLine(b, b.team, x, y, angle, length)
					elseif kind == 7 then
						if large then
							Damage.collideLine(b, b.team, x, y, angle, length, large)
						else
							Damage.collideLine(b, b.team, x, y, angle, length, true, laser)
						end
					elseif kind == 8 then
						Damage.collideLine(b, b.team, x, y, angle, length, large, laser, cap)
					else
						Damage.collidePoint(b, b.team, Fx.none, x, y)
					end
				end
				Groups.updatePooling()
				Time.update()
				assert.equal(bits(result), op[9], `{where}: the length`)
				assert.equal(bits(if b == nil then 0 else b.fdata), op[10], `{where}: fdata`)
				compare(where, op, 12)
			end
		end
	end),

	["it is pooled"] = bullets.headless(function()
		local first = Bullet.create()
		first.frags, first.hit = 3, true
		first:reset()
		assert.equal({ first.frags, first.justSpawned }, { 0, true } :: { any })
		assert.equal(first.hit, false)
	end),
}
