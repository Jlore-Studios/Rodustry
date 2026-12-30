--!strict
-- Rodustry: original file (GPL-3.0).
-- A step of a unit's update on a client in a server's game: what upstream's components do, without asking those that would
-- change nothing. src/view/FarUnits says which units have one, and when.
--
-- Such a client is told where a unit is and how it is turned, whom it aims at and whether it shoots. It runs no AI, moves nothing
-- and has nothing collide. So most of what upstream's update asks each unit has the same answer in every frame: nobody
-- builds, mines or falls, no status lasts, no weapon turns. step() runs the components in upstream's order (EntityProcess: by
-- name), and each has a short way here: the few sums that go on by themselves, once it is seen that nothing else happens. As
-- soon as something does (a foot comes down, a weapon shoots, a status lasts), it is the component's own update that runs. Nothing
-- is worked out here in a way of its own: UnitSteps.spec holds every kind of unit to upstream's update, field by field, to the bit.
--
-- What isn't kept up, since only a server, or the player's own unit, asks for it: `drag`, which is worked out before it is used,
-- and `targetRotation` of a weapon at rest. A weapon's warmup that is all but 0 is 0.
local Blocks = require("../core/content/Blocks") :: any
local BuilderComp = require("../core/entities/comp/BuilderComp") :: any
local CrawlComp = require("../core/entities/comp/CrawlComp") :: any
local EntityIO = require("../core/entities/EntityIO") :: any
local LegsComp = require("../core/entities/comp/LegsComp") :: any
local Mathf = require("../core/arc/math/Mathf")
local MechComp = require("../core/entities/comp/MechComp") :: any
local PayloadComp = require("../core/entities/comp/PayloadComp") :: any
local RepairFieldAbility = require("../core/entities/abilities/RepairFieldAbility") :: any
local ShieldComp = require("../core/entities/comp/ShieldComp") :: any
local Sounds = require("../core/gen/Sounds") :: any
local StatusComp = require("../core/entities/comp/StatusComp") :: any
local StatusEffects = require("../core/content/StatusEffects") :: any
local TankComp = require("../core/entities/comp/TankComp") :: any
local Time = require("../core/arc/util/Time") :: any
local Treads = require("./Treads")
local UnitComp = require("../core/entities/comp/UnitComp") :: any
local UnitType = require("../core/type/UnitType") :: any
local Vars = require("../core/Vars") :: any
local WaterMoveComp = require("../core/entities/comp/WaterMoveComp") :: any
local Weapon = require("../core/type/Weapon") :: any

local UnitSteps = {}

-- So many ticks the order in which a team's tree has its units holds for its repair fields (orderedOf). With 0 it is asked in every frame that
-- wants it, and they mend whom upstream's would. The host sets it, also while the game runs.
UnitSteps.RANKS = 0

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

-- HealthComp's hitDuration, and Vars.tilesize.
local HIT_DURATION, TILE = 9, 8
-- Further than any unit is from 0, in world units.
local FAR = 1e6
-- What is left of a weapon's warmup that nobody can see.
local COLD = 1e-4
-- The least reload of a weapon that may wait for a frame, in ticks: src/view/Turrets says why.
local LEAST_RELOAD = 18

-- The components that step() knows. A unit with another one (a missile's, a turret's) has upstream's update.
local KNOWN = {
	BuilderComp = true,
	CrawlComp = true,
	DrawComp = true,
	ElevationMoveComp = true,
	EntityComp = true,
	HealthComp = true,
	HitboxComp = true,
	ItemsComp = true,
	LegsComp = true,
	MechComp = true,
	MinerComp = true,
	PayloadComp = true,
	PhysicsComp = true,
	PosComp = true,
	RotComp = true,
	ShieldComp = true,
	StatusComp = true,
	SyncComp = true,
	TankComp = true,
	TeamComp = true,
	UnitComp = true,
	VelComp = true,
	WaterMoveComp = true,
	WeaponsComp = true,
}

