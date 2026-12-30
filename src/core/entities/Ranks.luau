--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Groups.unit:update() for all units at once. In Java a unit's update is that of its fifteen or so components one after another
-- (EntityProcess merges them), and each asks anew what the others asked: the tile the unit stands on, its floor, whether it flies,
-- how long the tick is. Most have nothing to do: a soldier builds nothing, mines nothing, carries nothing and has no status. This loop
-- goes through the same components in the same order, asks once, and passes over the ones that would change nothing. What it does itself
-- has the same roundings, and all else it leaves to the method that Java has for it:
--
--   - a player's unit, one that is dead or dying, and one of a class or a type with something of its own has its whole update;
--   - a component with something to do has its update: a builder with plans, a miner, a carrier, one with a status, legs, tracks;
--   - UnitComp.update runs for one that is at the edge of the map, lands or takes off, or is about to die;
--   - Weapon.update runs for a weapon that looks for itself, shines on, or has an update of its own.
--
-- The one thing that isn't as Java leaves it: a mount that doesn't turn knows where it aims (targetRotation) only while it shoots,
-- since nothing else asks. What holds for a type and a weapon is asked once in each pass, since a content patch may change it.
--
-- Ranks.crowd, which upstream doesn't have, makes a large crowd cheaper and its game another one. A host may set it: from so many units on
-- each soldier decides in every second update only, half of them in the one and half in the other (`decide`).
--
-- A client that only shows a server's game has src/view/UnitSteps in place of this.
local Angles = require("../arc/math/Angles")
local EntityCollisions = require("./EntityCollisions")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Predict = require("./Predict")
local Sounds = require("../gen/Sounds")
local Squares = require("./Squares")
local Time = require("../arc/util/Time")
local lazy = require("../java/lazy")

local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)
local blocks = lazy(function(): any
	return (require :: any)("../content/Blocks")
end)
local statusEffects = lazy(function(): any
	return (require :: any)("../content/StatusEffects")
end)
local unitTypeClass = lazy(function(): any
	return (require :: any)("../type/UnitType")
end)
local weaponClass = lazy(function(): any
	return (require :: any)("../type/Weapon")
end)
local unitController = lazy(function(): any
	return (require :: any)("./units/UnitController")
end)
local call = lazy(function(): any
	return (require :: any)("../gen/Call")
end)
-- The components, on first use: they require the groups, which require this.
local comps = lazy(function(): any
	local load: any = require
	return {
		Builder = load("./comp/BuilderComp"),
		Crawl = load("./comp/CrawlComp"),
		ElevationMove = load("./comp/ElevationMoveComp"),
		Entity = load("./comp/EntityComp"),
		Items = load("./comp/ItemsComp"),
		Legs = load("./comp/LegsComp"),
		Mech = load("./comp/MechComp"),
		Miner = load("./comp/MinerComp"),
		Payload = load("./comp/PayloadComp"),
		Pos = load("./comp/PosComp"),
		Shield = load("./comp/ShieldComp"),
		Status = load("./comp/StatusComp"),
		Tank = load("./comp/TankComp"),
		Unit = load("./comp/UnitComp"),
		Vel = load("./comp/VelComp"),
		WaterMove = load("./comp/WaterMoveComp"),
	}
end)

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Ranks = {}

-- From how many units on they decide in every second update. Never, as in Java, unless a host says so.
Ranks.crowd = math.huge

-- Vars.tilesize, EntityCollisions' seg, HealthComp's HIT_DURATION, UnitComp's GROUNDED and FLYING, Mathf.FLOAT_ROUNDING_ERROR
local tilesize, seg, HIT_DURATION = 8, 1, 9
local GROUNDED, FLYING, NEAR = f32(0.001), f32(0.09), f32(0.000001)
-- EntityCollisions.move goes nowhere for less. HitboxComp.hitboxTile's two numbers.
local LEAST, BOX, WIDEST = f32(0.0001), f32(0.66), f32(7.8)
local degreesToRadians = Mathf.degreesToRadians

