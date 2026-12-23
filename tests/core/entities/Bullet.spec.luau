--!strict
-- Rodustry: original file (GPL-3.0).
-- Bullets (src/core/entities/Bullet, bullet/BulletType, Lightning and Damage's lines), step by step against Java's:
-- random bullet types shot at random worlds (bullets-flight.json), and what lasers reach and hit (bullets-lines.json).
-- After each step every bullet, unit and building is compared to the bit, and so is the random source.

local assert = require("../../assert")
local Angles = require("../../../src/core/arc/math/Angles")
local Attribute = require("../../../src/core/world/meta/Attribute")
local keep = require("../../keep")
local bullets = require("../../bullets")
local Bullet: any = require("../../../src/core/entities/Bullet")
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local Damage = require("../../../src/core/entities/Damage")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local EventType: any = require("../../../src/core/game/EventType")
local Fire: any = require("../../../src/core/entities/Fire")
local Fires = require("../../../src/core/entities/Fires")
local Fx = require("../../../src/core/content/Fx")
local Groups = require("../../../src/core/gen/Groups")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Lightning = require("../../../src/core/entities/Lightning")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MassDriver: any = require("../../../src/core/world/blocks/distribution/MassDriver")
local EmpBulletType: any = require("../../../src/core/entities/bullet/EmpBulletType")
local MissileAI: any = require("../../../src/core/ai/types/MissileAI")
local MultiBulletType = require("../../../src/core/entities/bullet/MultiBulletType")
local Num = require("../../../src/core/java/Num")
local Pal = require("../../../src/core/graphics/Pal")
local Position = require("../../../src/core/arc/math/geom/Position")
local Pools = require("../../../src/core/arc/util/pooling/Pools")
local Puddle: any = require("../../../src/core/entities/Puddle")
local Puddles = require("../../../src/core/entities/Puddles")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Sounds = require("../../../src/core/gen/Sounds")
local sounds = require("../../sounds")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local float, bits, bit, indexOf = bullets.float, bullets.bits, bullets.bit, bullets.indexOf
local f32 = Num.f32

local TEAMS = { Team.sharded, Team.crux, Team.derelict, Team.malis }
-- What the vectors' listeners log.
local function listen()
	bullets.listen(EventType.UnitDamageEvent, function(e: any)
		bullets.log("damaged", indexOf(e.unit))
	end)
	bullets.listen(EventType.UnitBulletDestroyEvent, function(e: any)
		bullets.log("destroyed", indexOf(e.unit))
	end)
	bullets.listen(EventType.BulletCreateEvent, function(e: any)
		bullets.log("created", if e.bullet == nil then -1 else e.bullet.team.id)
	end)
	local Trigger = EventType.Trigger
	for _, trigger in { Trigger.fireCreate, Trigger.fireExtinguish, Trigger.neoplasmReact } do
		bullets.listen(trigger, function()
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
local function makeType(rows: { any }, on: any?): any
	local type_: any = if on == nil then BulletType.new() else on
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
		elseif kind == "effect" then
			type_[name] = bullets.loggedEffect(value)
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
	Lightning.lastSeed = 0
	-- each case its own ids, which a type can weave by, and nothing in the pools: a new fire or puddle draws on the
	-- random source, and one used again doesn't
	for _, class in { Bullet, Fire, Puddle } do
		class.create()
		Pools.get(class, class.create):clear()
	end
	firstId = c * 100000
	EntityGroup.checkNextId(2 ^ 31 - 2) -- past the last, so the next starts over
	EntityGroup.nextId()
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

-- The first few of them, as many as the vectors show.
local bulletsShown = 6

local function bulletState(): { any }
	local out: { any } = { Groups.bullet:size() }
	for _, b in Groups.bullet do
		if #out > bulletsShown then -- the count, and those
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

local function strike(type_: any, row: any)
	local what, team, x, y = row[2], Team.get(row[3]), float(row[4]), float(row[5])
	local angle, amount, length = float(row[6]), float(row[7]), row[8]
	if what == 0 then
		Lightning.create(team, Pal.power, amount, x, y, angle, length)
	elseif what == 1 then
		Lightning.create(type_, team, Pal.power, amount, x, y, angle, length)
	elseif what == 2 then
		Damage.dynamicExplosion(x, y, 0, 0, f32(amount * 400), 10, true, false, team)
	else
		type_:createNet(team, x, y, angle, amount, 1.25, 0.75)
	end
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

-- The class of a kind of bullet.
local function class(name: string): any
	return (require :: any)(`../../../src/core/entities/bullet/{name}`)
end

-- A bullet that comes at this one, or one that is gone.
local function intercepted(plain: any, b: any, row: any): any
	local ahead = float(row[2])
	local x, y = f32(b.x + Angles.trnsx(b:rotation(), ahead)), f32(b.y + Angles.trnsy(b:rotation(), ahead))
	local other = plain:create(nil, Team.malis, x, y, f32(b:rotation() + 180))
	other.damage = float(row[3])
	if row[4] == 1 then
		other:remove()
	end
	return other
end

local Driver: any = table.clone(Position :: any)
Driver.__index = Driver

function Driver.getX(self: any): number
	return self.x
end

function Driver.getY(self: any): number
	return self.y
end

function Driver.handlePayload(_: any, b: any, _data: any)
	bullets.log("payload", b.id - firstId, bits(b.x), bits(b.y))
	b:remove()
end

-- What a mass driver's bolt carries, from where it is to a driver ahead.
local function carried(b: any, row: any): any
	local data = MassDriver.DriverBulletData.new()
	-- Java's two drivers are entities, which take an id each
	EntityGroup.nextId()
	EntityGroup.nextId()
	local ahead, angle = float(row[2]), f32(b:rotation() + float(row[3]))
	data.from = setmetatable({ x = b.x, y = b.y, dead = false }, Driver)
	local x, y = f32(b.x + Angles.trnsx(angle, ahead)), f32(b.y + Angles.trnsy(angle, ahead))
	data.to = setmetatable({ x = x, y = y, dead = row[4] == 1 }, Driver)
	for _, item in row[5] do
		data.items[item[1] + 1] = item[2]
	end
	return data
end

return keep({}, {
	["bullets fly, hit and burst as Java's do, step by step"] = bullets.headless(function()
		listen()
		bulletsShown = 6
		for c, case in bullets.vectors("flight") do
			furnish(case.start)
			if c % 4 == 2 then
				Vars.state.rules.unitDamageMultiplier = f32(1.3)
				Vars.state.rules.blockDamageMultiplier = f32(0.7)
			end
			local type_ = makeType(case.type)
			local shot = type_
			if #case.multi > 0 then
				shot = MultiBulletType.new(case.multi[1], { type_, makeType(case.multi[3]) })
				shot.angleOffset = float(case.multi[2])
				shot:init()
			end
			ready(c)
			for i, op in case.ops do
				local where = `case {c}, step {i}`
				Time.delta = float(op[1])
				local chosen: any = nil
				for _, row in op[2] do
					if row[1] == "shoot" then
						assert.equal(bit(shoot(shot, row) ~= nil), row[14], `{where}: whether one was made`)
					elseif row[1] == "strike" then
						strike(type_, row)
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
		bulletsShown = 4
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

	["a strike on a shielded unit, and what a type says it does, are Java's"] = bullets.headless(function()
		listen()
		for c, case in bullets.vectors("strikes") do
			local where = `case {c}`
			bullets.emptyWorld(16, 16)
			local with, dagger = case.with, Vars.content:unit("dagger")
			local unit = bullets.addUnit(dagger, Team.crux, 64, 64, 0, 8, float(with[3]))
			local owner = bullets.addUnit(dagger, Team.sharded, 20, 20, 0, 8, 1000)
			unit.health, unit.shield, unit.armor = float(with[4]), float(with[5]), float(with[6])
			owner.health = 100
			local type_: any = BulletType.new()
			if with[1] == 1 then
				type_.fragBullet = BulletType.new(2, f32(7.3))
			end
			if with[2] == 1 then
				type_.spawnBullets:add(BulletType.new(2, f32(5.1)))
				type_.spawnBullets:add(BulletType.new(2, f32(3.7)))
			end
			makeType(case.type, type_)
			assert.equal(
				{ bits(type_:estimateDPS()), bits(type_:estimateDPS()), bits(type_.range) },
				case.says,
				`{where}: what it says`
			)
			local b = Bullet.create()
			b.type, b.team, b.owner, b.damage = type_, Team.sharded, owner, float(with[7])
			b:set(float(with[9]), float(with[10]))
			b:initVel(float(with[8]), 2)
			Mathf.rand:setSeed(c - 1)
			bullets.takeLog()
			type_:hitEntity(b, unit, unit.health)
			assert.equal(
				{
					bits(b.damage),
					bit(b:isAdded()),
					bit(b.hit),
					bits(unit.health),
					bits(unit.shield),
					bits(unit.vel.x),
					bits(unit.vel.y),
					bit(unit.dead),
					bits(owner.health),
					bullets.takeLog(),
				} :: { any },
				case.does,
				where
			)
		end
	end),

	["what points at a spot takes the nearest there, rails stop, and liquids put out fires"] = bullets.headless(
		function()
			listen()
			local KINDS = { "PointBulletType", "RailBulletType", "LiquidBulletType" }
			for c, case in bullets.vectors("aimed") do
				bullets.emptyWorld(16, 16)
				local fires: { any } = {}
				for _, row in case.start do
					if row[1] == "unit" then
						local flies = row[2] == 1
						local unit = bullets.addUnit(
							Vars.content:unit(if flies then "flare" else "dagger"),
							Team.get(row[3]),
							float(row[4]),
							float(row[5]),
							if flies then 1 else 0,
							float(row[6]),
							float(row[7])
						)
						unit.dead = row[8] == 1
					elseif row[1] == "build" then
						bullets.addBuild(Vars.content:block("copper-wall"), Team.get(row[2]), 8, 8, 200)
					elseif row[1] == "wall" then
						bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, row[2], row[3], 60)
					end
				end
				local type_: any = class(KINDS[case.kind + 1]).new()
				if case.kind == 2 then
					type_ = class("LiquidBulletType").new(Vars.content:liquid(case.liquid))
				end
				makeType(case.type, type_)
				ready(c)
				for _, row in case.start do
					if row[1] == "fire" then
						local tile = Vars.world:tile(row[2], row[3])
						Fires.create(tile)
						table.insert(fires, Fires.get(tile))
					end
				end
				bullets.takeLog()
				local shot = case.shot
				local b = type_:create(
					nil,
					nil,
					Team.sharded,
					float(shot[1]),
					float(shot[2]),
					float(shot[3]),
					type_.damage,
					1,
					1,
					nil,
					nil,
					float(shot[4]),
					float(shot[5]),
					nil
				)
				local far = b.fdata
				if case.kind == 2 then
					type_:hit(b, b.x, b.y)
				end
				local did, burned = bullets.takeLog(), {}
				for i, fire in fires do
					burned[i] = { bits(fire.time), bits(fire.lifetime) }
				end
				assert.equal(
					{
						bits(b.x),
						bits(b.y),
						bits(b.vel.x),
						bits(b.vel.y),
						Groups.bullet:size(),
						bit(b:isAdded()),
						bit(b.hit),
						bits(b.damage),
						bits(far),
						bullets.state(),
						burned,
						did,
						randomState(),
					} :: { any },
					case.does,
					`case {c}: {KINDS[case.kind + 1]}`
				)
			end
		end
	),

	["a mass driver's bolt arrives, or bursts with what it carries, as Java's does"] = bullets.headless(function()
		local rules = Vars.state.rules
		for c, case in bullets.vectors("bolts") do
			local where = `case {c}`
			bullets.emptyWorld(16, 16)
			Vars.state.rules.damageExplosions = case.rules[1] == 1
			for _, unit in case.units do
				bullets.addUnit(Vars.content:unit("dagger"), Team.crux, float(unit[1]), float(unit[2]), 0, 8, 500)
			end
			Time.delta = float(case.delta)
			ready(c)
			local type_: any = Vars.content:block("mass-driver").bullet
			local angle, fromX, fromY, toX, toY, dead = table.unpack(case.drivers)
			local b = type_:create(nil, Team.sharded, 64, 64, float(angle))
			local data = MassDriver.DriverBulletData.new()
			data.from = setmetatable({ x = float(fromX), y = float(fromY), dead = false }, Driver)
			data.to = setmetatable({ x = float(toX), y = float(toY), dead = dead == 1 }, Driver)
			-- Java's two drivers are entities, which take an id each
			EntityGroup.nextId()
			EntityGroup.nextId()
			for _, item in case.items do
				data.items[item[1] + 1] = item[2]
			end
			b.data = data
			bullets.takeLog()
			type_:update(b)
			assert.equal({ bits(b.x), bits(b.y), bullets.takeLog() } :: { any }, case.does, `{where}: arrives`)
			local dropped = bullets.shown({ "dropItem" }, function()
				type_:hit(b, b.x, b.y, true)
			end)
			for _, drop in dropped do
				if drop[1] == "dropItem" then
					assert.truthy(math.abs(drop[4] - b:rotation()) <= 100, `{where}: a drop flies ahead`)
				end
			end
			for t, after in case.after do
				if t > 1 then
					Time.update()
				end
				assert.equal(
					{ randomState(), bullets.state(), Groups.bullet:size() } :: { any },
					after,
					`{where}: tick {t - 1} after it bursts`
				)
			end
			bullets.takeLog()
			Time.clear()
			Time.delta = 1
		end
		rules.damageExplosions = true
	end),

	["bullets that are units fly, and bullets that leave units do, as Java's do"] = bullets.headless(function()
		-- a controller that leaves its unit alone
		local function still(): any
			return {
				setUnit = function() end,
				updateUnit = function() end,
				hit = function() end,
				removed = function() end,
			}
		end
		local function made(row: any, team: any): any
			local unit = Vars.content:unit(row[1]):create(team)
			unit:setController(still())
			unit:set(float(row[2]), float(row[3]))
			unit.aimX, unit.aimY = float(row[4]), float(row[5])
			unit:add()
			return unit
		end
		for c, case in bullets.vectors("spawns") do
			bullets.emptyWorld(32, 32)
			Vars.state.rules.disableUnitCap = true -- adding a unit over the cap kills it
			local spawn = Vars.content:unit(case.unit)
			local type_: any = BulletType.new()
			type_[if case.leaves then "despawnUnit" else "spawnUnit"] = spawn
			makeType(case.type, type_)
			ready(c)
			local first, enemy = made(case.units[1], Team.sharded), made(case.units[2], Team.crux)
			local duo = Vars.content:block("duo")
			local turret = duo:newBuilding():create(duo, Team.sharded)
			turret:set(f32(first.x + 10), first.y)
			local block = turret:unit()
			block.aimX, block.aimY = float(case.units[3][4]), float(case.units[3][5])
			local by, owned, x, y, angle, estimate, shot, ends, reach = table.unpack(case.shot)
			assert.equal(bits(type_:estimateDPS()), estimate, `case {c}: its damage`)
			assert.equal(bits(type_:calculateRange()), reach, `case {c}: its range`)
			local shooter = if by == 0 then nil elseif by == 1 then first elseif by == 2 then turret else enemy
			local owner = if owned == 1 then first else nil
			Vars.state.teams:updateTeamStats()
			x, y = float(x), float(y)
			local b = type_:create(owner, shooter, Team.sharded, x, y, float(angle), -1, 1, 1, nil, nil, -1, -1, nil)
			assert.equal(bit(b ~= nil), shot, `case {c}: a bullet comes back`)
			if ends == 1 then
				type_:despawned(b)
			elseif ends == 2 then
				type_:hit(b, x + 5, y)
			end
			local flying: { any }, now: { any } = {}, {}
			local function add(u: any)
				local ai = u.controller
				local shooterIs = -2
				if MissileAI.instanceOf(ai) then
					local by_ = ai.shooter
					shooterIs = if by_ == nil then -1 elseif by_ == first then 0 elseif by_ == block then 1 else 2
				end
				table.insert(now, {
					u.id - firstId,
					u.type.id,
					u.team.id,
					bits(u.x),
					bits(u.y),
					bits(u.rotation),
					bits(u.vel.x),
					bits(u.vel.y),
					bits(u.health),
					bits(u.elevation),
					bit(u.dead),
					bit(u:isAdded()),
					shooterIs,
				})
			end
			local t = 0
			for _, op in case.ops do
				while t < op[1] do
					flying = {}
					for _, u in Groups.unit do
						if MissileAI.instanceOf(u.controller) then
							table.insert(flying, u)
						end
					end
					Groups.unit:updatePhysics()
					Vars.state.teams:updateTeamStats()
					Time.update()
					for _, u in flying do
						u:update()
					end
					t += 1
				end
				now = {}
				for _, u in Groups.unit do
					add(u)
				end
				for _, u in flying do
					if not u:isAdded() then
						add(u)
					end
				end
				assert.equal(
					{ op[1], now, Groups.bullet:size(), randomState() } :: { any },
					op,
					`case {c} ({case.unit}), tick {t}`
				)
			end
			bullets.takeLog()
			Time.clear()
		end
	end),

	["hits find through the game's own indexer every building in reach"] = bullets.headless(function()
		local rand, touched = Rand.new(20261223), 0
		local BLOCKS = { "copper-wall", "battery", "power-node", "battery-large", "thorium-wall-large" }
		for case = 1, 60 do
			local placed: { any } = {}
			for i = 1, 9 do
				placed[i] = {
					3 + (i - 1) % 3 * 5 + rand:randomInt(1),
					3 + (i - 1) // 3 * 5 + rand:randomInt(1),
					BLOCKS[rand:randomInt(#BLOCKS - 1) + 1],
					if rand:chance(0.5) then Team.crux else Team.sharded,
					rand:random(0.1, 1),
				}
			end
			local type_: any = if case % 2 == 0 then EmpBulletType.new() else BulletType.new(2, 10)
			if case % 2 == 0 then
				type_.radius = rand:random(20, 90)
			else
				type_.splashDamage, type_.splashDamageRadius = 5, rand:random(20, 90)
				type_.healPercent, type_.healAmount = 10, 3
				type_.makeFire = case % 4 == 1
			end
			type_.hitEffect, type_.despawnEffect = Fx.none, Fx.none
			local x, y = rand:random(40, 100), rand:random(40, 100)
			local function run(plain: boolean): { any }
				bullets.emptyWorld(4, 4)
				Vars.initWorld()
				local world: any = Vars.world
				world:loadGenerator(18, 18, function(tiles: any)
					tiles:fill()
					tiles:eachTile(function(tile: any)
						tile:setFloor(Vars.content:block("stone"):asFloor())
					end)
				end)
				local builds: { any } = {}
				for i, row in placed do
					local tile = world:tile(row[1], row[2])
					tile:setBlock(Vars.content:block(row[3]), row[4], 0)
					builds[i] = tile.build
					tile.build.health = f32(tile.build.maxHealth * row[5])
				end
				local game = Vars.indexer
				bullets.builds = builds
				ready(case) -- which puts the plain list in its place
				-- every building within reach of its edge, as Java's indexer has it. Buildings tell it of their
				-- health besides, which the list has no use for.
				local list: any = setmetatable({}, { __index = game })
				function list.allBuildings(_: any, wx: number, wy: number, range: number, cons: (any) -> ())
					for _, build in builds do
						if build:within(wx, wy, range + build:hitSize() / 2) then
							cons(build)
						end
					end
				end
				function list.eachBlock(_: any, team: any, wx: any, wy: any, range: any, pred: any, cons: any): boolean
					local any = false
					list:allBuildings(wx, wy, range, function(build: any)
						if (team == nil or build.team == team) and pred(build) then
							any = true
							cons(build)
						end
					end)
					return any
				end
				Vars.indexer = if plain then list else game
				local b = type_:create(nil, Team.crux, x, y, 0)
				type_:hit(b, x, y, false)
				local out: { any } = {}
				for i, build in builds do
					local tile = build.tile
					out[i] = { bits(build.health), bits(build.timeScale), Fires.has(tile.x, tile.y) }
					local before = bits(f32(build.maxHealth * placed[i][5]))
					if out[i][1] ~= before or build.timeScale ~= 1 or out[i][3] then
						touched += 1
					end
				end
				return out
			end
			assert.equal(run(false), run(true), `case {case}`)
		end
		assert.truthy(touched > 100, `only {touched} buildings were hit`)
	end),

	["each kind's constructor sets what Java's does"] = bullets.headless(function()
		for _, kind in bullets.vectors("kinds")[1].constructed do
			local made: any = class(kind[1]).new()
			for _, row in kind[2] do
				local what, name, value = row[1], row[2], row[3]
				local where = `{kind[1]}.{name}`
				local has = made[name]
				if has == nil then
					assert.equal(what, "null", where)
				elseif what == "f" then
					assert.equal(bits(has), value, where)
				elseif what == "b" then
					assert.equal(has, value == 1, where)
				elseif what == "e" then
					assert.equal(has.id, value, where)
				elseif what == "status" or what == "liquid" then
					assert.equal(has.name, value, where)
				elseif what == "c" then
					assert.equal(Num.int32(has:rgba()), value, where)
				elseif what == "interp" then
					assert.equal({ bits(has(f32(0.15))), bits(has(f32(0.4))), bits(has(f32(0.85))) }, value, where)
				elseif what == "colors" then
					local colors: { number } = {}
					for i, color in has do
						colors[i] = Num.int32(color:rgba())
					end
					assert.equal(colors, value, where)
				else
					assert.equal(has, value, where)
				end
			end
		end
	end),

	["each kind estimates its damage and its range as Java's does"] = bullets.headless(function()
		for i, row in bullets.vectors("kinds")[1].says do
			local type_ = makeType(row[2], class(row[1]).new())
			assert.equal({
				bits(type_:estimateDPS()),
				bits(type_:continuousDamage()),
				bits(type_.range),
				bits(type_.drawSize),
				bits(type_.lightRadius),
				bit(type_.pierce),
				bit(type_.despawnHit),
			}, { table.unpack(row, 3) }, `{i}: {row[1]}`)
		end
	end),

	["each kind of bullet does what Java's does"] = bullets.headless(function()
		listen()
		bulletsShown = 6
		for c, case in bullets.vectors("kinds") do
			if c == 1 then -- the constructors
				continue
			end
			furnish(case.start)
			for _, unit in bullets.units do
				unit.hitSize = f32(unit.hitSize * float(case.big))
			end
			Vars.state.envAttrs:set(Attribute.heat, float(case.heat))
			for i, row in case.power do
				local build = bullets.builds[i]
				build.timeScale, build.health = float(row[2]), float(row[3])
				if case.kind == "EmpBulletType" and row[1] >= 0 then
					build.block = Vars.content:block(if row[1] == 1 then "battery" else "laser-drill")
					build.power = {
						graph = {
							getLastPowerProduced = function(): number
								return row[1]
							end,
						},
					}
				end
			end
			local kind = class(case.kind)
			local type_ = kind.new(if case.kind == "LiquidBulletType" then Vars.content:liquid(case.liquid) else nil)
			makeType(case.type, type_)
			assert.equal({ bits(type_.range), bits(type_.drawSize) }, case.range, `case {c}: its range`)
			local plain: any = BulletType.new(2, 9)
			plain.lifetime = 60
			plain:init()
			ready(c + 1999)
			for i, op in case.ops do
				local where = `case {c} ({case.kind}), step {i}`
				Time.delta = float(op[1])
				local b: any = nil
				for _, row in op[2] do
					if row[1] == "fire" then
						Fires.create(Vars.world:tile(row[2], row[3]))
					elseif row[1] == "shoot" then
						b = shoot(type_, row)
						assert.equal(bit(b ~= nil), row[14], `{where}: whether one was made`)
					elseif row[1] == "aim" then
						b.aimX, b.aimY = float(row[2]), float(row[3])
					elseif row[1] == "intercept" then
						b.data = intercepted(plain, b, row)
					elseif row[1] == "carry" then
						b.data = carried(b, row)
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
				local sum = 0
				for _, other in Groups.bullet do
					sum = f32(sum + other.fdata)
				end
				assert.equal(bits(sum), op[8], `{where}: fdata`)
			end
		end
	end),

	["it shows what Java's does"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local FX = {
			"hitBulletSmall",
			"hitBulletBig",
			"missileTrail",
			"healBlockFull",
			"trailFade",
			"lightning",
		}
		Vars.indexer = bullets.plainIndexer
		local type_: any = BulletType.new(2, 10)
		type_.despawnEffect = Fx.hitBulletBig
		type_.hitShake, type_.despawnShake = 3, 4
		type_:init()
		local b = type_:create(nil, Team.sharded, 40, 48, 90)
		assert.equal(b:rotation(), 90)
		local function shows(run: () -> ()): { any }
			return bullets.shown(FX, run)
		end

		local shown = shows(function()
			type_:hit(b, 1, 2)
		end)
		assert.equal(shown[1], { "hitBulletSmall", 1, 2, 90, type_.hitColor } :: { any })
		assert.equal({ shown[2][1], shown[2][2], shown[2][3] }, { "shake", 3, 3 } :: { any })
		assert.truthy(rawequal(shown[2][4], b))
		assert.equal(#shown, 2)
		-- at the end of its life only the other effect, unless it hits then
		shown = shows(function()
			type_:despawned(b)
		end)
		assert.equal(shown[1], { "hitBulletBig", 40, 48, 90, type_.hitColor } :: { any })
		assert.equal({ shown[2][1], shown[2][2], shown[2][3] }, { "shake", 4, 4 } :: { any })
		assert.equal(#shown, 2)
		type_.despawnHit = true
		shown = shows(function()
			type_:despawned(b)
		end)
		assert.equal({ shown[1][1], shown[3][1], #shown }, { "hitBulletSmall", "hitBulletBig", 4 } :: { any })

		-- its trail, at an interval or by chance
		type_.trailInterval = 5
		Time.setInternalTime(5)
		local function trail(): { any }
			return shows(function()
				type_:updateTrailEffects(b)
			end)
		end
		assert.equal(trail(), { { "missileTrail", 40, 48, 2, type_.trailColor } } :: { any })
		assert.equal(trail(), {})
		type_.trailInterval, type_.trailChance, type_.trailRotation = 0, 1, true
		assert.equal(trail(), { { "missileTrail", 40, 48, 90, type_.trailColor } } :: { any })
		type_.trailMinVelocity = 2
		assert.equal(#trail(), 1)
		type_.trailMinVelocity = 2.5
		assert.equal(#trail(), 0)
		type_.trailMinVelocity, type_.trailSpread = 0, 3
		Mathf.rand:setSeed(4)
		shown = trail()
		Mathf.rand:setSeed(4)
		Mathf.random(1)
		local off = Vec2.new():rnd(Mathf.random(3))
		assert.equal(shown[1], { "missileTrail", f32(40 + off.x), f32(48 + off.y), 90, type_.trailColor } :: { any })

		-- a trail that is left fades, and one that is empty doesn't
		local left = {
			length = 3,
			size = function(self: any): number
				return self.length
			end,
			copy = function(): string
				return "copy"
			end,
		}
		type_.trailLength = 6
		b.trail = left
		local function removed(): { any }
			return shows(function()
				type_:onRemoved(b)
			end)
		end
		assert.equal(removed(), { { "trailFade", 40, 48, 2, type_.trailColor, "copy" } } :: { any })
		left.length = 0
		assert.equal(removed(), {})
		b.trail = nil
		assert.equal(removed(), {})

		-- a building it heals
		type_.healPercent = 10
		local wall = bullets.addBuild(Vars.content:block("copper-wall"), Team.sharded, 3, 3, 100)
		wall.health = 50
		shown = shows(function()
			type_:hitTile(b, wall, 24, 24, 50, true)
		end)
		assert.equal(
			{ shown[1][1], shown[1][2], shown[1][3], shown[1][4], shown[1][5] },
			{ "healBlockFull", 24, 24, 0, type_.healColor } :: { any }
		)
		assert.truthy(rawequal(shown[1][6], wall.block))
		assert.equal(wall.health, 60)
		type_.splashDamageRadius = 60
		shown = shows(function()
			type_:createSplashDamage(b, 40, 48)
		end)
		assert.equal({ #shown, shown[1][1], shown[1][2], shown[1][3] }, { 1, "healBlockFull", 24, 24 } :: { any })
		assert.equal(wall.health, 70)

		-- lightning: the points it went through
		shown = shows(function()
			Lightning.create(Team.sharded, Pal.power, 5, 60, 60, 0, 9)
		end)
		assert.equal({ #shown, shown[1][1], shown[1][5] }, { 1, "lightning", Pal.power } :: { any })
		assert.equal(shown[1][6].size, 4)
		local first = shown[1][6]:first()
		assert.truthy(math.abs(first.x - 60) <= 3 and math.abs(first.y - 60) <= 3)
		Vars.indexer = nil
	end),

	["the kinds show what Java's do"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		Vars.indexer = bullets.plainIndexer
		local function made(name: string, ...: any): (any, any)
			local type_: any = class(name).new(...)
			type_:init()
			return type_, type_:create(nil, Team.sharded, 40, 48, 0)
		end

		-- a damaged building an EMP heals: a tenth of its health and 5 more
		local emp, b = made("EmpBulletType")
		emp.healPercent, emp.healAmount, emp.timeIncrease = 10, 5, 1
		local ally = bullets.addBuild(Vars.content:block("battery"), Team.sharded, 6, 6, 100)
		ally.health = 50
		local shown = bullets.shown({ "healBlockFull", "heal", "chainEmp" }, function()
			emp:hit(b, 40, 48)
		end)
		assert.equal(ally.health, 65)
		assert.equal({ #shown, shown[1][1] }, { 3, "shake" } :: { any }) -- the hit's own
		assert.equal(
			{ shown[2][1], shown[2][2], shown[2][3], shown[2][4], shown[2][5] },
			{ "healBlockFull", 48, 48, 1, emp.hitColor } :: { any }
		)
		assert.truthy(rawequal(shown[2][6], ally.block))
		assert.truthy(shown[3][1] == "heal" and rawequal(shown[3][2], ally) and shown[3][3] == 7)
		-- one that was absorbed does nothing more
		ally.health, b.absorbed = 50, true
		emp:hit(b, 40, 48)
		assert.equal(ally.health, 50)
		Vars.indexer = nil

		-- a liquid boils off in the heat, at a time its id gives
		Vars.state.envAttrs:set(Attribute.heat, 1)
		local water = Vars.content:liquid("water")
		local drop
		drop, b = made("LiquidBulletType", water)
		local boils = Mathf.randomSeed(b.id, 5)
		b.time = f32(boils - f32(0.01))
		shown = bullets.shown({ "vaporSmall" }, function()
			drop:update(b)
			assert.equal(b:isAdded(), true)
			b.time = boils
			drop:update(b)
		end)
		assert.equal(shown[1], { "vaporSmall", 40, 48, water.gasColor } :: { any })
		assert.equal({ #shown, shown[2][1] }, { 2, "shake" } :: { any }) -- as it goes
		assert.equal(b:isAdded(), false)

		-- a bolt drops some of what it carries
		local bolt
		bolt, b = made("MassDriverBolt")
		b.data = MassDriver.DriverBulletData.new()
		b.data.items[3] = 1000
		Mathf.rand:setSeed(8)
		shown = bullets.shown({ "dropItem" }, function()
			bolt:despawned(b)
		end)
		assert.equal({ #shown, shown[1][1] }, { 2, "shake" } :: { any })
		assert.equal({ shown[2][1], shown[2][2], shown[2][3] }, { "dropItem", 40, 48 } :: { any })
		assert.truthy(math.abs(shown[2][4]) <= 100)
		assert.truthy(rawequal(shown[2][6], Vars.content:item(2)))

		-- the beams that shake
		for _, name in { "ContinuousBulletType", "PointLaserBulletType" } do
			local beam
			beam, b = made(name)
			beam.shake = 2
			b.aimX, b.aimY = 8, 8
			shown = bullets.shown({}, function()
				beam:update(b)
			end)
			assert.equal({ #shown, shown[1][2], shown[1][3] }, { 1, 2, 2 })
			assert.truthy(rawequal(shown[1][4], b))
			beam.shake = 0
			assert.equal(
				bullets.shown({}, function()
					beam:update(b)
				end),
				{}
			)
		end
	end),

	["a unit's bullet does as much as its unit, and a building's as its team"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		Vars.state.rules.unitDamageMultiplier, Vars.state.rules.blockDamageMultiplier = 2, 3
		local unit = bullets.addUnit(Vars.content:unit("dagger"), Team.crux, 8, 8, 0, 8, 100)
		unit.damageMultiplier = 1.5
		local wall = bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 3, 3, 100)
		local type_: any = BulletType.new(2, 10)
		type_:init()
		assert.equal(type_:create(unit, 8, 8, 0).damage, 30)
		assert.equal(type_:create(wall, 8, 8, 0).damage, 30)
		assert.equal(type_:create(nil, Team.crux, 8, 8, 0).damage, 10)
		-- a bullet's own bullets are its owner's
		local child = type_:create(type_:create(unit, unit, Team.malis, 8, 8, 0, 5, 1, 1, nil, nil, 3, 3), 9, 9, 45)
		assert.truthy(rawequal(child.owner, unit) and rawequal(child.shooter, unit))
		assert.equal({ child.team, child.damage, child.aimX }, { Team.malis, 30, -1 } :: { any })
		-- a point aimed at with one coordinate of -1 is still a point: only -1, -1 is none
		local function aimed(x: number, y: number): any
			return type_:create(nil, Team.crux, 8, 8, 0, 5, 1, 1, nil, nil, x, y).aimTile
		end
		assert.truthy(rawequal(aimed(-1, 16), Vars.world:tile(0, 2)))
		assert.truthy(rawequal(aimed(16, -1), Vars.world:tile(2, 0)))
		assert.equal(aimed(-1, -1), nil)
	end),

	["a hit and a despawn sound"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		local type_: any = BulletType.new(2, 10)
		type_.hitEffect = Fx.none
		type_:init()
		local b = type_:create(nil, Team.crux, 8, 8, 0)
		type_.hitSound, type_.hitSoundPitch, type_.hitSoundPitchRange, type_.hitSoundVolume =
			Sounds.explosion, 2, 0, 0.5
		type_.despawnHit, type_.despawnSound = true, Sounds.shootDuo
		local heard = sounds.heard(function()
			type_:despawned(b)
		end)
		assert.equal(heard, { { "explosion", 8, 8, 2, 0.5 }, { "shootDuo", 8, 8, 1, 1 } } :: { sounds.Heard })
	end),

	["what lies low is hit only by what was aimed at it, or not aimed"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local type_: any = BulletType.new(2, 10)
		type_:init()
		local low = bullets.addBuild(Vars.content:block("conveyor"), Team.crux, 5, 5, 100)
		local wall = bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 9, 5, 100)
		local b = Bullet.create()
		b.type, b.team = type_, Team.sharded
		b.originX, b.originY = 0, 40
		local function hits(on: any, x: number): boolean
			return b:checkUnderBuild(on, x, 40)
		end
		b.aimX, b.aimY, b.aimTile = 72, 40, Vars.world:tile(9, 5)
		assert.equal({ hits(low, 40), hits(wall, 72) }, { false, true })
		-- aimed at nothing: both are -1, and one alone is a place
		b.aimX, b.aimY = -1, 40
		assert.equal(hits(low, 40), false)
		b.aimX, b.aimY = 72, -1
		assert.equal(hits(low, 40), false)
		b.aimX = -1
		assert.equal(hits(low, 40), true)
		b.aimX = 72
		-- aimed at it, or a type that hits all, or its own team's
		b.aimTile = Vars.world:tile(5, 5)
		assert.equal(hits(low, 40), true)
		b.aimTile = nil
		assert.equal(hits(low, 40), false)
		type_.hitUnder = true
		assert.equal(hits(low, 40), true)
		type_.hitUnder = false
		low.team = Team.sharded
		assert.equal(hits(low, 40), true)
		low.team = Team.crux
		-- one that pierces, more than two past what it was aimed at
		b.aimTile = Vars.world:tile(9, 5)
		type_.pierce = true
		assert.equal({ hits(low, 74), hits(low, 74.5) }, { false, true })
	end),

	["floors and walls that stop a bullet count as a hit"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		local type_: any = BulletType.new(2, 10)
		type_:init()
		local function flies(over: string, block: string): { boolean }
			for x = 0, 7 do
				bullets.setTile(x, 3, over, block)
			end
			local b = type_:create(nil, Team.sharded, 0, 24, 0)
			b:tileRaycast(0, 3, 5, 3)
			local out = { b.hit, b:isAdded() }
			Groups.clear()
			return out
		end
		assert.equal(flies("stone", "stone-wall"), { false, true })
		type_.collideFloor = true
		assert.equal(flies("stone", "air"), { true, false })
		assert.equal(flies("deep-water", "air"), { false, true })
		assert.equal(flies("deep-water", "stone-wall"), { true, false })
		type_.collideFloor, type_.collideTerrain = false, true
		assert.equal(flies("stone", "air"), { false, true })
		assert.equal(flies("stone", "stone-wall"), { true, false })
		-- a laser that a wall of its own team's takes in
		type_.collideTerrain, type_.collidesTeam = false, true
		type_.laserBullet, type_.pierceBuilding = true, true
		flies("stone", "air")
		bullets.addBuild(Vars.content:block("plastanium-wall"), Team.crux, 3, 3, 1000)
		bullets.updateTeams()
		local b = type_:create(nil, Team.sharded, 0, 24, 0)
		b:tileRaycast(0, 3, 5, 3)
		assert.equal({ b.hit, b:isAdded() }, { true, false })
	end),

	["lightning stops at an insulated wall, and shows it"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		for i = 0, 15 do
			bullets.addBuild(Vars.content:block("plastanium-wall"), Team.crux, 9, i, 1e6)
			bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 7, i, 1e6)
		end
		bullets.updateTeams()
		local lines: any = nil
		local shown = bullets.shown({ "lightning" }, function()
			Lightning.create(Team.sharded, Pal.lancerLaser, 5, 40, 64, 0, 40)
		end)
		for _, row in shown do
			if row[1] == "lightning" then
				lines = row[6]
			end
		end
		local last = lines:peek()
		assert.equal({ last.x, last.y % 8 }, { 72, 0 })
		for i = 0, lines.size - 2 do
			assert.truthy(lines:get(i).x < 72)
		end
		assert.truthy(lines.size > 2 and lines.size < 20)
	end),

	["lightning jumps to eight units, then wanders the way it was sent"] = bullets.headless(function()
		bullets.emptyWorld(32, 16)
		local dagger = Vars.content:unit("dagger")
		for i = 1, 10 do
			bullets.addUnit(dagger, Team.crux, 40 + 14 * i, 24, 0, 4, 1e6)
		end
		Groups.unit:updatePhysics()
		bullets.updateTeams()
		local lines: any = nil
		local shown = bullets.shown({ "lightning" }, function()
			Lightning.create(Team.sharded, Pal.lancerLaser, 5, 40, 24, 90, 24)
		end)
		for _, row in shown do
			if row[1] == "lightning" then
				lines = row[6]
			end
		end
		assert.equal(lines.size, 12)
		for i = 1, 8 do
			local point = lines:get(i)
			assert.truthy(math.abs(point.x - (40 + 14 * i)) <= 3 and math.abs(point.y - 24) <= 3, `jump {i}`)
		end
		for i = 9, 11 do
			assert.truthy(lines:get(i).y > 30, `step {i}`)
		end
	end),

	["a speed or a life with one end of its range set is random"] = bullets.headless(function()
		bullets.emptyWorld(8, 8)
		for _, field in { "velocityScaleRandMin", "velocityScaleRandMax", "lifeScaleRandMin", "lifeScaleRandMax" } do
			local type_: any = BulletType.new(4, 10)
			type_.lifetime = 40
			local low = string.find(field, "Min") ~= nil
			type_[field] = if low then 0.5 else 1.5
			type_:init()
			local b = type_:create(nil, Team.crux, 8, 8, 0)
			local got = if string.find(field, "velocity") then b.vel:len() / 4 else b.lifetime / 40
			assert.truthy(if low then got > 0.5 and got < 1 else got > 1 and got < 1.5, `{field}: {got}`)
		end
	end),

	["frags wait for the next update only if they and the bullet both say so"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local function frags(delay: boolean, fragDelays: boolean?): { number }
			local type_: any = BulletType.new(2, 10)
			type_.fragBullets, type_.delayFrags = 3, delay
			if fragDelays ~= nil then
				type_.fragBullet = BulletType.new(1, 1)
				type_.fragBullet.delayFrags = fragDelays
			end
			type_:init()
			local b = type_:create(nil, Team.sharded, 64, 64, 0)
			type_:hit(b)
			local now = Groups.bullet:size() - 1
			Time.update()
			local after = Groups.bullet:size() - 1
			Groups.clear()
			return { now, after }
		end
		assert.equal(frags(false, false), { 3, 3 })
		assert.equal(frags(true, false), { 3, 3 })
		assert.equal(frags(false, true), { 3, 3 })
		assert.equal(frags(true, true), { 0, 3 })
		assert.equal(frags(true, nil), { 0, 0 })
	end),

	["flak bursts by a unit's edge, once"] = bullets.headless(function()
		bullets.emptyWorld(32, 16)
		local flak: any = class("FlakBulletType").new(0, 1)
		flak.explodeRange, flak.explodeDelay, flak.flakDelay, flak.flakInterval, flak.collidesGround = 20, 3, 0, 1, true
		flak.lifetime = 100
		flak:init()
		Time.time = 10
		-- a unit 10 wide is reached from 25 away, and not from 26
		local unit = bullets.addUnit(Vars.content:unit("dagger"), Team.crux, 100, 64, 0, 10, 100)
		Groups.unit:updatePhysics()
		bullets.updateTeams()
		local function after(distance: number): number
			local b = flak:create(nil, Team.sharded, unit.x - distance, unit.y, 0)
			b.time = 5
			flak:update(b)
			Time.clear()
			return b.fdata
		end
		assert.equal({ after(24.5), after(26) }, { -1, 0 })

		-- the bullet goes when its delay is up, unless it was used again since
		for _, again in { false, true } do
			local b = flak:create(nil, Team.sharded, unit.x - 10, unit.y, 0)
			b.time = 5
			flak:update(b)
			if again then
				b.fdata = 0
			end
			for _ = 1, 4 do
				Time.update()
			end
			assert.equal(b.time, if again then 5 else b.lifetime)
		end
	end),

	["an interceptor takes a bullet no stronger than it, and weakens a stronger one"] = bullets.headless(function()
		bullets.emptyWorld(16, 16)
		local interceptor: any = class("InterceptorBulletType").new(1, 10)
		interceptor:init()
		local plain: any = BulletType.new(1, 10)
		plain:init()
		local function meet(damage: number): { any }
			local other = plain:create(nil, Team.crux, 70, 70, 180)
			other.damage, other.deltaX, other.deltaY = damage, -4, -4
			local b = interceptor:create(nil, Team.sharded, 64, 64, 0)
			b.data, b.deltaX, b.deltaY = other, 4, 4
			interceptor:update(b)
			return { b:isAdded(), other:isAdded(), other.damage }
		end
		assert.equal(meet(9), { false, false, 9 } :: { any })
		assert.equal(meet(10), { false, false, 10 } :: { any })
		assert.equal(meet(15), { false, true, 5 } :: { any })
	end),

	["it is pooled"] = bullets.headless(function()
		local first = Bullet.create()
		first.frags, first.hit = 3, true
		first:reset()
		assert.equal({ first.frags, first.justSpawned }, { 0, true } :: { any })
		assert.equal(first.hit, false)
	end),
})