-- What is asked of a type, or of its class, once.
export type Kind = {
	-- The update of its units' class, or nil if step() can't take its place.
	update: any,
	-- Half of its clip size, as EntityGroup.draw has it.
	half: number,
	-- Whether it draws a trail, or has a beam or a weapon too fast to wait for a frame.
	eager: boolean,
	-- Whether it is heard by itself, and whether by a weapon.
	loud: boolean,
	loudWeapons: boolean,
	mech: boolean,
	legs: boolean,
	payloads: boolean,
	builds: boolean,
	mines: boolean,
	boosts: boolean,
	hovers: boolean,
	-- The components that have their own update at every step.
	crawls: ((unit: any) -> ())?,
	rolls: ((unit: any) -> ())?,
	swims: ((unit: any) -> ())?,
	-- Whether it can live in the environment `env`.
	env: number?,
	lives: boolean,
	-- How far a unit on foot goes before it raises dust: UnitComp's 7 + hitSize / 8, or nil.
	stride: number?,
	-- By weapon, whether it rests while nothing is asked of it.
	rests: { boolean },
	-- Whether one that does nothing may wait for the next picture (UnitSteps.calm): all its weapons rest, and it has no ability but to repair.
	calm: boolean,
	-- Whether one in a crowd may have it seldom, and be carried by its speed between (src/view/CrowdUnits).
	rough: boolean,
}

local kinds: { [any]: Kind } = setmetatable({}, { __mode = "k" }) :: any
-- By class of a controller, whether it is a player.
local players: { [any]: boolean } = {}
-- The tiles of the world that they are of, which this doesn't hold: a world that is left has to go before the next one comes.
local world: { tiles: any } = setmetatable({}, { __mode = "v" }) :: any
-- What a step takes from the world, the same for all units of a frame: its tiles, let go of by finish(), where a unit on foot may be, and
-- its environment.
local tiles: any = nil
local right, top, env = 0, 0, 0
-- Blocks.air, and when it is, in ms.
local air: any = nil
local now = 0
-- Whether a unit may have to be held in a part of the map, or may die for its sector's sake.
local confined, captured = false, false
-- The SoundControl, if there is one.
local sound: any = nil
-- By team, who of it was hurt in this frame when its first repair field asked, and the same in the order in which Units.nearby finds them.
local hurt: { [any]: { any } }, ordered: { [any]: { any } } = {}, {}

local function hurtOf(team: any): { any }
	local those = hurt[team]
	if those == nil then
		those = {}
		for _, unit in team:data().units do
			if unit:damaged() then
				table.insert(those, unit)
			end
		end
		hurt[team] = those
	end
	return those
end

-- Who is hurt, in the order in which the team's tree has its units. That order hardly changes from tick to tick, and the tree of 400 units
-- costs as much as all else that their fields do. So it is asked every RANKS ticks, and each unit knows its rank meanwhile. One that came since is last.
local function before(a: any, b: any): boolean
	local first, second = a.treeRank or math.huge, b.treeRank or math.huge
	return first < second or (first == second and a.id < b.id)
end

local function orderedOf(team: any): { any }
	local those = ordered[team]
	if those == nil then
		local data, at = team:data(), Vars.state.tick
		if data.rankedAt == nil or math.abs(at - data.rankedAt) >= UnitSteps.RANKS then
			data.rankedAt = at
			local rank = 0
			data:tree():intersect(-FAR, -FAR, 2 * FAR, 2 * FAR, function(unit: any)
				rank += 1
				unit.treeRank = rank
			end)
		end
		those = table.clone(hurtOf(team))
		table.sort(those, before)
		ordered[team] = those
	end
	return those
end

local function reaches(x: number, y: number, range: number, unit: any): boolean
	local dx, dy, far = unit.x - x, unit.y - y, range + unit.hitSize / 2
	return dx * dx + dy * dy < far * far
end

-- Whether anybody who is hurt is within reach of a repair field.
local function mends(team: any, x: number, y: number, range: number): boolean
	for _, unit in hurtOf(team) do
		if reaches(x, y, range, unit) then
			return true
		end
	end
	return false
