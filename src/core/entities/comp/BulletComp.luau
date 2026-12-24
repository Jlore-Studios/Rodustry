--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BulletComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- A bullet: it flies, meets units through the group's collisions and buildings through a raycast over the tiles it
-- crossed, and asks its type what to do. rotation() and rotation(angle) are one method, and the private field they share
-- their name with is rotationField.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local DamageComp = require("./DamageComp")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawComp = require("./DrawComp")
local Drawf = require("../../graphics/Drawf")
local EntityCollisions: any = require("../EntityCollisions")
local EntityProcess = require("../EntityProcess")
local Geometry = require("../../arc/math/geom/Geometry")
local Groups = require("../../gen/Groups")
local HitboxComp = require("./HitboxComp")
local IntSeq = require("../../arc/struct/IntSeq")
local LAccess = require("../../logic/LAccess")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local OwnerComp = require("./OwnerComp")
local PosComp = require("./PosComp")
local ShielderComp = require("./ShielderComp")
local Team = require("../../game/Team")
local TeamComp = require("./TeamComp")
local Time = require("../../arc/util/Time")
local TimedComp = require("./TimedComp")
local TimerComp = require("./TimerComp")
local Tmp = require("../../arc/util/Tmp")
local Vec2 = require("../../arc/math/geom/Vec2")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local is = EntityProcess.is

local BulletComp = {}

export type Fields = {
	collided: any,
	type: any,
	vel: any,
	data: any,
	fdata: number,
	rotationField: number,
	keepAlive: boolean,
	justSpawned: boolean,
	shooter: any,
	aimTile: any,
	aimX: number,
	aimY: number,
	originX: number,
	originY: number,
	buildingDamageMultiplier: number,
	mover: any,
	absorbed: boolean,
	hit: boolean,
	trail: any,
	frags: number,
	stickyTarget: any,
	stickyX: number,
	stickyY: number,
	stickyRotation: number,
	stickyRotationOffset: number,
}

BulletComp.fields = {
	fdata = 0,
	rotationField = 0,
	-- setting this variable to true prevents lifetime from decreasing for a frame.
	keepAlive = false,
	justSpawned = true,
	aimX = 0,
	aimY = 0,
	originX = 0,
	originY = 0,
	buildingDamageMultiplier = 0,
	absorbed = false,
	hit = false,
	frags = 0,
	stickyX = 0,
	stickyY = 0,
	stickyRotation = 0,
	stickyRotationOffset = 0,
}

BulletComp.component = {
	name = "BulletComp",
	base = true,
	depends = {
		TimedComp,
		DamageComp,
		HitboxComp,
		TeamComp,
		PosComp,
		DrawComp,
		ShielderComp,
		OwnerComp,
		TimerComp,
	} :: { any },
	-- Unlike the owner, the shooter is the original entity that created this bullet. For a second-stage missile, the
	-- shooter would be the turret, but the owner would be the last missile stage.
	nulls = { "type", "data", "shooter", "aimTile", "mover", "trail", "stickyTarget" },
	fresh = {
		{
			name = "collided",
			make = function(): any
				return IntSeq.new(6)
			end,
		},
		{
			name = "vel",
			make = function(): any
				return Vec2.new()
			end,
		},
	},
	replace = { isLocal = true, clipSize = true, collides = true },
	priority = { collision = 100 },
}

-- Vars and World need the content, which needs this module's users, so they are required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	return varsModule
end

local worldClassModule: any = nil
local function worldClass(): any
	if worldClassModule == nil then
		worldClassModule = (require :: any)("../../core/World")
	end
	return worldClassModule
end

local blocksModule: any = nil
local function blocks(): any
	if blocksModule == nil then
		blocksModule = (require :: any)("../../content/Blocks")
	end
	return blocksModule
end

local staticWallModule: any = nil
local function staticWall(): any
	if staticWallModule == nil then
		staticWallModule = (require :: any)("../../world/blocks/environment/StaticWall")
	end
	return staticWallModule
end

-- Vars.tilesize
local tilesize = 8

-- World.toTile
local function tileOf(coord: number): number
	local whole = math.floor(f32(coord / tilesize) + 0.5)
	-- toTile, but for what no map reaches
	return if whole > -2147483648 and whole < 2147483647 then whole else worldClass().toTile(coord)
end

