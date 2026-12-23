--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Damage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by their arguments; floats rounded per step.

-- Utility class for damaging in an area.
--
-- The translation:
--   - Java's overloads are one method each, told apart by their arguments:
--       damage(x, y, radius, damage), damage(team, x, y, radius, damage, complete?, air?, ground?, scaled?, source?,
--         armorMult?) and damage(team, x, y, radius, damage, air, ground)
--       dynamicExplosion(x, y, flammability, explosiveness, power, radius, damage), then nothing, explosionFx,
--         baseShake? or fire, ignoreTeam, explosionFx?, baseShake?
--       findPierceLength(b, pierceCap, length) and (b, pierceCap, laser, length)
--       applySuppression, collideLine, status and tileDamage with their last parameters optional
--     A null team is nil, so damage(nil, x, y, ...) hurts everyone, as there.
--   - A building's damage(team, amount) and damage(bullet, team, amount) are damageTeam and damageBullet
--     (docs/ENTITY_COMPONENTS.md).
--   - The statics are shared by every call, as Java's are.
--   - One of upstream's oddities is kept: collideLine's neighbors of a hit building collide at x = p.x + cx * tilesize.
--
-- What needs the block indexer (applySuppression, and a dynamicExplosion that spares a team) errors "not yet ported"
-- until Vars has one.
local BlockFlag = require("../world/meta/BlockFlag")
local Effect = require("./Effect")
local EntityProcess = require("./EntityProcess")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local ExplosionShield = require("../world/blocks/ExplosionShield")
local FloatSeq = require("../arc/struct/FloatSeq")
local Fx = require("../content/Fx")
local Geometry = require("../arc/math/geom/Geometry")
local IntFloatMap = require("../arc/struct/IntFloatMap")
local IntSet = require("../arc/struct/IntSet")
local Intersector = require("../arc/math/geom/Intersector")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Point2 = require("../arc/math/geom/Point2")
local Pool = require("../arc/util/pooling/Pool")
local Pools = require("../arc/util/pooling/Pools")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Team = require("../game/Team")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Units = require("./Units")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32
local is = EntityProcess.is

local Damage = {}

type Cons = (any) -> ()
type Boolf = (any) -> boolean

local function notPorted(what: string): never
	error(`Damage: not yet ported ({what})`, 3)
end

-- Vars, on first use: it loads the content, which loads this module. So for World, Fires, Lightning and the bullets.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local worldClassModule: any = nil
local function worldClass(): any
	if worldClassModule == nil then
		worldClassModule = (require :: any)("../core/World")
	end
	return worldClassModule
end

local function indexer(): any
	return vars().indexer or notPorted("the block indexer")
end

local Collided = {}
Collided.__index = Collided;
(Collided :: any)[Pool.Poolable] = true
Damage.Collided = Collided

function Collided.new(): any
	return setmetatable({ x = 0, y = 0, target = nil }, Collided)
end

function Collided.set(self: any, x: number, y: number, target: any): any
	self.x = x
	self.y = y
	self.target = target
	return self
end

function Collided.reset(self: any)
	self.target = nil
end

local bulletDamageEvent = (EventType :: any).UnitDamageEvent.new()
local rect = Rect.new()
local hitrect = Rect.new()
local vec, seg1, seg2 = Vec2.new(), Vec2.new(), Vec2.new()
local collidedBlocks = IntSet.new()
local damages = IntFloatMap.new()
local collided = Seq.new()
local collidePool = Pools.get(Collided, Collided.new)
local builds = Seq.new()
local distances = FloatSeq.new()

local furthest: any = nil
local maxDst = 0
local tmpBuilding: any = nil
local tmpUnit: any = nil