end

-- Those within a repair field's reach, of its last look.
local within: { any } = {}

-- What a repair field asks of Units.nearby: those of a team around a place, of whom it only wants the hurt. In a crowd of novas each has a
-- hundred others around it, and the same few are hurt for all of them. A field takes the first `most` that it is told of: so if
-- more are hurt within its reach, they come in Units.nearby's order, for which the team's tree has to be filled.
local function hurtNear(team: any, x: number, y: number, range: number, each: (unit: any) -> (), most: number)
	local count = 0
	-- Once somebody had to ask for the order in this frame, the first `most` are at hand.
	local known = ordered[team]
	if known == nil then
		for _, unit in hurtOf(team) do
			if reaches(x, y, range, unit) then
				count += 1
				if count > most then
					break
				end
				within[count] = unit
			end
		end
		if count > most then
			table.clear(within)
			count, known = 0, orderedOf(team)
		end
	end
	if known ~= nil then
		for _, unit in known do
			if reaches(x, y, range, unit) then
				count += 1
				within[count] = unit
				if count >= most then
					break
				end
			end
		end
	end
	for i = 1, count do
		each(within[i])
	end
	table.clear(within)
end

local function kindOf(unit: any): Kind
	local kind, class = unit.type, getmetatable(unit)
	local knows = kind.update == UnitType.update
	for name in class.components do
		knows = knows and KNOWN[name] == true
	end
	local components = class.components
	local eager, loudWeapons, rests = kind.trailLength > 0 or components.WaterMoveComp == true, false, {}
	for i = 1, kind.weapons.size do
		local weapon = kind.weapons.items[i]
		if weapon.reload < LEAST_RELOAD or weapon.continuous or weapon.alwaysContinuous then
			eager = eager or not weapon.noAttack
		end
		loudWeapons = loudWeapons or weapon.activeSound ~= Sounds.none
		rests[i] = weapon.update == Weapon.update
			and (weapon.controllable or not weapon.autoTarget)
			and not weapon.alwaysShooting
			and weapon.reload ~= 0
			and weapon.recoils <= 0
	end
	-- An insect's legs go another way with fewer and longer steps, by several units for the largest.
	local calm = not eager
		and components.LegsComp ~= true
		and components.CrawlComp ~= true
		and components.TankComp ~= true
		and components.PayloadComp ~= true
	for i = 1, #rests do
		calm = calm and rests[i]
	end
	return {
		update = if knows then class.update else nil,
		half = kind.clipSize / 2,
		eager = eager,
		loud = kind.loopSound ~= Sounds.none or kind.moveSound ~= Sounds.none,
		loudWeapons = loudWeapons,
		mech = components.MechComp == true,
		legs = components.LegsComp == true,
		payloads = components.PayloadComp == true,
		builds = kind.buildSpeed > 0,
		mines = kind.mineTier >= 0,
		boosts = kind.canBoost,
		hovers = kind.hovering,
		crawls = if components.CrawlComp then CrawlComp.update else nil,
		rolls = if components.TankComp then TankComp.update else nil,
		swims = if components.WaterMoveComp then WaterMoveComp.update else nil,
		env = nil,
		lives = false,
		stride = if kind.emitWalkEffect and not kind.hovering then f32(7 + f32(kind.hitSize / 8)) else nil,
		rests = rests,
		calm = calm,
		rough = knows
			and not eager
			and not loudWeapons
			and (components.MechComp == true or components.LegsComp == true or (kind.flying and not kind.canBoost))
			and components.CrawlComp ~= true
			and components.TankComp ~= true
			and components.PayloadComp ~= true,
	}
end

-- The time that this frame's units are at, in ms.
function UnitSteps.now(): number
	return now
end