-- Rotc, which a building isn't.
local function rotationOf(x: any): number?
	return if is(x, "RotComp") then x.rotation else nil
end

function BulletComp.getCollisions(entity: any, consumer: (any) -> ())
	local data = vars().state.teams.present
	local team = entity.team
	local i = 0
	while i < data.size do
		local other = data.items[i + 1]
		if other.team ~= team then
			-- tree() makes the tree on its first call
			local tree = other.unitTree or other:tree()
			-- one with no units gives nobody
			if tree.totalObjects > 0 then
				consumer(tree)
			end
		end
		i += 1
	end
end
EntityCollisions.asksTeams = BulletComp.getCollisions

--bullets always considered local
function BulletComp.isLocal(_entity: any): boolean
	return true
end

function BulletComp.add(entity: any)
	entity.type:init(entity)
end

function BulletComp.remove(entity: any)
	if Groups.isClearing then
		return
	end

	--'despawned' only counts when the bullet is killed externally or reaches the end of life
	if not entity.hit then
		entity.type:despawned(entity)
	end
	entity.type:onRemoved(entity)
	entity.collided:clear()
end

function BulletComp.damageMultiplier(entity: any): number
	return entity.type:damageMultiplier(entity)
end

function BulletComp.absorb(entity: any)
	entity.absorbed = true
	entity:remove()
end

function BulletComp.hasCollided(entity: any, id: number): boolean
	return entity.collided.size ~= 0 and entity.collided:contains(id)
end

function BulletComp.clipSize(entity: any): number
	return entity.type.drawSize
end

function BulletComp.collides(entity: any, other: any): boolean
	local type_ = entity.type
	return type_.collides
		and (is(other, "TeamComp") and other.team ~= entity.team)
		and not (is(other, "UnitComp") and not other:checkTarget(type_.collidesAir, type_.collidesGround))
		and not (type_.pierce and entity:hasCollided(other.id))
		and entity.stickyTarget == nil --prevent multiple collisions
end

function BulletComp.collision(entity: any, other: any, x: number, y: number)
	local type_ = entity.type
	if type_.sticky then
		if entity.stickyTarget == nil then
			--tunnel into the target a bit for better visuals
			entity.x = f32(x + entity.vel.x)
			entity.y = f32(y + entity.vel.y)
			entity:stickTo(other)
		end
	else
		type_:hit(entity, x, y)

		--must be last.
		if not type_.pierce then
			entity.hit = true
			entity:remove()
		else
			entity.collided:add(other.id)
		end

		type_:hitEntity(entity, other, if is(other, "HealthComp") then other.health else 0)
	end
end

function BulletComp.stickTo(entity: any, other: any)
	entity.lifetime = f32(entity.lifetime + entity.type.stickyExtraLifetime)
	--sticky bullets don't actually hit anything.
	entity.stickyX = f32(entity.x - other.x)
	entity.stickyY = f32(entity.y - other.y)
	entity.stickyTarget = other
	entity.stickyRotationOffset = entity.rotationField
	entity.stickyRotation = rotationOf(other) or 0
end

function BulletComp.update(entity: any)
	local type_ = entity.type
	--for one frame, bullets do not move - this is because bullet.update() is called immediately after the weapon updates
	--if the bullet moved immediately, it would spawn visually offset from the weapon at low FPS values
	if not entity.justSpawned then
		local vel = entity.vel
		entity.x = f32(entity.x + f32(vel.x * Time.delta))
		entity.y = f32(entity.y + f32(vel.y * Time.delta))
		vel:scl(Num.max(f32(1 - f32(type_.drag * Time.delta)), 0))
	end
	entity.justSpawned = false

	if entity.mover ~= nil then
		entity.mover(entity)
	end

	if type_.accel ~= 0 then
		entity.vel:setLength(f32(entity.vel:len() + f32(type_.accel * Time.delta)))
	end

	type_:update(entity)

	local target = entity.stickyTarget
	if target ~= nil then
		--only stick to things that still exist in the world
		if is(target, "HealthComp") and target:isValid() then
			local rotation = rotationOf(target)
			local rotate = if rotation ~= nil then f32(rotation - entity.stickyRotation) else 0
			entity:set(Tmp.v1:set(entity.stickyX, entity.stickyY):rotate(rotate):add(target))
			entity.rotationField = f32(rotate + entity.stickyRotationOffset)
			entity.vel:setAngle(entity.rotationField)
		end
	elseif type_.collidesTiles and type_.collides and type_.collidesGround then
		entity:tileRaycast(tileOf(entity.lastX), tileOf(entity.lastY), tileOf(entity.x), tileOf(entity.y))
	end

	if type_.removeAfterPierce and type_.pierceCap ~= -1 and entity.collided.size >= type_.pierceCap then
		entity.hit = true
		entity:remove()
	end

	if entity.keepAlive then
		entity.time = f32(entity.time - Time.delta)
		entity.keepAlive = false
	end
