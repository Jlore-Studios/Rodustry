--!strict
-- Rodustry: original file (GPL-3.0).
-- The bullets of a crowd (src/view/CrowdUnits) on a client in a server's game, roughly. The server says what a bullet hurts. What the client's own do is
-- for the eye, and with a hundred of them in the air nobody follows one. src/view/Shots has the exact way, and hands them over.
--
-- A bullet flies straight. So as it is shot, it is worked out once how far it comes: to the first enemy or enemy building on its way, or to its end. Until
-- then a frame only adds its speed to its place. As it is due it has upstream's own update, for all the time that went by, and is held against that one enemy: if it
-- hits, all comes of it that ever does. If not, as that one has gone on meanwhile, it is worked out anew, and at the latest every LOOK ticks. No tree of units
-- and no square is filled for it. An enemy's that comes near the player's unit (CrowdUnits.passes) is worked out anew every CLOSE ticks.
--
-- One that seeks, weaves or leaves smoke has its update every BUSY ticks. Not this way, but as src/view/Shots has them: the player's own bullets, one that draws a trail, turns, speeds up, sticks or has a mover, a beam, flak, and what has an update that isn't
-- known here.
--
-- Where the units are is noted for HOLD ticks: a unit goes a few pixels in that. Whom a bullet meets is asked with where that one is by then.
--
-- What a player can notice: a bullet that flies through the edge of a unit that has just stepped into its way, and missiles with less smoke.
local ArtilleryBulletType = require("../core/entities/bullet/ArtilleryBulletType") :: any
local BulletType = require("../core/entities/bullet/BulletType") :: any
local CrowdUnits = require("./CrowdUnits")
local Flight = require("../core/entities/Flight") :: any
local LiquidBulletType = require("../core/entities/bullet/LiquidBulletType") :: any
local Vars = require("../core/Vars") :: any

local CrowdShots = {}

-- Whether there are any. It can change while the game runs.
CrowdShots.on = true
-- For how many ticks a bullet's way is known at most, one's that does more than to fly, and one's that comes near the player's unit.
CrowdShots.LOOK, CrowdShots.BUSY, CrowdShots.CLOSE = 24, 8, 4
-- For how many ticks it is noted where the units are. 0: anew in each frame, to compare. It can change while the game runs.
CrowdShots.HOLD = 4
-- How often that was done, for a spec.
CrowdShots.fills = 0
-- How soon one that is still there is looked at again, as one that goes on through what it hits.
local AGAIN = 3
-- Vars.tilesize, and how far apart the places on a way are at which a building is looked for.
local TILE, STEP = 8, 6
-- UnitComp's 0.001f and 0.09f: below the one a unit is on the ground, from the other on it is in the air.
local GROUNDED, FLYING = 0.001, 0.09

export type Kind = { most: number, tiles: boolean, units: boolean }

-- What is known of a type, or false if it goes another way. A content patch may change one, and comes with another world.
local kinds: { [any]: Kind | false } = setmetatable({}, { __mode = "k" }) :: any
local known: { tiles: any } = setmetatable({}, { __mode = "v" }) :: any
local clock = 0

-- The units, once a bullet asks: noted at the first, for HOLD ticks.
local units: { any } = {}
local teams: { any } = {}
local xs: { number }, ys: { number }, halves: { number }, heights: { number } = {}, {}, {}, {}
local count, noted = -1, 0
-- By the square of the map, SIDE world units wide, that a unit's middle is in: the last one put there, and by unit the one before it. And half the size of the largest.
local SIDE, ROW = 64, 4096
local lasts: { [number]: number }, befores: { number } = {}, {}
local largest = 0

local function fill(group: any)
	local items = group.array.items
	count, largest, noted = group.array.size, 0, clock
	CrowdShots.fills += 1
	for i = 1, count do
		local unit = items[i]
		local x, y, half = unit.x, unit.y, unit.hitSize / 2
		units[i], teams[i] = unit, unit.team
		xs[i], ys[i], halves[i], heights[i] = x, y, half, unit.elevation
		largest = math.max(largest, half)
		local square = y // SIDE * ROW + x // SIDE
		if square == square then
			befores[i] = lasts[square] or 0
			lasts[square] = i
		end
	end
end

-- After a frame's bullets, and without a crowd: nobody of the world stays here for longer. crowd: whether the next frame may ask again.
function CrowdShots.finish(crowd: boolean?)
	if count >= 0 and (not crowd or clock - noted >= CrowdShots.HOLD) then
		table.clear(units)
		table.clear(teams)
		table.clear(lasts)
		count = -1
	end
end

