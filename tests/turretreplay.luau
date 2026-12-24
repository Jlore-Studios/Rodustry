--!strict
-- Rodustry: original file (GPL-3.0).
-- What the specs that replay the turrets share (tools/extract/VectorsDefenseTurrets.java, which has the same probes):
-- the gunner that stands in for a turret's unit, the foes that move around it, and the rows that say how it stands.

local replay: any = require("./defensereplay")
local Color: any = require("../src/core/arc/graphics/Color")
local Core: any = require("../src/core/arc/Core")
local EventType: any = require("../src/core/game/EventType")
local Events: any = require("../src/core/arc/Events")
local ItemTurret: any = require("../src/core/world/blocks/defense/turrets/ItemTurret")
local LAccess: any = require("../src/core/logic/LAccess")
local Groups: any = require("../src/core/gen/Groups")
local Mathf: any = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Team: any = require("../src/core/game/Team")
local Time: any = require("../src/core/arc/util/Time")
local UnitTypes: any = require("../src/core/content/UnitTypes")
local Vars: any = require("../src/core/Vars")

local f32 = Num.f32
local int, S, row, call = replay.int, replay.S, replay.row, replay.call
local put, inp, indexed = replay.put, replay.inp, replay.indexed
local probeEffect, probeSound, probeBulletType = replay.probeEffect, replay.probeSound, replay.probeBulletType

-- CALL rows of the turrets' own, past the buildings'.
local HANDLE, MOVER, DAMAGE, APPLY, PULL = 40, 41, 42, 43, 44

--#region the turret's unit

local BlockUnit: any = {}
BlockUnit.__index = BlockUnit

function BlockUnit.isPlayer(self: any): boolean
	return self.player
end
function BlockUnit.setTile(self: any, tile: any)
	self.tile = tile
	self.maxHealth = tile.block.health
	self.health = tile.health
	self.hitSize = f32(f32(tile.block.size * 8) * f32(0.7))
	self.x, self.y = tile.x, tile.y
end
function BlockUnit.setTeam(self: any, team: any)
	self.team = team
end

local function gunner(): any
	return setmetatable({
		player = false,
		team = Team.sharded,
		rotation = 0,
		ammo = 0,
		aimX = 0,
		aimY = 0,
		isShooting = false,
		hitSize = 0,
	}, BlockUnit)
end

--#endregion

--#region foes

local foes: { any } = {}

local function foe(unitType: any, ground: boolean, missile: boolean): any
	local unit = replay.unitOf(unitType, Team.crux)
	unit.components = table.freeze({
		EntityComp = true,
		PosComp = true,
		TeamComp = true,
		HealthComp = true,
		HitboxComp = true,
		UnitComp = true,
		TimedKillComp = if missile then true else nil,
	})
	unit.deltaX, unit.deltaY = 0, 0
	unit.maxHealth = unitType.health
	unit.valid, unit.seen, unit.hidden = true, true, false
	unit.isGrounded = function(): boolean
		return ground
	end
	unit.isValid = function(self: any): boolean
		return self.valid
	end
	unit.targetable = function(self: any): boolean
		return self.seen
	end
	unit.checkTarget = function(_self: any, air: boolean, onGround: boolean): boolean
		return if ground then onGround else air
	end
	unit.damageContinuousPierce = function(_self: any, amount: number)
		call(DAMAGE, amount)
	end
	unit.apply = function(_self: any, effect: any, duration: number)
		call(APPLY, int(effect.id), duration)
	end
	unit.impulseNet = function(_self: any, v: any)
		call(PULL, v.x, v.y)
	end
	unit.inFogTo = function(self: any): boolean
		return self.hidden
	end
	table.insert(foes, unit)
	return unit
end

-- Moves the foes, and puts the ones still there in their team's tree.
local function field(i: number)
	for k, unit in foes do
		k -= 1
		if i % 45 == k * 9 then
			local angle = inp:random(360)
			local far = inp:random(20, 150)
			unit:set(f32(160 + f32(Mathf.cosDeg(angle) * far)), f32(160 + f32(Mathf.sinDeg(angle) * far)))
			unit.deltaX = inp:range(1.5)
			unit.deltaY = inp:range(1.5)
		end
		unit.valid = i % 60 < 55
		unit.seen = (i + k * 7) % 50 > 3
		unit.hidden = (i + k * 11) % 80 < 5
		unit.x = f32(unit.x + unit.deltaX)
		unit.y = f32(unit.y + unit.deltaY)
	end
	local data = Team.crux:data()
	data.unitTree = nil
	for _, unit in foes do
		data:tree():insert(unit)
	end
	Vars.state.teams.present:clear()
	Vars.state.teams.present:add(data)