-- Before a frame's units: what is the same for all. once: whether who is hurt is asked once for all repair fields.
function UnitSteps.begin(once: boolean?)
	RepairFieldAbility.nearby = if once then hurtNear else nil
	-- An update that broke off has left its own.
	table.clear(hurt)
	table.clear(ordered)
	local state, map = Vars.state, Vars.world
	tiles = map.tiles
	if world.tiles ~= tiles then
		-- Another world may have other content.
		world.tiles = tiles
		table.clear(kinds)
	end
	right, top = map:unitWidth() - TILE, map:unitHeight() - TILE
	air, now = Blocks.air, EntityIO.millis()
	env, confined = state.rules.env, state.rules.limitMapArea
	sound = if Vars.control ~= nil then Vars.control.sound else nil
	captured = state:isCampaign() and state:getSector():isCaptured()
end

-- After them: nothing of the world, whose tiles lead to all of it, stays here.
function UnitSteps.finish()
	tiles, sound = nil, nil
	RepairFieldAbility.nearby = nil
	table.clear(hurt)
	table.clear(ordered)
end

-- What is known of a unit's type, or nil if it has to have upstream's update: a player's, or one that falls, builds or mines.
function UnitSteps.of(unit: any): Kind?
	local kind = kinds[unit.type]
	if kind == nil then
		kind = kindOf(unit)
		kinds[unit.type] = kind
	end
	if
		unit.update ~= kind.update
		or unit.dead
		or unit.spawnedByCore
		or (kind.mines and unit.mineTile ~= nil)
		or (kind.builds and unit.plans.size > 0)
	then
		return nil
	end
	local controller = unit.controller
	if controller ~= nil then
		-- By its class: an AI has no components, which takes a look at each class that it comes from.
		local class = getmetatable(controller)
		local plays = players[class]
		if plays == nil then
			local components = controller.components
			plays = components ~= nil and components.PlayerComp == true
			players[class] = plays
		end
		if plays then
			return nil
		end
	end
	return kind
end

-- SyncComp.interpolate: where a unit is and how it is turned, between the last two snapshots. The three numbers go through one
-- vector, whose sums are floats as Java's are.
function UnitSteps.glide(unit: any, kind: Kind)
	local since, spacing = unit.lastUpdated, unit.updateSpacing
	if since == 0 or spacing == 0 then
		unit:interpolate()
		return
	end
	local alpha = math.min(f32(f32(now - since) / f32(spacing)), 2)
	if alpha > 1 and unit.goesOn then
		-- At the end of the way, and on (EntityIO.beyond).
		unit.x, unit.y = EntityIO.beyond(unit, now - since)
		unit.rotation = unit.rotation_TARGET_
		if kind.mech then
			unit.baseRotation = unit.baseRotation_TARGET_
		end
		return
	end
	local last = vector.create(unit.x_LAST_, unit.y_LAST_, unit.rotation_LAST_)
	local way = vector.create(unit.x_TARGET_, unit.y_TARGET_, unit.rotation_TARGET_) - last
	local at = last + way * alpha
	unit.x, unit.y = at.x, at.y
	-- Mathf.slerp
	local turn = math.fmod(f32(f32(way.z + 360) + 180), 360) - 180
	unit.rotation = math.fmod(f32(f32(last.z + f32(turn * alpha)) + 360), 360)
	if kind.mech then
		unit.baseRotation = Mathf.slerp(unit.baseRotation_LAST_, unit.baseRotation_TARGET_, alpha)
	end
end
local glide = UnitSteps.glide

-- PosComp.floorOn and tileOn of a place on the map. A tile with a block has air for a floor.
local function groundAt(x: number, y: number): (any, any)
	local tile = tiles:get(math.floor(f32(x / TILE) + 0.5), math.floor(f32(y / TILE) + 0.5))
	return if tile == nil or tile.blockField ~= air then air else tile.floorField, tile
end