function Damage.applySuppression(
	team: any,
	x: number,
	y: number,
	range: number,
	reload: number,
	maxDelay: number,
	applyParticleChance: number,
	source: any?,
	effectColor: any?
)
	local color = if effectColor == nil then Pal.sapBullet else effectColor
	local Vars = vars()
	builds:clear()
	indexer():eachBlock(nil, x, y, range, function(build: any): boolean
		return build.team ~= team
	end, function(build: any)
		local prev = build.healSuppressionTime
		build:applyHealSuppression(f32(reload + 1), color)

		--TODO maybe should be block field instead of instanceof check
		if build:wasRecentlyHealed(60 * 12) or build.block.suppressable then
			--add prev check so ability spam doesn't lead to particle spam (essentially, recently suppressed blocks don't
			--get new particles)
			if not Vars.headless and f32(prev - Time.time) <= f32(reload / 2) then
				builds:add(build)
			end
		end
	end)

	--to prevent particle spam, the amount of particles is to remain constant (scales with number of buildings)
	local scaledChance = f32(applyParticleChance / builds.size)
	for _, build in builds do
		if Mathf.chance(scaledChance) then
			Time.run(Mathf.random(maxDelay), function()
				local half = f32(build.block.size * Vars.tilesize / 2)
				local px = f32(build.x + Mathf.range(half))
				Fx.regenSuppressSeek:at(px, f32(build.y + Mathf.range(half)), 0, color, source)
			end)
		end
	end
end

function Damage.dynamicExplosion(
	x: number,
	y: number,
	flammability: number,
	explosiveness: number,
	power: number,
	radius: number,
	damage: boolean,
	a: any,
	b: any,
	c: any?,
	d: number?
)
	local fire, ignoreTeam, explosionFx: any, baseShake = true, nil :: any, c, d
	if type(a) == "boolean" then
		fire, ignoreTeam = a, b
	else
		explosionFx, baseShake = a, b
	end
	if explosionFx == nil then
		explosionFx = Fx.dynamicExplosion
	end

	if damage then
		local i = 0
		while i < Mathf.clamp(f32(power / 700), 0, 8) do
			local length = 5 + Mathf.clampInt(Num.toInt(f32(Mathf.pow(power, f32(0.98)) / 500)), 1, 18)
			Time.run(f32(f32(i * f32(0.8)) + Mathf.random(4)), function()
				local amount = f32(3 + Mathf.pow(power, f32(0.35)))
				local angle = Mathf.random(360);
				((require :: any)("./Lightning")).create(
					Team.derelict,
					Pal.power,
					amount,
					x,
					y,
					angle,
					length + Mathf.rangeInt(2)
				)
			end)
			i += 1
		end

		if fire then
			i = 0
			while i < Mathf.clamp(f32(flammability / 4), 0, 30) do
				Time.run(f32(i / 2), function()
					local fireball = ((require :: any)("../content/Bullets")).fireball
					fireball:createNet(Team.derelict, x, y, Mathf.random(360), fireball.damage, 1, 1)
				end)
				i += 1
			end
		end

		local waves = if explosiveness <= 2 then 0 else Mathf.clampInt(Num.toInt(f32(explosiveness / 11)), 1, 25)
		local damagePerWave = f32(explosiveness / 2)

		for f = 0, waves - 1 do
			Time.run(f * 2, function()
				local shields = if ignoreTeam == nil then nil else indexer():getEnemy(ignoreTeam, BlockFlag.shield)
				if
					shields == nil
					or shields:isEmpty()
					or not shields:containsBoolf(function(s: any): boolean
						return s[ExplosionShield] == true and s:absorbExplosion(x, y, damagePerWave)
					end)
				then
					Damage.damage(
						ignoreTeam,
						x,
						y,
						f32(Mathf.clamp(f32(radius + explosiveness), 0, 50) * f32((f + 1) / waves)),
						damagePerWave,
						false
					)
				end

				local px = f32(x + Mathf.range(radius))
				Fx.blockExplosionSmoke:at(px, f32(y + Mathf.range(radius)))
			end)
		end
	end

	if explosiveness > 15 then
		Fx.shockwave:at(x, y)
	end

	if explosiveness > 30 then
		Fx.bigShockwave:at(x, y)
	end

	local shake = Num.min(f32(f32(explosiveness / 4) + (if baseShake == nil then 3 else baseShake)), 9)
	Effect.shake(shake, shake, x, y)
	explosionFx:at(x, y, f32(radius / 8))
