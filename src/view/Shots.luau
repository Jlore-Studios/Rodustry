--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's bullets and effects, updated when it can be seen: Logic.updateBullets, updateEffects and updateAll on a client that is
-- in a server's game. The server decides what a bullet hits and what that does. What the client's own bullets do is for the eye
-- and the ear.
--
-- The world is drawn in every other frame, and what moves glides in the frames between. So in such a frame a bullet goes on as in
-- every frame, by the same sums, and has nothing else: its age, its trail, what it seeks and what it hits come in the next one, with
-- a Time.delta that is that of both and the whole way since its last update to look along. That is what upstream does with fewer
-- frames a second. A bullet's end isn't put off: it has its last frames as in upstream. One that is far from the view has its update
-- once in SPAN ticks, or as it comes near.
--
-- Always updated, as upstream does it:
--
--   - one that was made just now, sticks to something or has a mover;
--   - one that speeds up, weaves, turns or circles, since its way comes from many small steps;
--   - one that goes on through walls, which set it back to where they are;
--   - all bullets of a server, or of a world of one's own.
--
-- With a crowd in view most bullets go another way, roughly (src/view/CrowdShots).
--
-- An effect has nothing but its age, and its place if it goes with something. So it ages when the world is drawn, for both frames.
-- Fires and puddles do the same.
local ChildComp = require("../core/entities/comp/ChildComp") :: any
local Core = require("../core/arc/Core") :: any
local CrowdShots = require("./CrowdShots")
local CrowdUnits = require("./CrowdUnits")
local Fire = require("../core/entities/Fire") :: any
local Groups = require("../core/gen/Groups") :: any
local Puddle = require("../core/entities/Puddle") :: any
local Rect = require("../core/arc/math/geom/Rect") :: any
local Sounds = require("../core/gen/Sounds") :: any
local Time = require("../core/arc/util/Time") :: any
local Vars = require("../core/Vars") :: any

local Shots = {}

-- How long, in ticks, a far bullet goes without.
Shots.SPAN = 12
-- How far outside the view a bullet is still near, in world units: a fast one takes some ten ticks for it.
Shots.MARGIN = 80
-- For how many ticks a puddle goes without in a crowd.
Shots.PUDDLE = 12
-- Whether only the units where the bullets are get looked at, and tell whom one meets (UnitSquares.begin). It can change while the game runs.
Shots.boxed = true

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

-- How loud a fire is in FireComp.update.
local FIRE_VOLUME = f32(0.07)

local view = Rect.new()
-- The bullets that had their update in this frame, which may hit someone now. None stays here after it.
local updated: { any } = {}
-- What EntityCollisions.collideEntityGroup asks of a group.
local hitting = {
	each = function(_: any, hit: (any) -> ())
		-- What a hit makes may hit someone after its own update, in the next frame.
		for i = 1, #updated do
			local bullet = updated[i]
			if bullet:isAdded() then
				hit(bullet)
			end
		end
	end,
}

-- In a crowd, those that had their update in this frame, and may fly roughly after it. None stays here either.
local checked: { any } = {}

local function meetings()
	local group = Groups.unit
	local own = if Vars.player ~= nil then Vars.player.unit else nil
	-- What a hit makes is new, and comes in the next frame.
	for i = 1, #checked do
		local bullet = checked[i]
		local whom, again = bullet.meets, false
		if whom ~= nil then
			bullet.meets, again = nil, true
			if bullet:isAdded() and whom:isAdded() then
				-- It may have passed that one since it was planned.
				bullet.lastX, bullet.lastY = bullet.fromX, bullet.fromY
				Vars.collisions:meet(bullet, whom)
			end
		end
		if bullet:isAdded() then
			CrowdShots.plan(bullet, group, own, again)
		end
	end
	CrowdShots.finish(true)
	table.clear(checked)
end