-- The components whose updates this knows. Of the others an entity has, none has an update.
local KNOWN: { [string]: boolean } = {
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

-- The methods worked out in place here, by the component whose they are: a class with another one keeps its own update.
local TAKEN: { [string]: { string } } = {
	Builder = { "canBuild" },
	Entity = { "isLocal", "isRemote" },
	Pos = { "tileOn", "floorOn", "set", "tileX", "tileY" },
	Unit = { "isGrounded", "isFlying", "canDrown", "canShoot", "hittable", "shouldUpdateController", "updateDrowning" },
	Vel = { "ignoreSolids", "move" },
}

-- What keeps a unit where it is: nothing, solid tiles unless it flies, or what its own solidity() says.
local FREE, WALLS, ASKS = 0, 1, 2

-- What is asked of a type and its units' class once a pass.
type Plan = {
	-- The number of the pass that it is of.
	pass: number,
	-- Its units' class, and that class's update; no class if they have to have their own update.
	class: any,
	update: any,
	held: number,
	mech: boolean,
	legs: boolean,
	payloads: boolean,
	crawls: boolean,
	rolls: boolean,
	swims: boolean,
	builds: boolean,
	hovers: boolean,
	boosts: boolean,
	drowns: boolean,
	-- UnitType.hitSize, its box among tiles, and the way it goes on foot before it raises dust: UnitComp's 7 + hitSize / 8, or nil.
	size: number,
	box: number,
	stride: number?,
	drag: number,
	-- The environment it was asked about, and whether it can live there.
	env: number,
	lives: boolean,
	heard: boolean,
}

local plans: { [any]: Plan } = setmetatable({}, { __mode = "k" }) :: any
local passes = 0
-- By weapon, for one pass, whether what Weapon.update does for it can be done here.
local plain: { [any]: boolean } = {}

local function takes(class: any): boolean
	for name in class.components do
		if not KNOWN[name] then
			return false
		end
	end
	local all = comps()
	for name, methods in TAKEN do
		for _, method in methods do
			if class[method] ~= all[name][method] then
				return false
			end
		end
	end
	return true
end

local function planOf(entity: any, env: number): Plan
	local type_ = entity.type
	local plan: Plan = plans[type_]
	if plan == nil then
		plan = {} :: any
		plans[type_] = plan
	end
	plan.pass = passes
	local class: any = getmetatable(entity)
	local UnitType = unitTypeClass()
	if
		type(class) ~= "table"
		or type(class.components) ~= "table"
		or type_.update ~= UnitType.update
		or type_.supportsEnv ~= UnitType.supportsEnv
		or not type_.bounded
		or not takes(class)
	then
		plan.class, plan.update = nil, nil
		return plan
	end
	local components, all = class.components, comps()
	plan.class, plan.update = class, class.update
	local solidity = class.solidity
	plan.held = if solidity == all.Vel.solidity
		then FREE
		elseif solidity == all.ElevationMove.solidity then WALLS
		else ASKS
	plan.mech, plan.legs = components.MechComp == true, components.LegsComp == true
	plan.payloads, plan.crawls = components.PayloadComp == true, components.CrawlComp == true
	plan.rolls, plan.swims = components.TankComp == true, components.WaterMoveComp == true
	plan.builds, plan.hovers = type_.buildSpeed > 0, type_.hovering
	plan.boosts, plan.drowns = type_.canBoost, type_.canDrown
	local size = type_.hitSize
	plan.size, plan.box = size, Num.min(f32(size * BOX), WIDEST)
	plan.stride = if type_.emitWalkEffect and not type_.hovering then f32(7 + f32(size / 8)) else nil
	plan.drag = type_.drag
	plan.env, plan.lives = env, type_:supportsEnv(env)
	plan.heard = type_.loopSound ~= Sounds.none or type_.moveSound ~= Sounds.none
	return plan
end

local function plainOf(weapon: any): boolean
	local Weapon = weaponClass()
	local is = weapon.update == Weapon.update
		and weapon.release == Weapon.release
		and (weapon.controllable or not weapon.autoTarget)
		and not weapon.alwaysShooting
		and not weapon.continuous
		and not weapon.alwaysContinuous
		and weapon.recoils <= 0
		and weapon.reload ~= 0
	plain[weapon] = is
	return is
end

-- WeaponsComp.update: Weapon.update for each mount, with one look at how the unit is turned for all.
local function arms(entity: any, delta: number, headless: boolean)
	local mounts = entity.mounts
	local rate = f32(delta * entity.reloadMultiplier)
	local can = not entity.disarmed and not (entity.type.canBoost and entity.elevation >= FLYING)
	-- of the unit's turn, once it is asked for
	local turned, cos, sin = false, 0, 0
	for _, mount in mounts do
		local weapon = mount.weapon
		local is = plain[weapon]
		if is == nil then
			is = plainOf(weapon)
		end
		if not is or mount.charging then
			weapon:update(entity, mount)
			can = entity:canShoot()
			continue
		end
		local shoot, turns, lastReload = mount.shoot, weapon.rotate, mount.reload
		if not turns then
			mount.rotation = weapon.baseRotation
		end
		if
			not shoot
			and lastReload == 0
			and mount.warmup == 0
			and mount.smoothReload == 0
			and mount.recoil == 0
			and mount.heat == 0
			and mount.charge == 0
			and not (turns and mount.rotate)
		then
			-- at rest, as most are: all of it stays 0
			continue
		end

		local reload = f32(lastReload - rate)
		if not (reload > 0) then
			reload = Num.max(reload, 0)
		end
		mount.reload = reload
		local recoil = mount.recoil
		if recoil ~= 0 then
			mount.recoil = Mathf.approachDelta(recoil, 0, f32(entity.reloadMultiplier / weapon.recoilTime))
		end
		local smooth = mount.smoothReload
		if smooth ~= 0 or reload ~= 0 then
			-- Mathf.lerpDelta
			local by = f32(weapon.smoothReloadSpeed * delta)
			by = if by > 1 then 1 elseif by > 0 then by else 0
			mount.smoothReload = f32(smooth + f32(f32(f32(reload / weapon.reload) - smooth) * by))
		end
		mount.charge = 0

		local warmup, warm = mount.warmup, if can and shoot then 1 else 0
		if warmup ~= warm then
			warmup = if weapon.linearWarmup
				then Mathf.approachDelta(warmup, warm, weapon.shootWarmupSpeed)
				else Mathf.lerpDelta(warmup, warm, weapon.shootWarmupSpeed)
			mount.warmup = warmup
		end

		if turns then
			if can and (shoot or mount.rotate) then
				if not turned then
					local radians = f32(f32(entity.rotation - 90) * degreesToRadians)
					cos, sin, turned = Mathf.cos(radians), Mathf.sin(radians), true
				end
				local x, y = weapon.x, weapon.y
				local target = f32(
					Angles.angle(
						f32(entity.x + f32(f32(x * cos) - f32(y * sin))),
						f32(entity.y + f32(f32(x * sin) + f32(y * cos))),
						mount.aimX,
						mount.aimY
					) - entity.rotation
				)
				mount.targetRotation = target
				local rotation = Angles.moveToward(mount.rotation, target, f32(weapon.rotateSpeed * delta))
				if weapon.rotationLimit < 360 then
					local dst = Angles.angleDist(rotation, weapon.baseRotation)
					local limit = f32(weapon.rotationLimit / 2)
					if dst > limit then
						rotation = Angles.moveToward(rotation, weapon.baseRotation, f32(dst - limit))
					end
				end
				mount.rotation = rotation
			end
		end

		if not shoot and lastReload == 0 and reload == 0 and mount.heat == 0 then
			continue
		end

		-- heat decreases when not firing
		if mount.heat ~= 0 then
			mount.heat = Num.max(f32(mount.heat - f32(rate / weapon.cooldownTime)), 0)
		end

		-- flip weapon shoot side for alternating weapons
		local wasFlipped, alternate = mount.side, weapon.alternate
		if alternate and weapon.otherSide >= 0 and wasFlipped == weapon.flipSprite and weapon.otherSide < #mounts then
			local half = f32(weapon.reload / 2)
			if reload <= half and lastReload > half then
				local other = mounts[weapon.otherSide + 1]
				other.side = not other.side
				mount.side = not mount.side
			end
		end

		if not (shoot and can) then
			continue
		end
		local control = if headless then nil else vars().control
		if control ~= nil and weapon.activeSound ~= Sounds.none and warmup >= weapon.minWarmup then
			control.sound:loop(weapon.activeSound, entity, weapon.activeSoundVolume)
		end
		if reload <= LEAST and warmup >= weapon.minWarmup and (not alternate or wasFlipped == weapon.flipSprite) then
			if not turns then
				mount.targetRotation = entity:angleTo(mount.aimX, mount.aimY)
			end
			weapon:release(entity, mount)
			can = entity:canShoot()
		end
	end
end

-- The controllers that decide less often in a crowd: those of soldiers that walk or fly to who they fight. Others count on each update.
local soldiers = lazy(function(): any
	local load: any = require
	return {
		[load("../ai/types/GroundAI")] = true,
		[load("../ai/types/FlyingAI")] = true,
		[load("../ai/types/CommandAI")] = true,
	}
end)

-- controller:updateUnit() in a crowd. In every second update a unit decides for two: it turns and picks up speed for both. In the other its
-- weapons go on as they were told, and if it was on its way, it makes up for what drag took, so it goes on as fast.
local function decide(entity: any, controller: any, delta: number, turn: number)
	if
		not soldiers()[getmetatable(controller)]
		-- one with an order of its own, a builder or a miner, say
		or controller.commandController ~= nil
		or controller.stances ~= nil and not controller.stances:isEmpty()
	then
		controller:updateUnit()
		return
	end
	local vel = entity.vel
	if controller.goesX ~= nil and (entity.id + turn) % 2 == 1 then
		local lost = math.clamp(entity.drag * delta, 0, 1)
		vel.x = f32(vel.x + f32(controller.goesX * lost))
		vel.y = f32(vel.y + f32(controller.goesY * lost))
		return
	end
	local x, y = vel.x, vel.y
	Time.delta = delta * 2
	Predict.during(delta)
	controller:updateUnit()
	Predict.during(nil)
	Time.delta = delta
	vel = entity.vel
	if vel.x ~= x or vel.y ~= y then
		controller.goesX, controller.goesY = vel.x, vel.y
	else
		controller.goesX, controller.goesY = 0, 0
	end
end

-- Groups.unit's `fly`: EntityGroup.update calls it in place of its own loop.
function Ranks.update(group: any)
	local Vars = vars()
	local array = group.array
	if Vars.net:client() then
		-- what shows a server's game: interpolation, and the player's own unit
		group.indexField = 0
		while group.indexField < array.size do
			array.items[group.indexField + 1]:update()
			group.indexField += 1
		end
		return
	end
	local all = comps()
	local parts = all.Unit.updateParts
	local world, state, collisions = Vars.world, Vars.state, Vars.collisions
	local headless, delta = Vars.headless, Time.delta
	local solid, move, moved = EntityCollisions.solid, all.Vel.move, Squares.moved
	local air, none, always = blocks().air, statusEffects().none, unitController().isValidController
	local cooled, healed = f32(delta / HIT_DURATION), f32(delta / 20)
	-- whose width EntityCollisions.overlapsTile reads, as the last move leaves it
	local box = collisions.r1
	local crowded, turn = array.size >= Ranks.crowd, state.updateId
	passes += 1
	table.clear(plain)
	group.indexField = 0
	while group.indexField < array.size do
		local entity = array.items[group.indexField + 1]
		local type_, rules = entity.type, state.rules
		local plan = plans[type_]
		if plan == nil or plan.pass ~= passes or plan.env ~= rules.env then
			plan = planOf(entity, rules.env)
		end
		local controller = entity.controller
		local class = plan.class
		if
			class == nil
			or getmetatable(entity) ~= class
			or entity.update ~= plan.update
			or entity.dead
			or not (entity.health > 0)
			or controller == nil
			or controller.components ~= nil -- a player
		then
			entity:update()
			group.indexField += 1
			continue
		end

		--#region VelComp
		local tiles = world.tiles
		local cells, width, height = tiles.array, tiles.width, tiles.height
		local x, y = entity.x, entity.y
		local elevation = entity.elevation
		local vel = entity.vel
		local velX, velY = vel.x, vel.y
		if velX == 0 and velY == 0 then
			-- which makes a 0 of a -0
			vel.x, vel.y = 0, 0
		else
			local dx, dy = f32(velX * delta), f32(velY * delta)
			local held = plan.held
			local toX, toY = x, y
			if held == FREE or (held == WALLS and elevation >= FLYING) then
				toX, toY = f32(x + dx), f32(y + dy)
				entity.x, entity.y = toX, toY
				moved(entity)
			elseif held == WALLS and math.abs(dx) < seg and math.abs(dy) < seg then
				if not (math.abs(dx) < LEAST and math.abs(dy) < LEAST) then
					-- EntityCollisions.move, which goes there at once if none of the tiles on the way is solid (pass)
					local size = if entity.hitSize == plan.size
						then plan.box
						else Num.min(f32(entity.hitSize * BOX), WIDEST)
					local half = f32(size / 2)
					local startX, startY = f32(x - half), f32(y - half)
					local left, bottom = f32(startX + dx), f32(startY + dy)
					toX, toY = f32(x + f32(left - startX)), f32(y + f32(bottom - startY))
					local endX = f32(toX - half)
					local right = if left > endX then left else endX
					left = if left < endX then left else endX
					local top = if bottom > startY then bottom else startY
					bottom = if bottom < startY then bottom else startY
					local firstColumn, lastColumn =
						(left + tilesize / 2) // tilesize, -(-(f32(right + size) + tilesize / 2) // tilesize) - 1
					local firstRow, lastRow =
						(bottom + tilesize / 2) // tilesize, -(-(f32(top + size) + tilesize / 2) // tilesize) - 1
					local open = firstColumn >= 0 and firstRow >= 0 and lastColumn < width and lastRow < height
					if open then
						for row = firstRow * width + 1, lastRow * width + 1, width do
							for at = row + firstColumn, row + lastColumn do
								local tile = cells[at]
								if
									tile == nil
									or tile.blockField.solid
									or tile.floorField.solid
									or tile.build ~= nil and tile:solid()
								then
									open = false
								end
							end
						end
					end
					if open then
						entity.x, entity.y = toX, toY
						box.width = size
						moved(entity)
					else
						collisions:move(entity, dx, dy, solid)
						toX, toY = entity.x, entity.y
					end
				end
			else
				move(entity, dx, dy)
				toX, toY = entity.x, entity.y
			end
			-- Mathf.equal
			if math.abs(f32(x - toX)) <= NEAR then
				velX = 0
			end
			if math.abs(f32(y - toY)) <= NEAR then
				velY = 0
			end
			-- vel.scl. UnitComp.update adds 0 to it.
			local kept = f32(1 - f32(entity.drag * delta))
			if kept < 0 then
				kept = 0
			end
			vel.x, vel.y = f32(velX * kept) + 0, f32(velY * kept) + 0
			x, y = toX, toY
		end
		--#endregion

		if plan.builds then
			if not headless or entity.plans.size > 0 then
				all.Builder.update(entity)
			elseif entity.updateBuilding and entity.buildSpeedMultiplier > 0 then
				local counter = entity.buildCounter
				if counter ~= 10 or delta < 0 then
					all.Builder.update(entity)
				end
			end
		end
		if plan.crawls then
			all.Crawl.update(entity)
		end
		entity.hitTime = f32(entity.hitTime - cooled)
		if entity.stack.amount ~= 0 or entity.itemTime ~= 0 then
			all.Items.update(entity)
		end
		if plan.legs then
			all.Legs.update(entity)
		elseif plan.mech and (entity.walked or not headless) then
			-- how far a step goes changes only with a step
			all.Mech.update(entity)
		end
		if entity.mineTile ~= nil then
			all.Miner.update(entity)
		end
		if plan.payloads and (entity.payloads.size > 0 or entity.payloadPower ~= nil) then
			all.Payload.update(entity)
		end
		if entity.shieldAlpha ~= 0 then
			all.Shield.update(entity)
		end

		--#region StatusComp
		-- Inside the map, as nearly always, or in the part of it that may be entered. UnitComp.update asks this, too.
		local inside
		if rules.limitMapArea then
			local left, bottom = rules.limitX * tilesize, rules.limitY * tilesize
			inside = x > left
				and y > bottom
				and x < rules.limitWidth * tilesize + left - tilesize
				and y < rules.limitHeight * tilesize + bottom - tilesize
				and x > 0
				and y > 0
				and x < (width - 1) * tilesize
				and y < (height - 1) * tilesize
		else
			inside = x > 0 and y > 0 and x < (width - 1) * tilesize and y < (height - 1) * tilesize
		end
		-- floorOn() and tileOn(), asked once
		local tile = if inside
			then cells[math.floor(y / tilesize + 0.5) * width + math.floor(x / tilesize + 0.5) + 1]
			else nil
		local floor = if tile == nil or tile.blockField ~= air then air else tile.floorField
		local grounded = elevation < GROUNDED
		local bits = entity.applied.bits
		if
			not inside
			or tile == nil
			or entity.statuses.size > 0
			or bits[1] ~= 0
			or bits[2] ~= 0
			or bits[3] ~= nil
			or (grounded and not plan.hovers and floor.status ~= none)
		then
			all.Status.update(entity)
			-- which may have done anything
			inside = inside and entity.x == x and entity.y == y
			if inside then
				tile = entity:tileOn()
				floor = if tile == nil or tile.blockField ~= air then air else tile.floorField
			end
		else
			entity.armorOverride = -1
			entity.speedMultiplier = 1
			entity.damageMultiplier = 1
			entity.healthMultiplier = 1
			entity.reloadMultiplier = 1
			entity.buildSpeedMultiplier = 1
			entity.dragMultiplier = 1
			entity.disarmed = false
		end
		--#endregion

		if plan.rolls then
			all.Tank.update(entity)
			if inside then
				tile = entity:tileOn()
				floor = if tile == nil or tile.blockField ~= air then air else tile.floorField
			end
		end

		--#region UnitComp
		local sector = rules.sector
		if
			not inside
			or tile == nil
			or entity.dead
			or not (entity.health > 0)
			or (elevation >= FLYING) ~= entity.wasFlying
			or elevation ~= entity.elevation
			or not plan.lives
			or entity.spawnedByCore
			or (sector ~= nil and sector:isCaptured())
			or entity.trail ~= nil
		then
			all.Unit.update(entity)
		else
			local stride = plan.stride
			if grounded and stride ~= nil then
				if entity.hitSize ~= plan.size then
					stride = f32(7 + f32(entity.hitSize / 8))
				end
				local deltaX, deltaY = entity.deltaX, entity.deltaY
				local splash =
					f32(entity.splashTimer + f32(math.sqrt(f32(f32(deltaX * deltaX) + f32(deltaY * deltaY)))))
				if splash >= stride :: number then
					floor.walkEffect:at(x, y, f32(entity.hitSize / 8), tile:getFloorColor())
					splash = 0
					if type_.emitWalkSound then
						local pitch = Mathf.random(floor.walkSoundPitchMin, floor.walkSoundPitchMax)
						floor.walkSound:at(x, y, pitch, floor.walkSoundVolume)
					end
				end
				entity.splashTimer = splash
			end

			-- Who stands on no deep liquid can't drown there, whatever is around: but one with legs or tracks, or that crawls,
			-- goes by all that is under it.
			if
				entity.drownTime ~= 0
				or (
					grounded
					and plan.drowns
					and (plan.legs or plan.rolls or plan.crawls or (floor.isLiquid and floor.drownTime > 0))
				)
			then
				entity:updateDrowning()
			end

			local healTime = entity.healTime
			if entity.wasHealed then
				entity.wasHealed = false
				if healTime <= -1 then
					healTime = 1
				end
			end
			entity.healTime = f32(healTime - healed)

			if plan.heard and not headless and Vars.control ~= nil then
				local sound = Vars.control.sound
				sound:loop(type_.loopSound, entity, type_.loopSoundVolume)
				if type_.moveSound ~= Sounds.none then
					local progress = Mathf.clamp(f32(vel:len() / type_.speed))
					local pitch = Mathf.lerp(type_.moveSoundPitchMin, type_.moveSoundPitchMax, progress)
					sound:loop(type_.moveSound, entity, f32(type_.moveSoundVolume * progress), pitch)
				end
			end

			local abilities, drag = entity.abilities, plan.drag
			local able = abilities[1] ~= nil
			if able then
				for _, a in abilities do
					a:update(entity)
				end
				-- which may have moved it, or changed what it stands on
				elevation = entity.elevation
				grounded = elevation < GROUNDED
				if grounded then
					drag = f32(drag * entity:floorOn().dragMultiplier)
				end
			elseif grounded then
				drag = f32(drag * floor.dragMultiplier)
			end
			entity.drag = f32(f32(drag * entity.dragMultiplier) * rules.dragMultiplier)

			-- What follows may do anything to the unit: what stands under it, an enemy's camp, its controller.
			if entity.team ~= rules.waveTeam and rules.waves and state:hasSpawns() then
				parts.shoved(entity)
			end
			-- it may have drowned just now
			if entity.dead or entity.health <= 0 then
				parts.falls(entity)
			end
			local build = tile.build
			if build ~= nil then
				build:unitOnAny(entity)
				if entity.elevation < GROUNDED and not plan.hovers then
					if tile.build ~= nil then
						tile.build:unitOn(entity)
					end
					if floor.damageTaken > 0 then
						entity:damageContinuous(floor.damageTaken)
					end
				end
			elseif grounded and not plan.hovers and floor.damageTaken > 0 then
				entity:damageContinuous(floor.damageTaken)
			end

			-- kill entities on tiles that are solid to them
			local stuck
			if build == nil and not able and plan.held ~= ASKS then
				stuck = plan.held == WALLS
					and elevation < FLYING
					and (tile.blockField.solid or tile.floorField.solid or tile.build ~= nil and tile:solid())
			else
				local solidity = entity:solidity()
				stuck = solidity ~= nil and solidity(entity:tileX(), entity:tileY())
			end
			if stuck then
				--boost if possible
				if plan.boosts then
					entity.elevation = 1
				else
					entity:kill()
				end
			end

			if not entity.dead then
				if crowded then
					decide(entity, entity.controller, delta, turn)
				else
					entity.controller:updateUnit()
				end
			end
			if entity.controller.isValidController ~= always and not entity.controller:isValidController() then
				entity:resetController()
			end
			if entity.spawnedByCore and not entity:isPlayer() and not entity.dead then
				call().unitDespawn(entity)
			end
		end
		--#endregion

		if plan.swims then
			all.WaterMove.update(entity)
		end
		if entity.mounts[1] ~= nil then
			arms(entity, delta, headless)
		end
		group.indexField += 1
	end
	table.clear(plain)
end

return Ranks