end

function Damage.createIncend(x: number, y: number, range: number, amount: number)
	for _ = 1, amount do
		local cx = f32(x + Mathf.range(range))
		local cy = f32(y + Mathf.range(range))
		local tile = vars().world:tileWorld(cx, cy)
		if tile ~= nil then
			((require :: any)("./Fires")).create(tile)
		end
	end
end

function Damage.findAbsorber(team: any, x1: number, y1: number, x2: number, y2: number): any?
	tmpBuilding = nil

	local World, world = worldClass(), vars().world
	local toTile = World.toTile
	local found = World.raycast(toTile(x1), toTile(y1), toTile(x2), toTile(y2), function(x: number, y: number): boolean
		tmpBuilding = world:build(x, y)
		return tmpBuilding ~= nil and tmpBuilding.team ~= team and tmpBuilding.block.absorbLasers
	end)

	return if found then tmpBuilding else nil
end

function Damage.findLength(b: any, length: number, laser: boolean, pierceCap: number): number
	if pierceCap > 0 then
		length = Damage.findPierceLength(b, pierceCap, laser, length)
	elseif laser then
		length = Damage.findLaserLength(b, length)
	end

	return length
end

function Damage.findLaserLength(b: any, length: number): number
	vec:trnsExact(b:rotation(), length)

	furthest = nil

	local World, world = worldClass(), vars().world
	local found = World.raycast(
		b:tileX(),
		b:tileY(),
		World.toTile(f32(b.x + vec.x)),
		World.toTile(f32(b.y + vec.y)),
		function(x: number, y: number): boolean
			furthest = world:tile(x, y)
			return furthest ~= nil
				and furthest:team() ~= b.team
				and furthest.build ~= nil
				and furthest.build:absorbLasers()
		end
	)

	return if found and furthest ~= nil then Num.max(6, b:dst(furthest:worldx(), furthest:worldy())) else length
end

function Damage.findPierceLength(b: any, pierceCap: number, a: any, c: number?): number
	local laser, length = a, c :: number
	if c == nil then
		laser, length = b.type.laserAbsorb, a
	end
	vec:trnsExact(b:rotation(), length)
	rect:setPosition(b.x, b.y):setSize(vec.x, vec.y):normalize():grow(3)

	maxDst = math.huge

	distances:clear()

	if b.type.collidesGround and b.type.collidesTiles then
		local Vars, World = vars(), worldClass()
		local tilesize = Vars.tilesize
		World.raycast(
			b:tileX(),
			b:tileY(),
			World.toTile(f32(b.x + vec.x)),
			World.toTile(f32(b.y + vec.y)),
			function(x: number, y: number): boolean
				--add distance to list so it can be processed
				local build = Vars.world:build(x, y)

				if
					build ~= nil
					and build.team ~= b.team
					and build:collide(b)
					and b:checkUnderBuild(build, x * tilesize, y * tilesize)
				then
					distances:add(b:dst(build))

					if laser and build:absorbLasers() then
						maxDst = Num.min(maxDst, b:dst(build))
						return true
					end
				end

				return false
			end
		)
	end

	Units.nearbyEnemies(b.team, rect, function(u: any)
		u:hitbox(hitrect)

		if
			u:checkTarget(b.type.collidesAir, b.type.collidesGround)
			and u:hittable()
			and Intersector.intersectSegmentRectangle(b.x, b.y, f32(b.x + vec.x), f32(b.y + vec.y), hitrect)
		then
			distances:add(u:dst(b))
		end
	end)

	distances:sort()

	--return either the length when not enough things were pierced,
	--or the last pierced object if there were enough blockages
	return Num.min(
		if distances.size < pierceCap or pierceCap <= 0 then length else Num.max(6, distances:get(pierceCap - 1)),
		maxDst
	)