local function kindOf(type_: any): Kind | false
	local update = type_.update
	if
		type_.accel ~= 0
		or type_.rotateSpeed ~= 0
		or type_.circleShooter
		or type_.speed == 0
		or type_.sticky
		or type_.trailLength > 0
		or type_.intervalBullet ~= nil
		or type_.followAimSpeed > 0
		or (update ~= BulletType.update and update ~= ArtilleryBulletType.update and update ~= LiquidBulletType.update)
	then
		return false
	end
	return {
		most = if update == BulletType.update and Flight.idle(type_) then CrowdShots.LOOK else CrowdShots.BUSY,
		tiles = type_.collidesTiles and type_.collides and type_.collidesGround,
		units = type_.collides,
	}
end

-- Before a frame's bullets.
function CrowdShots.begin(delta: number)
	clock += delta
	if known.tiles ~= Vars.world.tiles then
		known.tiles = Vars.world.tiles
		table.clear(kinds)
		CrowdShots.finish()
	end
end

-- Whether a bullet that has just had its update flies roughly from here on: how far, and whom it is to meet. again: whether it was looked at before.
function CrowdShots.plan(bullet: any, group: any, own: any, again: boolean): boolean
	local type_ = bullet.type
	local kind: Kind | false = kinds[type_]
	if kind == nil then
		local found: any = kindOf(type_)
		kinds[type_], kind = found, found
	end
	if kind == false or bullet.mover ~= nil or bullet.stickyTarget ~= nil or (own ~= nil and bullet.owner == own) then
		return false
	end
	local vel = bullet.vel
	local x, y, vx, vy = bullet.x, bullet.y, vel.x, vel.y
	local speed = math.sqrt(vx * vx + vy * vy)
	local ticks = math.min((kind :: Kind).most, bullet.lifetime - bullet.time)
	if speed == 0 then
		return false
	end
	local far, whom = speed * ticks, nil :: any
	local ux, uy = vx / speed, vy / speed
	local team = bullet.team
	if own ~= nil and own.team ~= team and CrowdUnits.passes(x, y, ux, uy, far) then
		ticks = math.min(ticks, CrowdShots.CLOSE)
		far = speed * ticks
	end
	if (kind :: Kind).units then
		if count < 0 then
			fill(group)
		end
		local half, air, ground, pierces = bullet.hitSize / 2, type_.collidesAir, type_.collidesGround, type_.pierce
		local toX, toY, reach = x + ux * far, y + uy * far, half + largest
		local first, last = (math.min(x, toX) - reach) // SIDE, (math.max(x, toX) + reach) // SIDE
		for row = (math.min(y, toY) - reach) // SIDE, (math.max(y, toY) + reach) // SIDE do
			for square = row * ROW + first, row * ROW + last do
				local i = lasts[square] or 0
				while i > 0 do
					local dx, dy = xs[i] - x, ys[i] - y
					local along, wide = dx * ux + dy * uy, halves[i] + half
					if teams[i] ~= team and along > -wide and along - wide < far then
						local across = dx * uy - dy * ux
						if
							across < wide
							and across > -wide
							and ((air and heights[i] >= FLYING) or (ground and heights[i] < GROUNDED))
							and units[i]:isAdded()
							and not (pierces and bullet:hasCollided(units[i].id))
						then
							far, whom = math.max(along - wide, 0), units[i]
						end
					end
					i = befores[i]
				end
			end
		end
	end
	if (kind :: Kind).tiles then
		local tiles = Vars.world.tiles
		for along = 0, far, STEP do
			-- World.toTile
			local tile = tiles:get((x + ux * along + TILE / 2) // TILE, (y + uy * along + TILE / 2) // TILE)
			local build = if tile ~= nil then tile.build else nil
			if build ~= nil and build.team ~= team then
				far, whom = along, nil
				break
			end
		end
	end
	bullet.due = clock + (if again then math.max(far / speed, AGAIN) else far / speed)
	bullet.meets, bullet.slows = whom, type_.drag
	bullet.owes, bullet.fromX, bullet.fromY = 0, x, y
	bullet.planned = bullet.id
	return true
end

-- How far back in ticks a bullet that is due asks for buildings. The last frame has gone past the place where one was found, by a tile at most.
-- ENDS false: all of its way, to compare.
CrowdShots.ENDS = true
function CrowdShots.lately(vx: number, vy: number, delta: number): number
	return if CrowdShots.ENDS then delta + 2 * TILE / math.sqrt(vx * vx + vy * vy) else math.huge
end

-- A frame of one that flies roughly. False if it is due, and has to have its update for `owes` and this frame.
function CrowdShots.fly(bullet: any, delta: number): boolean
	if clock >= bullet.due then
		return false
	end
	local vel, slows = bullet.vel, bullet.slows
	bullet.x += vel.x * delta
	bullet.y += vel.y * delta
	if slows ~= 0 then
		vel:scl(math.max(1 - slows * delta, 0))
	end
	bullet.owes += delta
	-- What it looks like may go by its age.
	bullet.time += delta
	return true
end

return CrowdShots