-- MechComp.update, as long as no foot comes down. baseRotation is what glide() says.
local function walk(unit: any)
	local stride = unit.type.mechStride
	local dx, dy = unit.deltaX, unit.deltaY
	local walked = f32(unit.walkTime + f32(math.sqrt(f32(f32(dx * dx) + f32(dy * dy)))))
	-- walkExtend(true)
	local base = f32(math.fmod(walked, f32(stride * 4)) / stride)
	local extension = math.fmod(base, 1)
	if (extension < unit.walkExtension and math.fmod(base, 2) > 1) or unit.lastUpdated == 0 then
		MechComp.update(unit)
		return
	end
	unit.walkTime, unit.walkExtension, unit.walked = walked, extension, false
end

-- glide() of a unit that strolls (src/view/FarUnits), with a mech's legs, whose footfalls wait for its next step. What a turret takes for its speed is
-- `share` of the way: one frame's. It was carried so far already (carriedX, carriedY), by its speed. Returns how far it went,
-- how far it goes in a tick from here on, and for how many ticks, if a server may pass it over (EntityIO.beyond).
function UnitSteps.stroll(
	unit: any,
	kind: Kind,
	share: number,
	carriedX: number,
	carriedY: number
): (number, number, number, number)
	local since, spacing = unit.lastUpdated, unit.updateSpacing
	local x, y = unit.x - carriedX, unit.y - carriedY
	local atX, atY
	local vx, vy, holds = 0, 0, math.huge
	if since == 0 or spacing == 0 then
		unit:interpolate()
		atX, atY = unit.x, unit.y
	elseif unit.goesOn and now - since > spacing then
		glide(unit, kind)
		atX, atY = unit.x, unit.y
		local left = spacing * EntityIO.GOES - (now - since)
		if left > 0 then
			vx, vy, holds = unit.goesX, unit.goesY, left * 60 / 1000
		end
	else
		local alpha = math.min(f32(f32(now - since) / f32(spacing)), 2)
		local last = vector.create(unit.x_LAST_, unit.y_LAST_, unit.rotation_LAST_)
		local way = vector.create(unit.x_TARGET_, unit.y_TARGET_, unit.rotation_TARGET_) - last
		local at = last + way * alpha
		atX, atY = at.x, at.y
		unit.x, unit.y = atX, atY
		if alpha < 2 then
			-- Snapshots count milliseconds.
			local rate = 1000 / 60 / spacing
			vx, vy = way.x * rate, way.y * rate
			if unit.goesOn then
				holds = (1 - alpha) / rate
			end
		end
		-- Mathf.slerp
		local turn = math.fmod(f32(f32(way.z + 360) + 180), 360) - 180
		unit.rotation = math.fmod(f32(f32(last.z + f32(turn * alpha)) + 360), 360)
		if kind.mech then
			local from = unit.baseRotation_LAST_
			turn = math.fmod(f32(f32(f32(unit.baseRotation_TARGET_ - from) + 360) + 180), 360) - 180
			unit.baseRotation = math.fmod(f32(f32(from + f32(turn * alpha)) + 360), 360)
		end
	end
	local dx, dy = atX - x, atY - y
	local far = f32(math.sqrt(dx * dx + dy * dy))
	if kind.mech then
		unit.walkTime = f32(unit.walkTime + far)
	end
	dx, dy = f32(dx * share), f32(dy * share)
	unit.deltaX, unit.deltaY, unit.lastX, unit.lastY = dx, dy, atX - dx, atY - dy
	return far, vx, vy, holds
end

-- The loops that UnitComp.update plays. many: for how many frames.
function UnitSteps.loops(control: any, unit: any, many: number?)
	local kind, loud = unit.type, many or 1
	if kind.loopSound ~= Sounds.none then
		control:loop(kind.loopSound, unit, kind.loopSoundVolume * loud)
	end
	if kind.moveSound ~= Sounds.none then
		local progress = Mathf.clamp(f32(unit.vel:len() / kind.speed))
		local pitch = Mathf.lerp(kind.moveSoundPitchMin, kind.moveSoundPitchMax, progress)
		control:loop(kind.moveSound, unit, f32(kind.moveSoundVolume * progress) * loud, pitch)
	end
end