-- Logic.updateBullets: Groups.bullet:update() and collide(). waits: whether this frame doesn't draw the world. No bullet in view
-- waits twice in a row.
function Shots.updateBullets(waits: boolean?)
	local bullets = Groups.bullet
	if not Vars.net:client() then
		bullets:update()
		bullets:collide()
		return
	end
	if bullets.array.size == 0 then
		CrowdShots.finish()
		return
	end
	local SPAN, MARGIN = Shots.SPAN, Shots.MARGIN
	Core.camera:bounds(view)
	local left, bottom = view.x - MARGIN, view.y - MARGIN
	local right, top = view.x + view.width + MARGIN, view.y + view.height + MARGIN
	local delta = Time.delta
	table.clear(updated)
	local crowd = CrowdShots.on and CrowdUnits.much() ~= nil
	if crowd then
		CrowdShots.begin(delta)
		table.clear(checked)
	else
		CrowdShots.finish()
	end
	bullets:update(function(bullet: any): boolean
		if bullet.planned == bullet.id then
			if crowd and CrowdShots.fly(bullet, delta) then
				return false
			end
			-- Its age goes on with its update.
			bullet.time -= bullet.owes
			bullet.planned = nil
			if crowd then
				local vel, slows, all = bullet.vel, bullet.slows, bullet.owes + delta
				bullet.x, bullet.y = f32(bullet.x + vel.x * delta), f32(bullet.y + vel.y * delta)
				if slows ~= 0 then
					vel:scl(math.max(1 - slows * delta, 0))
				end
				-- Up to here the way was free of buildings as it was planned, so BulletComp.tileRaycast has the end of it.
				local back = CrowdShots.lately(vel.x, vel.y, delta)
				if back < all then
					bullet.lastX, bullet.lastY = f32(bullet.x - vel.x * back), f32(bullet.y - vel.y * back)
				else
					bullet.lastX, bullet.lastY = bullet.fromX, bullet.fromY
				end
				bullet.justSpawned, bullet.owes = true, 0
				Time.delta = all
				table.insert(checked, bullet)
				return true
			end
		end
		Time.delta = delta
		local kind = bullet.type
		if crowd and bullet.justSpawned then
			bullet.owes, bullet.meets = 0, nil
			table.insert(checked, bullet)
			return true
		end
		if
			-- From the pool it may still owe what its last life did.
			bullet.justSpawned
			or bullet.mover ~= nil
			or bullet.stickyTarget ~= nil
			or kind.accel ~= 0
			or kind.weaveMag ~= 0
			or kind.rotateSpeed ~= 0
			or kind.circleShooter
			or kind.pierceBuilding and kind.speed > 0
		then
			bullet.owes = 0
			table.insert(updated, bullet)
			return true
		end

		local owes = bullet.owes or 0
		local x, y, vel = bullet.x, bullet.y, bullet.vel
		if owes == 0 then
			bullet.fromX, bullet.fromY = x, y
		end
		-- BulletComp.update's first lines. A beam stays where its weapon puts it.
		local moves = vel.x ~= 0 or vel.y ~= 0
		if moves then
			x, y = f32(x + f32(vel.x * delta)), f32(y + f32(vel.y * delta))
			bullet.x, bullet.y = x, y
			if kind.drag ~= 0 then
				vel:scl(math.max(f32(1 - f32(kind.drag * delta)), 0))
			end
		end

		local all = owes + delta
		-- One that may end in the next frame could still hit someone in this one.
		if bullet.time + all + 2 * delta < bullet.lifetime then
			local half = kind.drawSize / 2
			local inView = x + half > left and x - half < right and y + half > bottom and y - half < top
			if if inView then waits and owes == 0 else all < SPAN then
				bullet.owes = all
				return false
			end
		end

		if moves and owes ~= 0 then
			bullet.lastX, bullet.lastY = bullet.fromX, bullet.fromY
		end
		-- It has moved.
		bullet.justSpawned = true
		bullet.owes = 0
		Time.delta = all
		table.insert(updated, bullet)
		return true
	end)
	Time.delta = delta
	if crowd then
		meetings()
	end
	if not Shots.boxed then
		Vars.collisions:collideEntityGroup(hitting, true)
	elseif #updated > 0 then
		-- The way that each made, and a little more.
		local west, south, east, north = math.huge, math.huge, -math.huge, -math.huge
		for _, bullet in updated do
			local x, y, lastX, lastY, far = bullet.x, bullet.y, bullet.lastX, bullet.lastY, bullet.hitSize / 2 + 2
			west, east = math.min(west, x - far, lastX - far), math.max(east, x + far, lastX + far)
			south, north = math.min(south, y - far, lastY - far), math.max(north, y + far, lastY + far)
		end
		Vars.collisions:collideEntityGroup(hitting, true, west, south, east, north)
	end
	table.clear(updated)
