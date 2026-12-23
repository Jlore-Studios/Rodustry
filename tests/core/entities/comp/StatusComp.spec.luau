--!strict
-- Rodustry: original file (GPL-3.0).
-- StatusComp and ShieldComp (src/core/entities/comp), with HealthComp under them and the base effects' reactions
-- (src/core/content/StatusEffects.luau): random sequences of effects, damage, floors and updates on a unit, replayed
-- from Java's (tools/extract/VectorsBullets.java, bullets-status.json), its whole state compared to the bit after
-- each step.

local assert = require("../../../assert")
local keep = require("../../../keep")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local HealthComp = require("../../../../src/core/entities/comp/HealthComp")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Pools = require("../../../../src/core/arc/util/pooling/Pools")
local Rules = require("../../../../src/core/game/Rules")
local Fx = require("../../../../src/core/content/Fx")
local Damage = require("../../../../src/core/entities/Damage")
local ShieldComp = require("../../../../src/core/entities/comp/ShieldComp")
local StatusComp = require("../../../../src/core/entities/comp/StatusComp")
local StatusEffect = require("../../../../src/core/type/StatusEffect")
local StatusEffects = require("../../../../src/core/content/StatusEffects")
local StatusEntry = require("../../../../src/core/entities/units/StatusEntry")
local Team = require("../../../../src/core/game/Team")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")

local float = Num.intBitsToFloat

local built = false

local function build()
	built = true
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

-- Java's unit counts these too.
local kills = 0
function TestUnit.kill(_self: any)
	kills += 1
end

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

