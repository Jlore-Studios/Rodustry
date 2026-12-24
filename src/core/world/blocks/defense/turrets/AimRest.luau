--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Turrets that are passed over while they aim. In a fight most updates of a turret find the target that it had, reload a little and turn
-- after it. Nothing comes of that until it has reloaded, or its timer has it look for a target again: how long that takes is known. So on a
-- server Groups.build passes over it until then (src/core/entities/Idle.luau). catchUp makes up for it to the bit, by where the target
-- was in each tick (src/core/entities/Marks.luau).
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
local Num = require("../../../../java/Num")
local Sized = require("../../../../entities/Sized")
local Time = require("../../../../arc/util/Time")
local Vars = require("../../../../Vars")

local f32 = Num.f32

local AimRest = {}

-- Fewer ticks aren't worth it.
local LEAST = 2
-- More than what rounding makes of a sum of reloads.
local ROUNDING = 0.01
local IDLE, MARKS = Idle.KEPT, Marks.KEPT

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
		or self.reloadCounter >= block.reload
		or self.queuedBullets ~= 0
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
	if
		not (of ~= nil and of.UnitComp and not of.BlockUnitComp and target.type.targetable)
		or target.dead
		or not target.added
		or not isPlain(getmetatable(self), turret)
		or Time.delta < Marks.SHORTEST
	then
		return
	elseif not Marks.follow(idle.marked, self, target) then
		return
	end
	local scale, efficiency = self.timeScale, self.efficiency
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
		or not self:hasAmmo()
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

-- Whether a turret that has turned all the way after its target does so in each of those passes: then how it is turned in the last ones
-- goes by nothing but where the target is in them. That holds if its aim turns by less than `most` radians from one pass to the next.
--
-- It aims at P + D * (t + w), where P is where the target is, D its speed, w the delay of the first shot, and t how long the bullet, whose
-- speed is v, takes to get there: |P + D * (t + w) - S| = v * t. With q = P + D * w - S and |D| <= v / 2, t lies between |q| / 1.5v and
-- 2|q| / v. If P and D change by dP and dD, then by the derivative of that equation the point moves by 2 * (|dq| + t * |dD|) at most, seen
-- from v * t away. So the aim turns by 3 * |dq| / |q| + 2 * |dD| / v at most, with |dq| <= |dP| + w * |dD|.
local function stays(
	self: any,
	mark: Marks.Mark,
	ammo: any,
	most: number,
	delta: number,
	from: number,
	to: number
): boolean
	local block, steps, jolts = self.block, mark.steps, mark.jolts
	local step, jolt = 0, 0
	for pass = from + 1, to do
		local slot = pass % MARKS + 1
		if steps[slot] > step then
			step = steps[slot]
		end
		if jolts[slot] > jolt then
			jolt = jolts[slot]
		end
	end
	local delayed = if block.accurateDelay and not block.moveWhileCharging then block.shoot.firstShotDelay else 0
	local passes, v = to - from, ammo.speed
	local slot = to % MARKS + 1
	local dx, dy = mark.xs[slot] - self.x, mark.ys[slot] - self.y
	-- `delta` is the last tick's
	local speedX, speedY = mark.deltaXs[slot] / delta, mark.deltaYs[slot] / delta
	local fastest = math.sqrt(speedX * speedX + speedY * speedY) + jolt * passes
	if v < 0.1 or fastest > v / 2 then
		return false
	end
	local nearest = math.sqrt(dx * dx + dy * dy) - (passes + 1) * step - delayed * fastest
	return nearest > 1 and 3 * (step + delayed * jolt) / nearest + 2 * jolt / v < most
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

	-- one after the other, since each goes on from where the last one left it
	local now, targetPos = Time.delta, self.targetPos
	local reloaded, rotation, turned, targetRot = self.reloadCounter, self.rotationField, 0, 0
	local multiplier, rotateSpeed, shortest = ammo.reloadMultiplier, block.rotateSpeed, math.huge
	for pass = from + 1, to do
		local own = f32(deltas[pass % IDLE + 1] * scale)
		reloaded = f32(reloaded + f32(f32(own * multiplier) * efficiency))
		shortest = math.min(shortest, own)
	end
	local first = from + 1
	if
		self.onto
		and to - first >= 2
		and stays(self, mark, ammo, 0.9 * math.rad(rotateSpeed * shortest * potential), deltas[to % IDLE + 1], from, to)
	then
		first = to - 1
	end
	for pass = first, to do
		local delta, slot = deltas[pass % IDLE + 1], pass % MARKS + 1
		local own = f32(delta * scale)
		past.x, past.y, past.deltaX, past.deltaY = mark.xs[slot], mark.ys[slot], mark.deltaXs[slot], mark.deltaYs[slot]
		Time.delta = delta
		self:targetPosition(past, ammo)
		targetRot, turned = self:angleTo(targetPos), rotation
		rotation = if pass == first and first > from + 1
			then targetRot
			else Angles.moveToward(rotation, targetRot, f32(f32(rotateSpeed * own) * potential))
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
	local size = if target.hitSize ~= nil then f32(Sized.hitSize(target) / f32(1.9)) else 0
	self.wasShooting = Angles.angleDist(rotation, targetRot) < block.shootCone
		and self:within(past, f32(self:range() + size))
end

return AimRest