end

function BulletComp.moveRelative(entity: any, x: number, y: number)
	local rot = entity:rotation()
	local dx, dy = f32(x * Time.delta), f32(y * Time.delta)
	entity.x = f32(entity.x + Angles.trnsx(rot, dx, dy))
	entity.y = f32(entity.y + Angles.trnsy(rot, dx, dy))
end

function BulletComp.turn(entity: any, x: number, y: number)
	local ang = entity.vel:angle()
	local dx, dy = f32(x * Time.delta), f32(y * Time.delta)
	entity.vel:add(Angles.trnsx(ang, dx, dy), Angles.trnsy(ang, dx, dy)):limit(entity.type.speed)
end

function BulletComp.checkUnderBuild(entity: any, build: any, x: number, y: number): boolean
	local aimTile = entity.aimTile
	return not build.block.underBullets
		--direct hit on correct tile
		or (aimTile ~= nil and aimTile.build == build)
		--bullet type allows hitting under bullets
		or entity.type.hitUnder
		--same team has no 'under build' mechanics
		or build.team == entity.team
		--a piercing bullet overshot the aim tile, it's fine to hit things now
		or (entity.type.pierce and aimTile ~= nil and Mathf.dst(x, y, entity.originX, entity.originY) > f32(
			aimTile:dst(entity.originX, entity.originY) + 2
		))
		--there was nothing to aim at
		or (entity.aimX == -1 and entity.aimY == -1)
end

--copy-paste of World#raycastEach, inlined for lambda capture performance.
function BulletComp.tileRaycast(entity: any, x1: number, y1: number, x2: number, y2: number)
	local type_ = entity.type
	local world = vars().world
	local x, dx, sx = x1, math.abs(x2 - x1), if x1 < x2 then 1 else -1
	local y, dy, sy = y1, math.abs(y2 - y1), if y1 < y2 then 1 else -1
	local err = dx - dy
	local ww, wh = world:width(), world:height()
	local floors = type_.collideFloor or type_.collideTerrain

	while x >= 0 and y >= 0 and x < ww and y < wh do
		-- world.build(x, y), without its calls: a bullet asks one or two tiles in every tick
		local tiles = world.tiles
		local tile = tiles.array[y * tiles.width + x + 1]
		local build = if tile ~= nil then tile.build else nil
		local wx, wy = x * tilesize, y * tilesize

		if floors then
			if
				type_.collideFloor and (tile == nil or tile:floor():hasSurface() or tile:block() ~= blocks().air)
				or type_.collideTerrain and tile ~= nil and staticWall().instanceOf(tile:block())
			then
				entity:remove()
				entity.hit = true
				return
			end
		end

		if
			build ~= nil
			and entity:isAdded()
			and entity:checkUnderBuild(build, wx, wy)
			and build:collide(entity)
			and type_:testCollision(entity, build)
			and not build.dead
			and (type_.collidesTeam or build.team ~= entity.team)
			and not (type_.pierceBuilding and entity:hasCollided(build.id))
		then
			if type_.sticky then
				if build.team ~= entity.team then
					--stick to edge of block
					local hit = Geometry.raycastRect(
						entity.lastX,
						entity.lastY,
						x,
						y,
						Tmp.r1:setCentered(wx, wy, tilesize, tilesize)
					)
					if hit ~= nil then
						entity.x = hit.x
						entity.y = hit.y
					end

					entity:stickTo(build)

					return
				end
			else
				local remove, doRemove = false, false
				local health = build.health

				if build.team ~= entity.team then
					remove = build:collision(entity)
				end

				if remove or type_.collidesTeam then
					if
						Mathf.dst2(entity.lastX, entity.lastY, wx, wy)
						< Mathf.dst2(entity.lastX, entity.lastY, entity.x, entity.y)
					then
						entity.x = wx
						entity.y = wy
					end

					if not type_.pierceBuilding then
						entity.hit = true
						doRemove = true
					else
						entity.collided:add(build.id)
					end
				end

				type_:hitTile(entity, build, wx, wy, health, true)
				if doRemove then
					entity:remove()
				end

				if type_.laserBullet and build:absorbLasers() then
					entity.hit = true
					entity:remove()
					return
				end

				--stop raycasting when building is hit
				if type_.pierceBuilding then
					return
				end
			end
		end

		if x == x2 and y == y2 then
			break
		end

		local e2 = 2 * err
		if e2 > -dy then
			err -= dy
			x += sx
		end

		if e2 < dx then
			err += dx
			y += sy
		end
	end