end

-- Collides a bullet with blocks in a laser, taking into account absorption blocks. Resulting length is stored in the
-- bullet's fdata.
function Damage.collideLaser(b: any, length: number, large: boolean, laser: boolean, pierceCap: number): number
	local resultLength = Damage.findPierceLength(b, pierceCap, laser, length)

	Damage.collideLine(b, b.team, b.x, b.y, b:rotation(), resultLength, large, laser, pierceCap)

	b.fdata = resultLength

	return resultLength
end

-- Damages entities in a line. Only enemies of the specified team are damaged. Without them, large is false, laser true
-- and pierceCap -1.
function Damage.collideLine(
	hitter: any,
	team: any,
	x: number,
	y: number,
	angle: number,
	length: number,
	isLarge: boolean?,
	isLaser: boolean?,
	pierce: number?
)
	local large, laser, pierceCap = isLarge == true, isLaser ~= false, if pierce == nil then -1 else pierce
	length = Damage.findLength(hitter, length, laser, pierceCap)
	hitter.fdata = length

	collidedBlocks:clear()
	vec:trnsExact(angle, length)

	if hitter.type.collidesGround and hitter.type.collidesTiles then
		local Vars = vars()
		local world, tilesize = Vars.world, Vars.tilesize
		seg1:set(x, y)
		seg2:set(seg1):add(vec)
		worldClass().raycastEachNoDiagonalWorld(x, y, seg2.x, seg2.y, function(cx: number, cy: number): boolean
			local tile = world:build(cx, cy)
			local collide = tile ~= nil
				and tile:collide(hitter)
				and hitter:checkUnderBuild(tile, cx * tilesize, cy * tilesize)
				and ((tile.team ~= team and tile:collide(hitter)) or hitter.type:testCollision(hitter, tile))
				and collidedBlocks:add(tile:pos())
			if collide then
				collided:add(collidePool:obtain():set(cx * tilesize, cy * tilesize, tile))

				for _, p in Geometry.d4Field do
					local other = world:tile(p.x + cx, p.y + cy)
					if
						other ~= nil
						and (large or Intersector.intersectSegmentRectangle(seg1, seg2, other:getBounds(Tmp.r1)))
					then
						local build = other.build
						if
							build ~= nil
							and hitter:checkUnderBuild(build, cx * tilesize, cy * tilesize)
							and collidedBlocks:add(build:pos())
						then
							collided:add(collidePool:obtain():set(p.x + cx * tilesize, (p.y + cy) * tilesize, build))
						end
					end
				end
			end
			return false
		end)
	end

	local expand = 3

	rect:setPosition(x, y):setSize(vec.x, vec.y):normalize():grow(expand * 2)
	local x2, y2 = f32(vec.x + x), f32(vec.y + y)

	Units.nearbyEnemies(team, rect, function(u: any)
		if u:checkTarget(hitter.type.collidesAir, hitter.type.collidesGround) and u:hittable() then
			u:hitbox(hitrect)

			local at = Geometry.raycastRect(x, y, x2, y2, hitrect:grow(expand * 2))

			if at ~= nil then
				collided:add(collidePool:obtain():set(at.x, at.y, u))
			end
		end
	end)

	local collideCount = 0
	collided:sortFloatf(function(c: any): number
		return hitter:dst2(c.x, c.y)
	end)
	collided:each(function(c: any)
		if hitter.damage > 0 and (pierceCap <= 0 or collideCount < pierceCap) then
			local target = c.target
			if is(target, "UnitComp") then
				target:collision(hitter, c.x, c.y)
				hitter:collision(target, c.x, c.y)
				collideCount += 1
			elseif is(target, "BuildingComp") then
				local health = target.health

				if target.team ~= team and target:collide(hitter) then
					target:collision(hitter)
					hitter.type:hit(hitter, c.x, c.y)
					collideCount += 1
				end

				--try to heal the tile
				if hitter.type:testCollision(hitter, target) then
					hitter.type:hitTile(hitter, target, c.x, c.y, health, false)
				end
			end
		end
	end)

	collidePool:freeAll(collided)
	collided:clear()