end

-- What waits in every other frame, all at once: how long the last frame was, for those that waited in it. Each of them has its own
-- id as `waited`, so one that is new since then, also from the pool, isn't one of them.
type Lap = { waited: boolean, delta: number }

local laps: { [string]: Lap } = {
	effect = { waited = false, delta = 0 },
	all = { waited = false, delta = 0 },
}

-- Whether these wait now, which they don't twice in a row.
local function waitsNow(lap: Lap, waits: boolean?): boolean
	lap.waited = waits == true and not lap.waited
	if lap.waited then
		lap.delta = Time.delta
	end
	return lap.waited
end

-- Logic.updateEffects: Groups.effect:update().
function Shots.updateEffects(waits: boolean?)
	local effects = Groups.effect
	if not Vars.net:client() then
		effects:update()
		return
	end
	local lap = laps.effect
	if waitsNow(lap, waits) then
		local items = effects.array.items
		for i = 1, effects.array.size do
			local effect = items[i]
			effect.waited = effect.id
		end
		return
	end
	local delta, both = Time.delta, Time.delta + lap.delta
	effects:update(function(effect: any): boolean
		local all = delta
		if effect.waited == effect.id then
			effect.waited = nil
			all = both
		end
		-- ChildComp.update and TimedComp.update
		if effect.parent ~= nil then
			ChildComp.update(effect)
		end
		local age = f32(effect.time + all)
		if age < effect.lifetime then
			effect.time = age
		else
			effect.time = effect.lifetime
			effect:remove()
		end
		return false
	end)
end

-- Logic.updateAll: Groups.all:update(). Fires and puddles wait, but a fire is heard in every frame. The rest never does.
function Shots.updateAll(waits: boolean?)
	local group = Groups.all
	if not Vars.net:client() then
		group:update()
		return
	end
	local lap = laps.all
	local fire, puddle = Fire.update, Puddle.update
	local delta, both = Time.delta, Time.delta + lap.delta
	if waitsNow(lap, waits) then
		group:update(function(entity: any): boolean
			local update = entity.update
			if update == fire then
				if Vars.control ~= nil then
					Vars.control.sound:loop(Sounds.loopFire, entity, FIRE_VOLUME)
				end
			elseif update ~= puddle then
				return true
			end
			entity.waited = entity.id
			return false
		end)
		return
	end
	local crowd = CrowdShots.on and CrowdUnits.much() ~= nil
	group:update(function(entity: any): boolean
		if crowd and entity.update == puddle then
			-- It dries and spreads in longer steps, and who stands in it is a snapshot's to say (a status), so it
			-- looks for them only near the player's own unit.
			local all = (if entity.rested == entity.id then entity.owes else 0)
				+ (if entity.waited == entity.id then both else delta)
			entity.waited, entity.rested, entity.owes = nil, entity.id, all
			if all < Shots.PUDDLE then
				return false
			end
			entity.owes = 0
			if not CrowdUnits.passes(entity.x, entity.y, 0, 0, 0) then
				entity.updateTime = math.max(entity.updateTime, all)
			end
			Time.delta = all
			entity:update()
			Time.delta = delta
			return false
		end
		if entity.waited ~= entity.id then
			return true
		end
		entity.waited = nil
		Time.delta = both
		entity:update()
		Time.delta = delta
		return false
	end)
end

return Shots