end

local function which(target: any): any
	if target == nil then
		return int(-1)
	end
	local k = table.find(foes, target)
	if k ~= nil then
		return int(k - 1)
	end
	k = table.find(indexed, target)
	return int(if k ~= nil then 99 + k else 200 + target.tile.x)
end

--#endregion

--#region turrets

-- What a turret's probe answers: whether its team cheats, and the heat it is given.
local given = { cheats = false, heat = 0 }

local PROBE = {
	handleBullet = function(_self: any, _bullet: any, x: number, y: number, angle: number)
		call(HANDLE, x, y, angle)
	end,
	cheating = function(): boolean
		return given.cheats
	end,
	calculateHeat = function(): number
		return given.heat
	end,
}

-- A build of the block at 160, 160 with a gunner. probe is what it answers itself, else PROBE.
local function made(block: any, probe: any?): any
	local before = UnitTypes.block
	-- UnitType.create is the units lane's. Java's building asks for its unit as it is made.
	UnitTypes.block = { create = gunner }
	local ok, build = pcall(function(): any
		local rand = Mathf.rand
		local a, b = rand:getState(0)
		local c, d = rand:getState(1)
		local out = put(block, Team.sharded, 160, 160, table.clone(probe or PROBE))
		if out.unitId ~= nil then
			-- It took the random numbers that a real unit takes, three, and nothing else. This one takes none.
			local now, high = rand:getState(1)
			rand:setState(a, b, c, d)
			for _ = 1, 3 do
				rand:nextFloat()
			end
			local after, top = rand:getState(1)
			assert(now == after and high == top, "a turret takes three random numbers")
			rand:setState(a, b, c, d)
			out:ownUnit()
		end
		return out
	end)
	UnitTypes.block = before
	if not ok then
		error(build, 0)
	end
	return build
end

-- Everything as each scenario starts with it.
local function fresh(seed: number)
	table.clear(foes)
	table.clear(indexed)
	Mathf.rand:setSeed(seed)
	Time.clear()
	Time.setInternalTime(0)
end

local function ready(block: any, seed: number, probe: any?): any
	given.cheats, given.heat = false, 0
	local build = made(block, probe)
	fresh(seed)
	return build
end

-- What a turret without a unit starts with.
local function bare(block: any, seed: number): any
	local build = put(block, Team.sharded, 160, 160)
	fresh(seed)
	return build
end

local function ammoType(speed: number, damage: number, range: number): any
	local out = probeBulletType()
	local create = out.create
	out.create = function(self: any, owner: any, team: any, x: any, y: any, angle: any, ...: any)
		local damageIn, velocityScl, lifetimeScl, data, mover, aimX, aimY = ...
		if mover ~= nil then
			call(MOVER)
		end
		return create(
			self,
			owner,
			owner,
			team,
			x,
			y,
			angle,
			damageIn,
			velocityScl,
			lifetimeScl,
			data,
			mover,
			aimX,
			aimY,
			nil
		)
	end
	out.speed, out.damage, out.range = f32(speed), damage, range
	out.shootEffect, out.smokeEffect, out.chargeEffect = probeEffect(10), probeEffect(11), probeEffect(12)
	out.hitColor = Color.valueOf("12345678")
	return out
end

local function dressed(block: any): any
	block.ammoUseEffect = probeEffect(13)
	block.coolEffect = probeEffect(14)
	block.shootSound = probeSound()
	block.chargeSound = probeSound()
	block.loopSound = probeSound()
	block.loopSoundVolume = f32(0.8)
	return block
end

local function tick()
	Time.delta = inp:random(0.5, 2)
	Time.update()
end

local function state(b: any)
	local unit = b:ownUnit()
	row(
		S,
		which(b.target),
		b.rotationField,
		int(b.rotation),
		b.reloadCounter,
		b.shootWarmup,
		b.warmupHold,
		b.curRecoil,
		b.heat,
		b.charge,
		b.recoilOffset.x,
		b.recoilOffset.y,
		b.targetPos.x,
		b.targetPos.y
	)
	row(
		S,
		int(b.totalAmmo),
		int(b.ammo.size),
		b.isShootingField,
		b.wasShooting,
		int(b.totalShots),
		int(b.barrelCounter),
		int(b.queuedBullets),
		b.logicControlTime,
		b.activationTimer,
		b.heatReq,
		unit.aimX,
		unit.aimY,
		unit.rotation,
		unit.ammo,
		unit.hitSize
	)
	row(
		S,
		int(b:status().ordinal),
		b:isActive(),
		b:shouldConsume(),
		b:canConsume(),
		b:logicControlled(),
		b:controlled(),
		int(unit.team.id)
	)
	if b.curRecoils ~= nil then
		for _, r in b.curRecoils do
			row(S, r)
		end
	end