end

-- Damages entities on a point. Only enemies of the specified team are damaged.
function Damage.collidePoint(hitter: any, team: any, _effect: any, x: number, y: number)
	if hitter.type.collidesGround then
		local toTile = worldClass().toTile
		local build = vars().world:build(toTile(x), toTile(y))

		if build ~= nil and hitter.damage > 0 then
			local health = build.health

			if build.team ~= team and build:collide(hitter) then
				build:collision(hitter)
				hitter.type:hit(hitter, x, y)
			end

			--try to heal the tile
			if hitter.type:testCollision(hitter, build) then
				hitter.type:hitTile(hitter, build, x, y, health, false)
			end
		end
	end

	Units.nearbyEnemies(team, rect:setCentered(x, y, 1), function(u: any)
		if u:checkTarget(hitter.type.collidesAir, hitter.type.collidesGround) and u:hittable() then
			u:collision(hitter, x, y)
			hitter:collision(u, x, y)
		end
	end)
end

-- Casts forward in a line. Returns the first encountered object.
function Damage.linecast(hitter: any, x: number, y: number, angle: number, length: number): any?
	vec:trns(angle, length)

	tmpBuilding = nil

	if hitter.type.collidesGround then
		local world = vars().world
		worldClass().raycastEachWorld(x, y, f32(x + vec.x), f32(y + vec.y), function(cx: number, cy: number): boolean
			local tile = world:build(cx, cy)
			if tile ~= nil and tile.team ~= hitter.team then
				tmpBuilding = tile
				return true
			end
			return false
		end)
	end

	rect:setPosition(x, y):setSize(vec.x, vec.y)
	local x2, y2 = f32(vec.x + x), f32(vec.y + y)

	if rect.width < 0 then
		rect.x = f32(rect.x + rect.width)
		rect.width *= -1
	end

	if rect.height < 0 then
		rect.y = f32(rect.y + rect.height)
		rect.height *= -1
	end

	local expand = 3

	rect.y = f32(rect.y - expand)
	rect.x = f32(rect.x - expand)
	rect.width = f32(rect.width + expand * 2)
	rect.height = f32(rect.height + expand * 2)

	tmpUnit = nil

	Units.nearbyEnemies(hitter.team, rect, function(e: any)
		if
			(tmpUnit ~= nil and e:dst2(x, y) > tmpUnit:dst2(x, y))
			or not e:checkTarget(hitter.type.collidesAir, hitter.type.collidesGround)
			or not e:targetable(hitter.team)
		then
			return
		end

		e:hitbox(hitrect)
		local other = hitrect
		other.y = f32(other.y - expand)
		other.x = f32(other.x - expand)
		other.width = f32(other.width + expand * 2)
		other.height = f32(other.height + expand * 2)

		if Geometry.raycastRect(x, y, x2, y2, other) ~= nil then
			tmpUnit = e
		end
	end)

	if tmpBuilding ~= nil and tmpUnit ~= nil then
		if
			Mathf.dst2(x, y, tmpBuilding:getX(), tmpBuilding:getY())
			<= Mathf.dst2(x, y, tmpUnit:getX(), tmpUnit:getY())
		then
			return tmpBuilding
		end
	elseif tmpBuilding ~= nil then
		return tmpBuilding
	end

	return tmpUnit
end

-- The units in rect: a team's enemies, or everyone without a team.
local function eachInRect(team: any?, cons: Cons)
	if team ~= nil then
		Units.nearbyEnemies(team, rect, cons)
	else
		Units.nearby(rect, cons)
	end
end