end

function BulletComp.draw(entity: any)
	local type_ = entity.type
	Draw.z(type_.layer)

	if type_.underwater then
		Drawf.underwater(function()
			type_:draw(entity)
		end)
	else
		type_:draw(entity)
	end
	type_:drawLight(entity)

	Draw.reset()
end

function BulletComp.initVel(entity: any, angle: number, amount: number)
	entity.vel:trns(angle, amount)
	entity.rotationField = angle
end

-- The bullet's rotation in degrees. With an angle, sets it.
function BulletComp.rotation(entity: any, angle: number?): number
	if angle ~= nil then
		entity.rotationField = angle
		entity.vel:setAngle(angle)
		return angle
	end
	return if entity.vel:isZero(f32(0.001)) then entity.rotationField else entity.vel:angle()
end

function BulletComp.sense(entity: any, sensor: any): number
	local World = worldClass()
	local tilesize = vars().tilesize
	if sensor == LAccess.rotation then
		return entity.rotationField
	elseif sensor == LAccess.health then
		return entity.damage
	elseif sensor == LAccess.maxHealth then
		return entity.type.damage
	elseif sensor == LAccess.x then
		return World.conv(entity.x)
	elseif sensor == LAccess.y then
		return World.conv(entity.y)
	elseif sensor == LAccess.velocityX then
		return f32(f32(entity.vel.x * 60) / tilesize)
	elseif sensor == LAccess.velocityY then
		return f32(f32(entity.vel.y * 60) / tilesize)
	elseif sensor == LAccess.dead then
		return if not entity:isAdded() then 1 else 0
	elseif sensor == LAccess.team then
		return entity.team.id
	elseif sensor == LAccess.range then
		return entity.type.range
	elseif sensor == LAccess.shootX then
		return World.conv(entity.aimX)
	elseif sensor == LAccess.shootY then
		return World.conv(entity.aimY)
	elseif sensor == LAccess.speed then
		return f32(f32(entity.type.speed * 60) / tilesize)
	elseif sensor == LAccess.size then
		return f32(entity.type.hitSize / tilesize)
	elseif sensor == LAccess.color then
		local color = entity.team.color
		return Color.toDoubleBits(color.r, color.g, color.b, 1)
	elseif sensor == LAccess.bulletLifetime then
		return entity.lifetime
	elseif sensor == LAccess.bulletTime then
		return entity.time
	end
	return 0 / 0
end

function BulletComp.setProp(entity: any, prop: any, value: number)
	local World = worldClass()
	local tilesize = vars().tilesize
	if prop == LAccess.health then
		entity.damage = f32(value)
	elseif prop == LAccess.x then
		entity.x = World.unconv(f32(value))
	elseif prop == LAccess.y then
		entity.y = World.unconv(f32(value))
	elseif prop == LAccess.velocityX then
		entity.vel.x = f32(value * tilesize / 60)
	elseif prop == LAccess.velocityY then
		entity.vel.y = f32(value * tilesize / 60)
	elseif prop == LAccess.rotation then
		entity.rotationField = f32(value)
	elseif prop == LAccess.team then
		entity.team = Team.get(Num.toInt(value))
	elseif prop == LAccess.speed then
		entity.vel:setLength(f32(f32(value) * 8))
	elseif prop == LAccess.bulletLifetime then
		entity.lifetime = f32(value)
	elseif prop == LAccess.bulletTime then
		entity.time = f32(value)
	end
end

function BulletComp.setPropContent(_entity: any, _content: any, _value: number) end

function BulletComp.setPropObject(entity: any, prop: any, value: any)
	if prop == LAccess.team and getmetatable(value) == Team then
		entity.team = value
	end
end

return BulletComp
