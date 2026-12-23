--!strict
-- Rodustry: original file (GPL-3.0).
-- StatusComp and ShieldComp (src/core/entities/comp), with HealthComp under them and the base effects' reactions
-- (src/core/content/StatusEffects.luau): random sequences of effects, damage, floors and updates on a unit, replayed
-- from Java's (tools/extract/VectorsBullets.java, bullets-status.json), its whole state compared to the bit after
-- each step.

local assert = require("../../../assert")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local HealthComp = require("../../../../src/core/entities/comp/HealthComp")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Pools = require("../../../../src/core/arc/util/pooling/Pools")
local Rules = require("../../../../src/core/game/Rules")
local ShieldComp = require("../../../../src/core/entities/comp/ShieldComp")
local StatusComp = require("../../../../src/core/entities/comp/StatusComp")
local StatusEntry = require("../../../../src/core/entities/units/StatusEntry")
local Team = require("../../../../src/core/game/Team")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")

local float = Num.intBitsToFloat

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

-- A unit of the three components, merged as a unit's class merges them: update runs health, shield and status in that
-- order, and ShieldComp's damage methods replace HealthComp's.
local TestUnit: any = {}
TestUnit.__index = TestUnit
for _, comp in { HealthComp, ShieldComp, StatusComp } :: { any } do
	for name, value in comp do
		if type(value) == "function" then
			TestUnit[name] = value
		end
	end
end

function TestUnit.update(self: any)
	HealthComp.update(self)
	ShieldComp.update(self)
	StatusComp.update(self)
	-- UnitComp.update's, after them: a grounded unit takes its floor's damage.
	if self:isGrounded() and not self.type.hovering and self.floor.damageTaken > 0 then
		self:damageContinuous(self.floor.damageTaken)
	end
end

function TestUnit.isGrounded(self: any): boolean
	return self.elevation < Num.f32(0.001)
end

function TestUnit.floorOn(self: any): any
	return self.floor
end

function TestUnit.bounds(self: any): number
	return Num.f32(self.type.hitSize * 2)
end

-- UnitComp's kill asks the server to kill the unit by its id, which finds nothing: neither unit is in a group.
function TestUnit.kill(_self: any) end

local function newUnit(fields: { [string]: any }): any
	local self = setmetatable({}, TestUnit) :: any
	for _, comp in { HealthComp, ShieldComp, StatusComp } :: { any } do
		for name, value in comp.fields do
			self[name] = value
		end
	end
	for _, fresh in StatusComp.component.fresh do
		self[fresh.name] = fresh.make()
	end
	for name, value in fields do
		self[name] = value
	end
	return self
end

local DAMAGE: { (any, number, boolean) -> () } = {
	function(u, amount)
		u:damage(amount)
	end,
	function(u, amount)
		u:damage(amount)
	end,
	function(u, amount, effectful)
		u:damage(amount, effectful)
	end,
	function(u, amount)
		u:damagePierce(amount)
	end,
	function(u, amount, effectful)
		u:damagePierce(amount, effectful)
	end,
	function(u, amount, effectful)
		u:damageArmorMult(amount, Num.f32(0.7), effectful)
	end,
	function(u, amount)
		u:damageContinuous(amount)
	end,
	function(u, amount)
		u:damageContinuousPierce(amount)
	end,
	function(u, amount)
		u:heal(amount)
	end,
}

local DYNAMIC: { (any, number) -> () } = {
	function(u, value)
		u:statusSpeed(value)
	end,
	function(u, value)
		u:statusDamageMultiplier(value)
	end,
	function(u, value)
		u:statusReloadMultiplier(value)
	end,
	function(u, value)
		u:statusMaxHealth(Num.f32(value * 100))
	end,
	function(u, value)
		u:statusBuildSpeed(value)
	end,
	function(u, value)
		u:statusDrag(value)
	end,
	function(u, value)
		u:statusArmor(Num.f32(value - 1))
	end,
}

local STATE = {
	"health",
	"shield",
	"hitTime",
	"shieldAlpha",
	"dead",
	"speedMultiplier",
	"damageMultiplier",
	"healthMultiplier",
	"reloadMultiplier",
	"buildSpeedMultiplier",
	"dragMultiplier",
	"armorOverride",
	"disarmed",
}

local function bit(x: boolean): number
	return if x then 1 else 0