-- Damages all entities in a square that are enemies of the team.
function Damage.damageUnits(
	team: any?,
	x: number,
	y: number,
	size: number,
	damage: number,
	predicate: Boolf,
	acceptor: Cons
)
	rect:setSize(f32(size * 2)):setCenter(x, y)
	eachInRect(team, function(entity: any)
		if not predicate(entity) or not entity:hittable() then
			return
		end

		entity:hitbox(hitrect)
		if not hitrect:overlaps(rect) then
			return
		end
		entity:damage(damage)
		acceptor(entity)
	end)
end

function Damage.status(
	team: any?,
	x: number,
	y: number,
	radius: number,
	effect: any,
	duration: number,
	air: boolean,
	ground: boolean,
	chanceOf: number?
)
	local chance = if chanceOf == nil then 1 else chanceOf
	rect:setSize(f32(radius * 2)):setCenter(x, y)
	eachInRect(team, function(entity: any)
		if
			entity.team == team
			or not entity:checkTarget(air, ground)
			or not entity:hittable()
			or not entity:within(x, y, radius)
		then
			return
		end

		if Mathf.chance(chance) then
			entity:apply(effect, duration)
		end
	end)
end

local function calculateDamage(dist: number, radius: number, damage: number): number
	local falloff = f32(0.4)
	local scaled = if radius <= f32(0.00001) then 1 else Mathf.lerp(f32(1 - f32(dist / radius)), 1, falloff)
	return f32(damage * scaled)
end

local function completeDamage(team: any?, x: number, y: number, radius: number, damage: number)
	local Vars = vars()
	local toTile = worldClass().toTile
	local trad = Num.toInt(f32(radius / Vars.tilesize))
	for dx = -trad, trad do
		for dy = -trad, trad do
			local tile = Vars.world:tile(toTile(x) + dx, toTile(y) + dy)
			if
				tile ~= nil
				and tile.build ~= nil
				and (team == nil or team ~= tile:team())
				and dx * dx + dy * dy <= trad * trad
			then
				tile.build:damageTeam(team, damage)
			end
		end
	end
end

local function damageArea(
	team: any?,
	x: number,
	y: number,
	radius: number,
	damage: number,
	complete: boolean,
	air: boolean,
	ground: boolean,
	scaled: boolean,
	source: any?,
	armorMult: number
)
	rect:setSize(f32(radius * 2)):setCenter(x, y)
	eachInRect(team, function(unit: any)
		if
			unit.team == team
			or not unit:checkTarget(air, ground)
			or not unit:hittable()
			or not unit:within(x, y, f32(radius + (if scaled then f32(unit.hitSize / 2) else 0)))
		then
			return
		end

		local dead = unit.dead

		local dist = unit:dst(x, y)
		local amount =
			calculateDamage(if scaled then Num.max(0, f32(dist - f32(unit.type.hitSize / 2))) else dist, radius, damage)
		if armorMult ~= 1 then
			unit:damageArmorMult(amount, armorMult)
		else
			unit:damage(amount)
		end

		if source ~= nil then
			Events.fire(bulletDamageEvent:set(unit, source))
			unit.controller:hit(source)

			if not dead and unit.dead then
				Events.fire((EventType :: any).UnitBulletDestroyEvent.new(unit, source))
			end
		end
		--TODO better velocity displacement
		local dst = vec:set(f32(unit.x - x), f32(unit.y - y)):len()
		unit.vel:add(vec:setLength(f32(f32((if radius > 0 then f32(1 - f32(dst / radius)) else 1) * 2) / unit:mass())))

		if complete and damage >= 9999999 and unit:isPlayer() then
			Events.fire(EventType.Trigger.exclusionDeath)
		end
	end)

	if ground then
		local dealt = f32(damage * (if source == nil then 1 else source.type.buildingDamageMultiplier))
		if not complete then
			local Vars, toTile = vars(), worldClass().toTile
			Damage.tileDamage(team, toTile(x), toTile(y), f32(radius / Vars.tilesize), dealt, source)
		else
			completeDamage(team, x, y, radius, dealt)
		end
	end
