--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Turrets that are passed over while they aim. In a fight most updates of a turret find the target that it had, reload a little and turn
-- after it. Nothing comes of that until it has reloaded, or its timer has it look for a target again: how long that takes is known. So on a
-- server Groups.build passes over it until then (src/core/entities/Idle.luau). catchUp makes up for it to the bit, by where the target
-- was in each tick (src/core/entities/Marks.luau). A building that it aims at was where it is.
--
-- `after` is called at the end of an update. The turret rests from its second update with the same target on: the first one consumed as a
-- turret without a target does. What wakes it before its time, besides what wakes any building: its target dies, leaves or changes its team, its ammo,
-- its liquid or its power changes, or somebody else controls it.
--
-- Whoever reads how a turret is turned, reloaded or warmed up calls Idle.settled first. A client draws all of that in each frame,
-- so there none of them rests.
local Angles = require("../../../../arc/math/Angles")
local Idle = require("../../../../entities/Idle")
local Marks = require("../../../../entities/Marks")
local Mathf = require("../../../../arc/math/Mathf")
local Sized = require("../../../../entities/Sized")
local Time = require("../../../../arc/util/Time")
local Vars = require("../../../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local AimRest = {}

-- Off, nobody begins to rest this way, and those that do go on to its end: for a comparison in one running world.
AimRest.on = true

-- Fewer ticks aren't worth it.
local LEAST = 2
-- More than what rounding makes of a sum of reloads.
local ROUNDING = 0.01
local IDLE, MARKS, SMOOTH = Idle.KEPT, Marks.KEPT, Marks.SMOOTH

-- What an update calls that a class may have its own way of: then catchUp wouldn't know it.
local METHODS = {
	"updateTile",
	"validateTarget",
	"targetPosition",
	"turnToTarget",
	"shouldTurn",
	"handleReload",
	"updateReload",
	"updateCooling",
	"baseReloadSpeed",
	"updateShooting",
	"charging",
	"canConsume",
	"canHeal",
	"shouldConsume",
	"updateEfficiencyMultiplier",
	"delta",
	"within",
	"angleTo",
}
-- By class: whether it has none of its own.
local plain: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function isPlain(class: any, turret: any): boolean
	local known = plain[class]
	if known == nil then
		known = true
		for _, name in METHODS do
			known = known and class[name] == turret[name]
		end
		plain[class] = known
	end
	return known
end

-- The target as it was in a tick, for the turret's own methods to aim at.
local past: any = { components = { HitboxComp = true }, x = 0, y = 0, deltaX = 0, deltaY = 0 }
function past.getX(self: any): number
	return self.x
end
function past.getY(self: any): number
	return self.y
end

-- After an update of a turret, whose class is under `turret` (TurretBuild).
function AimRest.after(self: any, turret: any)
	local target, block, unit = self.target, self.block, self.unitField
	if
		target == nil
		or unit == nil
		or not AimRest.on
		or self.reloadCounter >= block.reload
		or (self.queuedBullets ~= 0 and not block.reloadWhileCharging)
		or not self.isShootingField
		or not Vars.headless
		or self.logicControlTime > 0
		or self.activationTimer > 0
		or not Idle.turn(self)
	then
		return
	end
	local idle = Idle.current()
	-- with Idle.check one that rests is updated all the same
	if idle.untils[idle.at :: number] > 0 then
		return
	end
	local of = target.components
	local there = false
	if of == nil then
		return
	elseif of.BuildingComp then
		-- a wall isn't in Groups.build, as it has no updates
		there = target.tile.build == target
	elseif of.UnitComp and not of.BlockUnitComp then
		there = target.added and target.type.targetable
	end
	if not there or target.dead or not isPlain(getmetatable(self), turret) or Time.delta < Marks.SHORTEST then
		return
	elseif not Marks.follow(idle.marked, self, target) then
		return
	end
	local scale, efficiency, ammo = self.timeScale, self.efficiency, self.ammo
	if
		not (efficiency > 0)
		or not self.enabled
		or scale < 1
		or (scale ~= 1 and self.power ~= nil)
		or block.alwaysShooting
		or block.targetHealing
		or block.heatRequirement > 0
		or self.soundLoop ~= nil
		or unit:isPlayer()
		-- hasAmmo would put another kind first, which upstream does no sooner than in the next update: what comes until then goes by the order
		or (ammo.size >= 2 and ammo.items[ammo.size].amount < block.ammoPerShot)
		or not self:hasAmmo()
		-- another kind than before the shot, with another range: its next update tells the fog
		or (Vars.state.rules.fog and self:peekAmmo().rangeChange ~= self.lastRangeChange)
		-- the last of it may have gone in this update
		or (block.coolant ~= nil and (self.optionalEfficiency > 0 or block.coolant:efficiency(self) > 0))
	then
		return
	end
	local ticks = math.min(
		(block.reload - self.reloadCounter) / (scale * self:peekAmmo().reloadMultiplier * efficiency) - ROUNDING,
		Idle.left(self, block.timerTarget, block.newTargetInterval),
		(MARKS - 2) * Marks.SHORTEST
	)
	if ticks >= LEAST and Idle.steady(self) > 0 then
		self.onto = self:angleTo(self.targetPos) == self.rotationField
		Idle.rest(self, ticks)
	end
end

-- Mathf.approachDelta(from, to, speed) in each of those passes.
local function approaches(idle: Idle.Idle, from: number, to: number, speed: number, first: number, last: number): number
	local deltas = idle.deltas
	for pass = first + 1, last do
		if from == to then
			break
		end
		from = Mathf.approach(from, to, f32(deltas[pass % IDLE + 1] * speed))
	end
	return from
end

-- Whether a turret has turned all the way after its target by its update in the pass `to`. It turns by `turn` radians in each. `onto` says
-- that it had in the pass `from`. If not, it was then `last` radians from where it aims in the pass `to`. It is a bound: if this says no,
-- it may have all the same.
--
-- It aims at P + D * (t + w), where P is where the target is, D its speed, w the delay of the first shot, and t how long the bullet, whose
-- speed is v, takes to get there: |P + D * (t + w) - S| = v * t. With q = P + D * w - S and |D| <= v / 2, t lies between |q| / 1.5v and
-- 2|q| / v. If P and D change by dP and dD, then by the derivative of that equation the point moves by 2 * (|dq| + t * |dD|) at most, seen
-- from v * t away. So the aim turns by 3 * |dq| / |q| + 2 * |dD| / v at most, with |dq| <= |dP| + w * |dD|.
local function arrives(
	self: any,
	mark: Marks.Mark,
	ammo: any,
	turn: number,
	from: number,
	to: number,
	onto: boolean,
	last: number
): boolean
	local block, ways, sways = self.block, mark.ways, mark.sways
	local slot, was = to % MARKS + 1, from % MARKS + 1
	local way, sway = ways[slot] - ways[was], sways[slot] - sways[was]
	-- at most, in any of them
	local speed = mark.speeds[slot] + sway
	local delayed, v = 0, ammo.speed
	if not block.predictTarget or v < 0.01 then
		-- then it aims at the target itself
		v, speed = math.huge, 0
	elseif block.accurateDelay and not block.moveWhileCharging then
		delayed = block.shoot.firstShotDelay
	end
	if v < 0.1 or speed > v / 2 then
		return false
	end
	local dx, dy = mark.xs[slot] - self.x, mark.ys[slot] - self.y
	local nearest = math.sqrt(dx * dx + dy * dy) - way - delayed * speed
	if nearest < 1 then
		return false
	end
	local byStep, byJolt = 3 / nearest, 3 * delayed / nearest + 2 / v
	local left = if onto then 0 else last + way * byStep + sway * byJolt
	if mark.rough <= from then
		-- none of them turns it by more than this
		local aim = SMOOTH * byStep + SMOOTH / 50 * byJolt
		if aim < turn and left <= (to - from) * (turn - aim) then
			return true
		end
	end
	for pass = from + 1, to do
		slot, was = pass % MARKS + 1, slot
		if pass == from + 1 then
			was = from % MARKS + 1
		end
		left = math.max(left + (ways[slot] - ways[was]) * byStep + (sways[slot] - sways[was]) * byJolt - turn, 0)
	end
	return left == 0
end

-- Sets the turret's targetPos as in this pass, and returns its delta.
local function aimAt(self: any, idle: Idle.Idle, mark: Marks.Mark, ammo: any, pass: number): number
	local delta, slot = idle.deltas[pass % IDLE + 1], pass % MARKS + 1
	past.x, past.y, past.deltaX, past.deltaY = mark.xs[slot], mark.ys[slot], mark.deltaXs[slot], mark.deltaYs[slot]
	-- the caller puts it back
	Time.delta = delta
	self:targetPosition(past, ammo)
	return delta
end

-- What the updates of the passes from + 1 to `to` would have made of a turret that rests with a target.
function AimRest.catchUp(self: any, idle: Idle.Idle, from: number, to: number)
	local block, unit, target = self.block, self.unitField, self.target
	local deltas, mark = idle.deltas, target.mark :: Marks.Mark
	local scale, efficiency, potential = self.timeScale, self.efficiency, self.potentialEfficiency
	local ammo = self:peekAmmo()

	self.warmupHold = f32(1 - f32(deltas[to % IDLE + 1] / block.warmupMaintainTime))
	local warmupSpeed = f32(block.shootWarmupSpeed * efficiency)
	if self.shootWarmup ~= 1 then
		self.shootWarmup = if block.linearWarmup
			then approaches(idle, self.shootWarmup, 1, warmupSpeed, from, to)
			else Idle.lerps(idle, self.shootWarmup, 1, warmupSpeed, from, to)
	end
	if self.curRecoil ~= 0 then
		self.curRecoil = approaches(idle, self.curRecoil, 0, f32(1 / block.recoilTime), from, to)
	end
	for i = 1, block.recoils do
		self.curRecoils[i] = approaches(idle, self.curRecoils[i], 0, f32(1 / block.recoilTime), from, to)
	end
	if self.heat ~= 0 then
		self.heat = approaches(idle, self.heat, 0, f32(1 / block.cooldownTime), from, to)
	end

	local charging = self:charging()
	if charging then
		self.charge = approaches(idle, self.charge, 1, f32(1 / block.shoot.firstShotDelay), from, to)
	end

	-- one after the other, since each goes on from where the last one left it
	local now, targetPos = Time.delta, self.targetPos
	local reloaded, rotation, turned, targetRot = self.reloadCounter, self.rotationField, 0, 0
	local multiplier, rotateSpeed, shortest = ammo.reloadMultiplier, block.rotateSpeed, math.huge
	if
		from >= idle.uneven
		and scale == 1
		and efficiency == 1
		and multiplier * 256 % 1 == 0
		and reloaded * 256 % 1 == 0
		and reloaded + multiplier < 8192
	then
		-- a float holds each of these sums as it is
		reloaded += multiplier * (idle.sums[to % IDLE + 1] - idle.sums[from % IDLE + 1])
		shortest = 1
	else
		for pass = from + 1, to do
			local own = f32(deltas[pass % IDLE + 1] * scale)
			reloaded = f32(reloaded + f32(f32(own * multiplier) * efficiency))
			shortest = math.min(shortest, own)
		end
	end
	-- A turret that turns faster than its aim does gets all the way after it, and from then on is so in each pass. So if the last pass but
	-- one is surely later than that, how it is turned goes by nothing but the target in these two. If that can't be said from the start,
	-- it may be once it is there.
	local pass, before = from + 1, to - 1
	-- less than it does, for what rounding makes of it
	local turn, aimed, asked = 0.9 * math.rad(rotateSpeed * shortest * potential), 0, true
	if mark.still then
		-- where targetPosition has it aim at what doesn't move
		targetPos:set(target.x, target.y)
		past.x, past.y = target.x, target.y
	end
	if charging and not block.moveWhileCharging then
		-- it aims, and doesn't turn
		if not mark.still then
			aimAt(self, idle, mark, ammo, to)
		end
		targetRot, turned = self:angleTo(targetPos), rotation
		pass = to + 1
	elseif mark.still then
		targetRot = self:angleTo(targetPos)
		for each = pass, to do
			turned = rotation
			local step = f32(f32(rotateSpeed * f32(deltas[each % IDLE + 1] * scale)) * potential)
			if rotation == targetRot and step > 0 then
				break
			end
			rotation = Angles.moveToward(rotation, targetRot, step)
		end
		pass = to + 1
	elseif before - pass >= 1 then
		aimAt(self, idle, mark, ammo, before)
		aimed = self:angleTo(targetPos)
		if arrives(self, mark, ammo, turn, from, before, self.onto, math.rad(Angles.angleDist(rotation, aimed))) then
			pass, rotation = to, aimed
		else
			asked = false
		end
	end
	while pass <= to do
		local own = f32(aimAt(self, idle, mark, ammo, pass) * scale)
		targetRot, turned = self:angleTo(targetPos), rotation
		rotation = Angles.moveToward(rotation, targetRot, f32(f32(rotateSpeed * own) * potential))
		if not asked and rotation == targetRot and pass >= mark.rough and before - pass >= 2 then
			asked = true
			if arrives(self, mark, ammo, turn, pass, before, true, 0) then
				pass, rotation = before, aimed
			end
		end
		pass += 1
	end
	Time.delta = now
	self.reloadCounter, self.rotationField = reloaded, rotation
	self.onto = rotation == targetRot

	-- What an update does before it turns goes by where the one before left it.
	unit.rotation = turned
	if block.rotate then
		self.rotation = Mathf.modInt(Mathf.round(f32(turned / 90)), 4)
	end
	self.recoilOffset:trns(turned, f32(-Mathf.pow(self.curRecoil, block.recoilPow) * block.recoil))
	unit.aimX, unit.aimY = targetPos.x, targetPos.y
	local size = if target.hitSize ~= nil then f32((mark.still or Sized.hitSize(target)) / f32(1.9)) else 0
	self.wasShooting = Angles.angleDist(rotation, targetRot) < block.shootCone
		and self:within(past, f32(self:range() + size))
end

return AimRest