-- UnitComp.update, as long as all that it does is to count, to raise dust and to be heard.
local function live(unit: any, kind: Kind, silent: boolean?)
	local x, y = unit.x, unit.y
	local grounded = unit.elevation < f32(0.001)
	local floor, tile = groundAt(x, y)
	local splash = unit.splashTimer
	local stride = kind.stride
	if stride ~= nil and grounded then
		local dx, dy = unit.deltaX, unit.deltaY
		splash = f32(splash + f32(math.sqrt(f32(f32(dx * dx) + f32(dy * dy)))))
	end
	if
		not (x >= 0 and y >= 0 and x <= right and y <= top and unit.health > 0) -- as with NaN
		or (unit.elevation >= f32(0.09)) ~= unit.wasFlying
		or (floor.damageTaken > 0 and grounded)
		or not kind.lives
		or confined
		or captured
		or unit.trail ~= nil
	then
		UnitComp.update(unit)
		return
	end
	if stride ~= nil and splash >= stride then
		splash = 0
		floor.walkEffect:at(x, y, f32(unit.hitSize / 8), if tile ~= nil then tile:getFloorColor() else floor.mapColor)
		if unit.type.emitWalkSound then
			floor.walkSound:at(
				x,
				y,
				Mathf.random(floor.walkSoundPitchMin, floor.walkSoundPitchMax),
				floor.walkSoundVolume
			)
		end
	end
	unit.splashTimer = splash

	if unit.drownTime ~= 0 or unit.lastDeepFloor ~= nil or (floor.isLiquid and floor.drownTime > 0) then
		unit:updateDrowning()
	end

	local healTime = unit.healTime
	if unit.wasHealed then
		if healTime <= -1 then
			healTime = 1
		end
		unit.wasHealed = false
	end
	unit.healTime = f32(healTime - f32(Time.delta / 20))

	if kind.loud and sound ~= nil and not silent then
		UnitSteps.loops(sound, unit)
	end

	for _, ability in unit.abilities do
		ability:update(unit)
	end

	if tile ~= nil then
		local build = tile.build
		if build ~= nil then
			build:unitOnAny(unit)
			if grounded and not kind.hovers then
				build:unitOn(unit)
			end
		end
		if kind.boosts and not unit:canPassOn() then
			unit.elevation = 1
		end
	end

	if not unit.controller:isValidController() then
		unit:resetController()
	end
end

-- Whether Weapon.update would leave a weapon as it is.
local function rests(mount: any): boolean
	if
		mount.shoot
		or mount.reload ~= 0
		or mount.recoil ~= 0
		or mount.heat ~= 0
		or mount.charge ~= 0
		or mount.charging
		or mount.warmup > COLD
		or mount.smoothReload > COLD
		or mount.bullet ~= nil
		or mount.sound ~= nil
	then
		return false
	end
	local weapon = mount.weapon
	if weapon.rotate then
		if mount.rotate then
			return false
		end
	elseif mount.rotation ~= weapon.baseRotation then
		return false
	end
	mount.warmup, mount.smoothReload = 0, 0
	return true
end

-- Whether nothing of a unit's weapons cools down, reloads or holds a shot.
function UnitSteps.idle(unit: any): boolean
	for _, mount in unit.mounts do
		if
			mount.reload ~= 0
			or mount.recoil ~= 0
			or mount.heat ~= 0
			or mount.charging
			or mount.warmup > COLD
			or mount.smoothReload > COLD
			or mount.bullet ~= nil
			or mount.sound ~= nil
		then
			return false
		end
	end
	return true
end

-- Whether a unit has no ability but to repair: only of such a one is it known how its time is counted anew (wake).
function UnitSteps.mender(unit: any): boolean
	for _, ability in unit.abilities do
		if getmetatable(ability) ~= RepairFieldAbility then
			return false
		end
	end
	return true
end