end

-- Damages all entities and blocks in a radius that are enemies of the team, or everything without one.
function Damage.damage(
	a: any,
	b: number,
	c: number,
	d: number,
	e: number?,
	f: boolean?,
	g: boolean?,
	h: boolean?,
	scaled: boolean?,
	source: any?,
	armorMult: number?
)
	if e == nil then
		damageArea(nil, a, b, c, d, false, true, true, false, nil, 1)
	elseif g ~= nil and h == nil then
		damageArea(a, b, c, d, e, false, f == true, g, false, nil, 1)
	else
		damageArea(
			a,
			b,
			c,
			d,
			e,
			f == true,
			g ~= false,
			h ~= false,
			scaled == true,
			source,
			if armorMult == nil then 1 else armorMult
		)
	end
end

function Damage.tileDamage(team: any?, tx: number, ty: number, baseRadius: number, damage: number, source: any?)
	Time.run(0, function()
		local world = vars().world
		local x = Mathf.clampInt(tx, -100, world:width() + 100)
		local y = Mathf.clampInt(ty, -100, world:height() + 100)

		local inside = world:build(x, y)
		--spawned inside a multiblock. this means that damage needs to be dealt directly.
		--why? because otherwise the building would absorb everything in one cell, which means much less damage than a
		--nearby explosion. this needs to be compensated
		if inside ~= nil and inside.team ~= team and inside.block.size > 1 and inside.health > damage then
			--deal the damage of an entire side, to be equivalent with maximum 'standard' damage
			local d = f32(damage * Num.min(inside.block.size, f32(baseRadius * f32(0.4))))
			if source ~= nil then
				inside:damageBullet(source, team, d)
			else
				inside:damageTeam(team, d)
			end
			--no need to continue with the explosion
			return
		end

		--cap radius to prevent lag
		local radius = Num.min(baseRadius, 100)
		local rad2 = f32(radius * radius)
		local rays = Mathf.ceil(f32(f32(radius * 2) * Mathf.pi))
		local spacing = math.pi * 2 / rays
		damages:clear()

		--raycast from each angle
		for i = 0, rays do
			local dealt = 0
			local startX = x
			local startY = y
			local endX = x + Num.toInt(math.cos(spacing * i) * radius)
			local endY = y + Num.toInt(math.sin(spacing * i) * radius)

			local xDist = math.abs(endX - startX)
			local yDist = -math.abs(endY - startY)
			local xStep = if startX < endX then 1 else -1
			local yStep = if startY < endY then 1 else -1
			local err = xDist + yDist

			while startX ~= endX or startY ~= endY do
				local build = world:build(startX, startY)
				if build ~= nil and build.team ~= team then
					--damage dealt at circle edge
					local edgeScale = f32(0.6)
					local mult =
						f32(f32(f32(1 - f32(Mathf.dst2(startX, startY, x, y) / rad2)) + edgeScale) / f32(1 + edgeScale))
					local next = f32(f32(damage * mult) - dealt)
					--register damage dealt
					local p = Point2.pack(startX, startY)
					damages:put(p, Num.max(damages:get(p), next))
					--register as hit
					dealt = f32(dealt + build.health)

					if f32(next - dealt) <= 0 then
						break
					end
				end

				if 2 * err - yDist > xDist - 2 * err then
					err += yDist
					startX += xStep
				else
					err += xDist
					startY += yStep
				end
			end
		end

		--apply damage
		for _, e in damages do
			local cx, cy = Point2.x(e.key), Point2.y(e.key)
			local build = world:build(cx, cy)
			if build ~= nil then
				if source ~= nil then
					build:damageBullet(source, team, e.value)
				else
					build:damageTeam(team, e.value)
				end
			end
		end
	end)
end

-- Returns resulting armor calculated based off of damage.
function Damage.applyArmor(damage: number, armor: number): number
	return Num.max(f32(damage - armor), f32(vars().minArmorDamage * damage))
end

return Damage