end

local SENSED = { "ammo", "ammoCapacity", "rotation", "shootX", "shootY", "shooting", "progress", "health", "heat" }

local function asked(b: any)
	row(
		S,
		b:range(),
		b:minRange(),
		b:trackingRange(),
		b:fogRadius(),
		b:estimateDps(),
		int(b:status().ordinal),
		b:isActive(),
		b:isShooting(),
		b:shouldConsume(),
		b:canConsume(),
		b:warmup(),
		b:drawrot(),
		b:buildRotation(),
		b:progress(),
		b:getAmmoFraction(),
		b:canControl(),
		b:isControlled(),
		b:shouldAutoTarget(),
		b:activeSoundVolume(),
		b:shouldActiveSound(),
		b:charging()
	)
	local values = {}
	for _, name in SENSED do
		table.insert(values, b:sense(LAccess[name]))
	end
	row(S, table.unpack(values))
	b:ownUnit().team = Team.derelict
	row(S, b:unit() == b.unitField, int(b:unit().team.id), b:unit().maxHealth, int(b:version()))
end

local function efficient(b: any, i: number)
	b.potentialEfficiency = if i % 50 < 44 then 1 else 0
	b.efficiency = f32(b.potentialEfficiency * inp:random(f32(0.6), 1))
	b.enabled = i % 70 < 66
end

local function item(name: string, ammo: { any }): any
	local block = dressed(ItemTurret.new(name))
	block.health = 400
	block:ammo(ammo)
	return block
end

local function run(b: any, steps: number, feed: { any }, extra: (number) -> ())
	for i = 0, steps - 1 do
		tick()
		field(i)
		efficient(b, i)
		if i % 4 == 1 then
			local fed = feed[(i // 4) % #feed + 1]
			local takes = b:acceptItem(nil, fed)
			row(S, takes)
			if takes then
				b:handleItem(nil, fed)
			end
		end
		extra(i)
		b:updateTile()
		state(b)
		if i % 10 == 5 then
			asked(b)
		end
	end
end

local TRIGGERS = { "turretCool", "flameAmmo", "resupplyTurret" }

local function scenario(file: string, name: string, seed: number, body: () -> ())
	local raw, present = Time.getInternalTime(), nil
	local bullets = Groups.bullet
	local audio = Core.audio
	Core.audio = {
		set = function(_: any, id: number, pan: number, volume: number)
			call(replay.VOICE, int(id), pan, volume)
		end,
		stop = function(_: any, id: number)
			call(replay.STOP, int(id))
		end,
	}
	local listeners = {}
	for _, key in TRIGGERS do
		local trigger = EventType.Trigger[key]
		local function heard()
			call(replay.TRIGGER, int(trigger.ordinal))
		end
		Events.on(trigger, heard)
		table.insert(listeners, { trigger, heard })
	end
	-- Java's clock stood at 0: an earlier spec's world may have left it later, and a building's status tells the time.
	local ticks = Vars.state.tick
	Vars.state.tick = 0
	local ok, err = pcall(replay.scenario, file, name, seed, function()
		present = Vars.state.teams.present:copy()
		body()
	end)
	for _, pair in listeners do
		Events.remove(pair[1], pair[2])
	end
	Time.clear()
	Time.setInternalTime(raw)
	Team.crux:data().unitTree = nil
	Vars.state.teams.present:clear()
	if present ~= nil then
		Vars.state.teams.present:addAll(present)
	end
	Vars.state.tick = ticks
	Vars.state.rules.fog = false
	Vars.state.rules.blockDamageMultiplier = 1
	Groups.bullet = bullets
	Core.audio = audio
	table.clear(foes)
	table.clear(indexed)
	if not ok then
		error(err, 0)
	end
end

local function crux(block: any, x: number, y: number): any
	local b = put(block, Team.crux, x, y)
	table.insert(indexed, b)
	return b
end

--#endregion

return {
	bare = bare,
	ammoType = ammoType,
	asked = asked,
	crux = crux,
	dressed = dressed,
	efficient = efficient,
	field = field,
	foe = foe,
	foes = foes,
	given = given,
	HANDLE = HANDLE,
	item = item,
	made = made,
	MOVER = MOVER,
	PROBE = PROBE,
	ready = ready,
	run = run,
	scenario = scenario,
	state = state,
	tick = tick,
	which = which,
}