-- Whether a unit that has just had its step does nothing that a player sees or hears until something happens to it: nothing fades or
-- cools down on it, no status or shield lasts, and it builds nothing. stirred() says whether something did. resting is what the step said.
function UnitSteps.calm(unit: any, kind: Kind, resting: boolean): boolean
	if
		not kind.calm
		or unit.healTime > 0
		or unit.drownTime ~= 0
		or not unit.applied:isEmpty()
		or unit.healthMultiplier ~= 1
		or (kind.builds and (unit.lastActive ~= nil or unit.buildAlpha ~= 0))
	then
		return false
	end
	if not (resting or UnitSteps.idle(unit)) then
		return false
	end
	return UnitSteps.mender(unit)
end

-- Whether something happened to a unit that was calm at its last step, `ticks` ago: it shoots, was hit, healed or shielded, has a status,
-- is as good as dead, or its repair field is due and has somebody to mend. One that has nobody stays due.
function UnitSteps.stirred(unit: any, ticks: number): boolean
	if
		unit.isShooting
		or unit.hitTime > 0
		or unit.wasHealed
		or unit.shieldAlpha ~= 0
		or unit.statuses.size > 0
		or not (unit.health > 0) -- as with NaN
	then
		return true
	end
	for _, ability in unit.abilities do
		if ability.healTimer + ticks >= ability.reload and mends(unit.team, unit.x, unit.y, ability.range) then
			return true
		end
	end
	return false
end

-- A calm unit that something happened to has a step of so many ticks less than went by since its last, or more if that is negative. What counts on
-- in one has them here.
function UnitSteps.wake(unit: any, ticks: number)
	-- One that burns flashes again once these are far enough below 0.
	if unit.hitTime <= 0 then
		unit.hitTime = f32(unit.hitTime - f32(ticks / HIT_DURATION))
	end
	if unit.healTime <= 0 then
		unit.healTime = f32(unit.healTime - f32(ticks / 20))
	end
	for _, ability in unit.abilities do
		ability.healTimer = f32(ability.healTimer + ticks)
	end
end

-- A unit's update, with Time.delta, deltaX and deltaY those of all the time since its last. Returns whether all its weapons rested.
-- there: whether it is already where it goes in this frame (stroll). silent: whether its loops are somebody else's to play (FarUnits, for a crowd).
function UnitSteps.step(unit: any, kind: Kind, there: boolean?, silent: boolean?): boolean
	if kind.builds and (unit.lastActive ~= nil or unit.buildAlpha ~= 0 or unit.buildCounter < 10) then
		BuilderComp.update(unit)
	end
	if kind.crawls ~= nil then
		kind.crawls(unit)
	end
	unit.hitTime = f32(unit.hitTime - f32(Time.delta / HIT_DURATION))
	if kind.legs then
		if not unit.sheeted or not Treads.step(unit) then
			LegsComp.update(unit)
		end
	elseif kind.mech then
		walk(unit)
	end
	if kind.payloads and (unit.payloads.size > 0 or unit.payloadPower ~= nil) then
		PayloadComp.update(unit)
	end
	if unit.shieldAlpha ~= 0 then
		ShieldComp.update(unit)
	end
	if
		unit.statuses.size > 0
		or not unit.applied:isEmpty()
		or unit.healthMultiplier ~= 1 -- ArmorPlateAbility's, which adds to it after each update
		or (unit.elevation < f32(0.001) and not kind.hovers and groundAt(unit.x, unit.y).status ~= StatusEffects.none)
	then
		StatusComp.update(unit)
	end

	if not there then
		glide(unit, kind)
	end

	if kind.rolls ~= nil then
		kind.rolls(unit)
	end
	if kind.env ~= env then
		kind.env, kind.lives = env, unit.type:supportsEnv(env)
	end
	live(unit, kind, silent)
	if kind.swims ~= nil then
		kind.swims(unit)
	end
	local may, resting = kind.rests, true
	for i, mount in unit.mounts do
		if not (may[i] and rests(mount)) then
			resting = false
			mount.weapon:update(unit, mount)
		end
	end
	return resting
end

return UnitSteps