local DAMAGE: { (any, number, boolean, number) -> () } = {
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
	function(u, amount, effectful, mult)
		u:damageArmorMult(amount, mult, effectful)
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
	function(u, amount)
		u.health = 0 / 0
		u:damagePierce(amount)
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

-- A float's bits. It has to be one: what isn't rounded where Java rounds shows here.
local function bits32(x: number): number
	if x == x and Num.f32(x) ~= x then
		error(`{x} is not a float`, 2)
	end
	return Num.floatToRawIntBits(x)
end

local function bit(x: boolean): number
	return if x then 1 else 0
end

local function state(u: any, triggers: number): { any }
	local out: { any } = {}
	for i, name in STATE do
		local value = u[name]
		out[i] = if type(value) == "boolean" then bit(value) else bits32(value)
	end
	local entries = {}
	for _, e in u.statuses do
		table.insert(entries, { e.effect.id, bits32(e.time), bits32(e.damageTime) })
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
	table.insert(out, bits32(color.r))
	table.insert(out, bits32(color.g))
	table.insert(out, bits32(color.b))
	table.insert(out, triggers)
	table.insert(out, kills)
	return out
end

-- Runs a test on a headless server with the content loaded, and puts back what it may change.
local function headless(run: () -> ()): () -> ()
	return function()
		if not built then
			build()
		end
		Vars.headless = true
		local savedDelta = Time.delta
		local ok, err = pcall(run)
		Time.delta = savedDelta
		Vars.headless = false
		assert.truthy(ok, err)
	end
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

	local speed, drag, buildSpeed = dagger.speed, dagger.drag, dagger.buildSpeed
	local wet: any = StatusEffects.wet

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
		dagger.speed, dagger.drag, dagger.buildSpeed = float(start[10]), float(start[11]), float(start[12])
		wet.damage, wet.intervalDamageTime = float(start[13]), float(start[14])
		wet.intervalDamage, wet.intervalDamagePierce = float(start[15]), start[16] == 1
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
		kills = 0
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
				for name in StatusComp.fields do
					if name ~= "disarmed" and name ~= "armorOverride" then
						bits32(unit:applyDynamicStatus()[name])
					end
				end
			elseif kind == "shield" then
				unit.shield = float(op[2])
			elseif kind == "damage" then
				DAMAGE[op[2] + 1](unit, float(op[3]), op[4] == 1, float(op[5]))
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
	dagger.speed, dagger.drag, dagger.buildSpeed = speed, drag, buildSpeed
	-- the rules, and the effect it changed, for whatever runs next
	build()
	assert.truthy(steps > 3000, `only {steps} steps`)
end

return keep({}, {
	["effects, shields, armor and damage do what Java's do, step by step"] = headless(replay),

	["armor takes from damage what Java's does"] = headless(function()
		local dealt = 0
		local unit = {
			armorOverride = -1,
			armor = 0,
			healthMultiplier = 1,
			hitTime = 0,
			team = Team.sharded,
			rawDamage = function(_: any, amount: number)
				dealt = amount
			end,
		}
		for i, row in json.decode(fs.readFile("data/upstream/vectors/bullets-armor.json")) do
			assert.equal(bits32(Damage.applyArmor(float(row[1]), float(row[2]))), row[3], `row {i}`)
			unit.armor = float(row[2])
			ShieldComp.damageArmorMult(unit, float(row[1]), float(row[4]))
			assert.equal(bits32(dealt), row[5], `row {i}, multiplied`)
		end
	end),

	["multipliers and healing are rounded at each step"] = headless(function()
		local a, b, delta = Num.f32(0.7), Num.f32(0.1), Num.f32(0.3)
		assert.truthy(a * b ~= Num.f32(a * b) and a * delta ~= Num.f32(a * delta))
		local function effect(id: number, multiplier: number): any
			return setmetatable({
				id = id,
				speedMultiplier = multiplier,
				healthMultiplier = multiplier,
				damageMultiplier = multiplier,
				reloadMultiplier = multiplier,
				buildSpeedMultiplier = multiplier,
				dragMultiplier = multiplier,
				update = function() end,
			}, { __index = StatusEffects.wet })
		end
		local unit = newUnit({
			team = Team.sharded,
			type = Vars.content:unit("dagger"),
			elevation = 1,
			floor = Vars.content:block("stone"),
		})
		for i, multiplier in { a, b } do
			unit.statuses:add(StatusEntry.new():set(effect(i, multiplier), 100))
		end
		StatusComp.update(unit)
		for _, name in { "speed", "health", "damage", "reload", "buildSpeed", "drag" } do
			assert.equal(unit[`{name}Multiplier`], Num.f32(a * b), name)
		end

		local healed = 0
		Time.delta = delta
		StatusEffect.update(setmetatable({ damage = -a }, { __index = StatusEffects.wet }) :: any, {
			heal = function(_: any, amount: number)
				healed = amount
			end,
		}, StatusEntry.new())
		assert.equal(healed, Num.f32(a * delta))
	end),

	["an effect that reaches a unit in the campaign is unlocked"] = headless(function()
		local game: any = Vars.state
		local unlocked = 0
		local effect: any = setmetatable({
			unlock = function()
				unlocked += 1
			end,
		}, { __index = StatusEffects.wet })
		local unit = newUnit({ team = Team.sharded, type = Vars.content:unit("dagger") })
		unit:apply(effect, 5)
		assert.equal(unlocked, 0)
		game.isCampaign = function(): boolean
			return true
		end
		unit:apply(effect, 5)
		game.isCampaign = nil
		assert.equal(unlocked, 1)
	end),

	["an effect hears when it is applied, extended, drawn and removed"] = headless(function()
		Time.delta = 1
		local heard: { any } = {}
		local effect: any = setmetatable({ id = 0 }, { __index = StatusEffects.wet })
		function effect.applied(_self: any, _unit: any, duration: number, extend: boolean)
			table.insert(heard, { "applied", duration, extend })
		end
		function effect.onRemoved(_self: any, _unit: any)
			table.insert(heard, { "removed" })
		end
		function effect.draw(_self: any, _unit: any, duration: number)
			table.insert(heard, { "drawn", duration })
		end
		function effect.update() end
		local function hears(...: any)
			assert.equal(heard, { ... })
			heard = {}
		end

		local unit = newUnit({
			team = Team.sharded,
			type = Vars.content:unit("dagger"),
			health = 100,
			maxHealth = 100,
			elevation = 1,
			floor = Vars.content:block("stone"),
		})
		unit:apply(effect, 2)
		hears({ "applied", 2, false })
		unit:apply(effect, 3)
		hears({ "applied", 3, true })
		-- a shorter one leaves the time as it is, and says so
		unit:apply(effect, 1)
		hears({ "applied", 3, true })
		unit:draw()
		hears({ "drawn", 3 })

		-- a removed entry goes back to the pool
		local entry = unit.statuses:first()
		unit:unapply(effect)
		hears({ "removed" })
		assert.equal(Pools.obtain(StatusEntry, StatusEntry.new), entry)

		unit:apply(effect, 1)
		heard = {}
		entry = unit.statuses:first()
		unit:update()
		hears({ "removed" })
		assert.equal(unit.statuses.size, 0)
		assert.equal(Pools.obtain(StatusEntry, StatusEntry.new), entry)

		unit:apply(effect, 1)
		heard = {}
		unit:clearStatuses()
		hears({ "removed" })

		-- an entry without an effect is dropped quietly
		unit.statuses:add(StatusEntry.new())
		unit:update()
		assert.equal(unit.statuses.size, 0)

		local dynamic: any = StatusEffects.dynamic
		dynamic.applied = effect.applied
		unit:applyDynamicStatus()
		hears({ "applied", math.huge, false })
		dynamic.applied = nil
		assert.truthy(StatusEffect.instanceOf(StatusEffects.wet) and not StatusEffect.instanceOf(effect.color))
	end),

	["a shield that breaks shows it, and one that holds or wasn't there doesn't"] = headless(function()
		local shown: { any } = {}
		local at: any = rawget(Fx.unitShieldBreak :: any, "at");
		(Fx.unitShieldBreak :: any).at = function(_: any, ...: any)
			table.insert(shown, { ... })
		end
		local ok, err = pcall(function()
			local dagger = Vars.content:unit("dagger")
			local unit = newUnit({ x = 3, y = 4, team = Team.sharded, type = dagger, health = 100, maxHealth = 100 })
			local function hit(shield: number, amount: number): number
				unit.shield = shield
				unit.health = 100
				shown = {}
				unit:rawDamage(amount)
				return #shown
			end
			assert.equal(hit(0, 5), 0)
			assert.equal(hit(10, 5), 0)
			-- upstream shows nothing when the damage only just takes it all
			assert.equal(hit(5, 5), 0)
			assert.equal(hit(5, 6), 1)
			assert.equal(shown[1], { 3, 4, 0, dagger:getShieldColor(unit), unit } :: { any })
			assert.equal(hit(Num.f32(0.0001), 1), 0)
			kills = 0
			assert.equal(hit(0, 100), 0)
			assert.equal(kills, 1)
			hit(0, 0.5)
			kills = 0
			unit:rawDamage(5)
			assert.equal(kills, 0)
			unit:rawDamage(94)
			-- a dead one isn't killed again
			unit.dead = true
			unit:rawDamage(5)
			assert.equal(kills, 0)
		end);
		(Fx.unitShieldBreak :: any).at = at
		assert.truthy(ok, err)
	end),

	["an effect's own effect shows where the unit is"] = headless(function()
		local shown: { any } = {}
		local wet: any = setmetatable({
			applyEffect = {
				at = function(_: any, ...: any)
					table.insert(shown, { select("#", ...), ... })
				end,
			},
		}, { __index = StatusEffects.wet })
		local unit = { x = 3, y = 4 }
		wet:applied(unit, 5, false)
		assert.equal(shown, { { 5, 3, 4, 0, wet.applyColor } } :: { any })
		-- extending shows it only if the effect asks for that
		wet:applied(unit, 5, true)
		assert.equal(#shown, 1)
		wet.applyExtend, wet.parentizeApplyEffect = true, true
		wet:applied(unit, 5, true)
		assert.equal(shown[2], { 5, 3, 4, 0, wet.applyColor, unit } :: { any })
	end),
})
