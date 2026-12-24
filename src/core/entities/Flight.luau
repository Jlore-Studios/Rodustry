--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Groups.bullet:update() for all bullets at once. In Java each bullet goes through BulletComp.update, five methods of its type's
-- (BulletType.update), a raycast over the tiles it crossed and TimedComp.update. Nearly all of them have a type that neither
-- seeks, weaves nor trails, and fly over tiles without a building, so all that comes of it is a new place and a new age. This loop
-- works those out in place, with the same roundings, and leaves everything else to the method that Java has for it:
--
--   - a type's update runs if one of its fields has it do anything, or if it is a kind with an update of its own. That one calls
--     BulletType.update, which returns at once if the fields have it do nothing (`idles`);
--   - tileRaycast runs if a tile on the way has a building that isn't simply passed over (`open`), or if the type looks at floors;
--   - TimedComp.update runs at a bullet's end, and a bullet that can stick to something has all of Java's update.
--
-- What a type does is asked once in each pass, and nothing of it is kept after that, since a content patch may change it.
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local TimedComp: any = require("./comp/TimedComp")
local lazy = require("../java/lazy")

local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)
local worldClass = lazy(function(): any
	return (require :: any)("../core/World")
end)
local bulletTypeClass = lazy(function(): any
	return (require :: any)("./bullet/BulletType")
end)
local bulletClass = lazy(function(): any
	return (require :: any)("./Bullet")
end)

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local Flight = {}

-- Vars.tilesize
local tilesize = 8

-- What a type's bullets look for on their way: nothing, buildings, or floors too. Or that they have Java's update.
local NOTHING, BUILDINGS, FLOORS, USUAL = 0, 1, 2, 3
-- By type, for one pass: that, whether BulletType.update does nothing for its bullets, and whether that is all of its update.
local looks: { [any]: number } = {}
local idles: { [any]: boolean } = {}
local quiets: { [any]: boolean } = {}
Flight.idles = idles

-- World.toTile
local function tileOf(coord: number): number
	-- an eighth of a float is one
	local whole = math.floor(coord / tilesize + 0.5)
	-- toTile, but for what no map reaches
	return if whole > -2147483648 and whole < 2147483647 then whole else worldClass().toTile(coord)
end

-- Whether BulletType.update changes nothing for this type, whatever its bullet.
local function idle(type_: any): boolean
	local BulletType = bulletTypeClass()
	-- updateTrail
	return type_.updateTrail == BulletType.updateTrail
		and (vars().headless or not (type_.trailLength > 0))
		-- updateHoming
		and type_.updateHoming == BulletType.updateHoming
		and not (type_.homingPower > f32(0.0001))
		and not (type_.followAimSpeed > 0)
		-- updateWeaving
		and type_.updateWeaving == BulletType.updateWeaving
		and type_.weaveMag == 0
		and type_.rotateSpeed == 0
		and not type_.circleShooter
		-- updateTrailEffects
		and type_.updateTrailEffects == BulletType.updateTrailEffects
		and not (type_.trailChance > 0)
		and not (type_.trailInterval > 0)
		-- updateBulletInterval
		and type_.updateBulletInterval == BulletType.updateBulletInterval
		and type_.intervalBullet == nil
end

local function look(type_: any): number
	if type_.sticky then
		return USUAL
	elseif not (type_.collidesTiles and type_.collides and type_.collidesGround) then
		return NOTHING
	end
	return if type_.collideFloor or type_.collideTerrain then FLOORS else BUILDINGS
end

-- Whether no tile from one to another, as BulletComp.tileRaycast goes, has a building that the ray would do anything about. `team` is
-- one whose buildings are passed over, if there is one.
local function open(tiles: any, x: number, y: number, x2: number, y2: number, team: any): boolean
	local array, width, height = tiles.array, tiles.width, tiles.height
	local dx, sx = math.abs(x2 - x), if x < x2 then 1 else -1
	local dy, sy = math.abs(y2 - y), if y < y2 then 1 else -1
	local err = dx - dy
	while x >= 0 and y >= 0 and x < width and y < height do
		local tile = array[y * width + x + 1]
		local build = if tile ~= nil then tile.build else nil
		if build ~= nil and build.team ~= team then
			return false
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
	return true
end

local function forget()
	table.clear(looks)
	table.clear(idles)
	table.clear(quiets)
end

-- Groups.bullet's `fly`: EntityGroup.update calls it in place of its own loop. An entity whose update isn't Bullet's has that.
function Flight.update(group: any)
	local usual = bulletClass().update
	local world = vars().world
	local array = group.array
	local delta = Time.delta
	forget()
	group.indexField = 0
	while group.indexField < array.size do
		local entity = array.items[group.indexField + 1]
		local type_ = entity.type
		local way = looks[type_]
		if way == nil then
			way = look(type_)
			looks[type_], idles[type_] = way, idle(type_)
			quiets[type_] = idles[type_] and type_.update == bulletTypeClass().update
		end
		if way == USUAL or entity.stickyTarget ~= nil or entity.update ~= usual then
			entity:update()
			group.indexField += 1
			continue
		end

		-- BulletComp.update
		if not entity.justSpawned then
			local vel = entity.vel
			entity.x = f32(entity.x + f32(vel.x * delta))
			entity.y = f32(entity.y + f32(vel.y * delta))
			-- without a drag it keeps its speed to the bit
			if type_.drag ~= 0 then
				vel:scl(Num.max(f32(1 - f32(type_.drag * delta)), 0))
			end
		else
			entity.justSpawned = false
		end
		if entity.mover ~= nil then
			entity.mover(entity)
		end
		if type_.accel ~= 0 then
			entity.vel:setLength(f32(entity.vel:len() + f32(type_.accel * delta)))
		end
		if not quiets[type_] then
			type_:update(entity)
		end
		if way ~= NOTHING then
			local fromX, fromY = tileOf(entity.lastX), tileOf(entity.lastY)
			local toX, toY = tileOf(entity.x), tileOf(entity.y)
			-- a type that heals its own meets their buildings, too
			local passed = if type_.collidesTeam then nil else entity.team
			if way == FLOORS or not open(world.tiles, fromX, fromY, toX, toY, passed) then
				entity:tileRaycast(fromX, fromY, toX, toY)
			end
		end
		if type_.removeAfterPierce and type_.pierceCap ~= -1 and entity.collided.size >= type_.pierceCap then
			entity.hit = true
			entity:remove()
		end
		if entity.keepAlive then
			entity.time = f32(entity.time - delta)
			entity.keepAlive = false
		end

		-- TimedComp.update
		local age = f32(entity.time + delta)
		if age < entity.lifetime then
			entity.time = age
		else
			TimedComp.update(entity)
		end
		group.indexField += 1
	end
	forget()
end

return Flight