end

local function state(u: any, triggers: number): { any }
	local out: { any } = {}
	for i, name in STATE do
		local value = u[name]
		out[i] = if type(value) == "boolean" then bit(value) else Num.floatToRawIntBits(value)
	end
	local entries = {}
	for _, e in u.statuses do
		table.insert(entries, { e.effect.id, Num.floatToRawIntBits(e.time), Num.floatToRawIntBits(e.damageTime) })
	end
	table.insert(out, entries)
	local bits = {}
	local i = u:statusBits():nextSetBit(0)
	while i >= 0 do
		table.insert(bits, i)
		i = u:statusBits():nextSetBit(i + 1)
	end
	table.insert(out, bits)
	local color = u:statusColor()
	table.insert(out, Num.floatToRawIntBits(color.r))
	table.insert(out, Num.floatToRawIntBits(color.g))
	table.insert(out, Num.floatToRawIntBits(color.b))
	table.insert(out, triggers)
	return out
end

local function replay()
	local triggers = 0
	local function count()
		triggers += 1
	end
	Events.run(EventType.Trigger.blastFreeze, count)
	Events.run(EventType.Trigger.shock, count)
	local dagger = Vars.content:unit("dagger")
	local immunities = dagger.immunities

	local cases = json.decode(fs.readFile("data/upstream/vectors/bullets-status.json"))
	local steps = 0
	for c, case in cases do
		Pools.get(StatusEntry, StatusEntry.new):clear()
		Mathf.rand:setSeed(c - 1)
		Time.delta = 1
		local start = case.start
		Vars.state.rules = Rules.new()
		local team = Team.get(start[1])
		Vars.state.rules.unitHealthMultiplier = float(start[7])
		Vars.state.rules.teams:get(team).unitHealthMultiplier = float(start[8])
		dagger.killable = start[5] == 1
		dagger.hovering = start[6] == 1
		immunities:clear()
		for _, id in start[9] do
			immunities:add(Vars.content:statusEffects():get(id))
		end
		local effects = Vars.content:statusEffects()
		local unit = newUnit({
			x = 8,
			y = 8,
			added = true,
			team = team,
			type = dagger,
			health = float(start[2]),
			maxHealth = float(start[2]),
			armor = float(start[3]),
			elevation = float(start[4]),
			floor = Vars.content:block("stone"),
		})
		triggers = 0
		for i, step in case.ops do
			local op = step[1]
			local kind = op[1]
			local label = `case {c}, step {i} ({kind})`
			if kind == "apply" then
				unit:apply(effects:get(op[2]), float(op[3]))
			elseif kind == "apply1" then
				unit:apply(effects:get(op[2]))
			elseif kind == "setDuration" then
				unit:setDuration(effects:get(op[2]), float(op[3]))
				assert.equal(Num.floatToRawIntBits(unit:getDuration(effects:get(op[2]))), op[4], label)
			elseif kind == "unapply" then
				local effect = effects:get(op[2])
				unit:unapply(effect)
				assert.equal(bit(unit:hasEffect(effect)), op[3], label)
				assert.equal(bit(unit:isBoss()), op[4], label)
				assert.equal(bit(unit:isImmune(effect)), op[5], label)
			elseif kind == "clear" then
				unit:clearStatuses()
			elseif kind == "dynamic" then
				DYNAMIC[op[2] + 1](unit, float(op[3]))
			elseif kind == "shield" then
				unit.shield = float(op[2])
			elseif kind == "damage" then
				DAMAGE[op[2] + 1](unit, float(op[3]), op[4] == 1)
			elseif kind == "floor" then
				unit.floor = Vars.content:block(op[2])
			elseif kind == "delta" then
				Time.delta = float(op[2])
			else
				unit:update()
			end
			assert.equal(state(unit, triggers), step[2], label)
			steps += 1
		end
		assert.equal(Num.floatToRawIntBits(Mathf.random()), case.rand, `case {c}: the random numbers drawn`)
	end
	assert.truthy(steps > 2000, `only {steps} steps`)
end

return {
	["effects, shields, armor and damage do what Java's do, step by step"] = function()
		build()
		Vars.headless = true
		local savedDelta = Time.delta
		local ok, err = pcall(replay)
		Time.delta = savedDelta
		Vars.headless = false
		build()
		assert.truthy(ok, err)
	end,
}
