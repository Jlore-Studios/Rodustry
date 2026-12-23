--!strict
-- Rodustry: original file (GPL-3.0).
-- StatusEffect (src/core/type/StatusEffect.luau): its defaults, init and its block, setStats (held to
-- Java's contentstats vectors, stats.json), how opposites and affinities wire
-- their transitions, what a transition does to a unit's entry, and what isn't ported yet; and the reactions the base
-- effects' init blocks (src/core/content/StatusEffects.luau) set up. The base effects' values after init are the content
-- check's (tests/ContentParity.spec.luau).

local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local Effect = require("../../../src/core/entities/Effect")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local ContentType = require("../../../src/core/ctype/ContentType")
local Fx = require("../../../src/core/content/Fx")
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local StatusEffect = require("../../../src/core/type/StatusEffect")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local StatusEntry = require("../../../src/core/entities/units/StatusEntry")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local statshape = require("../../statshape")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

-- A unit that records the damage it takes.
local function dummyUnit(): any
	local unit = { x = 4, y = 6, hits = {} }
	function unit.damagePierce(self: any, amount: number)
		table.insert(self.hits, `pierce {amount}`)
	end
	function unit.damage(self: any, amount: number)
		table.insert(self.hits, `{amount}`)
	end
	function unit.bounds(_self: any): number
		return 8
	end
	return unit
end

local function members(set: any): string
	local names = {}
	for _, effect in set do
		table.insert(names, effect.name)
	end
	table.sort(names)
	return table.concat(names, ",")
end

return {
	["StatusEffect(name) starts with upstream's defaults, in every database tab"] = function()
		Vars.init()
		local effect = StatusEffect.new("probe")
		assert.equal(effect.name, "probe")
		assert.equal(effect.id, 0)
		assert.equal(Vars.content:getByName(ContentType.status, "probe"), effect)
		for _, field in
			{ "damageMultiplier", "healthMultiplier", "speedMultiplier", "reloadMultiplier", "buildSpeedMultiplier" }
		do
			assert.equal(effect[field], 1, field)
		end
		assert.equal(effect.dragMultiplier, 1)
		assert.equal(effect.transitionDamage, 0)
		assert.equal(effect.damage, 0)
		assert.equal(effect.intervalDamageTime, 0)
		assert.equal(effect.intervalDamage, 0)
		assert.equal(effect.effectChance, 0.15000000596046448, "0.15f")
		for _, field in
			{ "disarm", "intervalDamagePierce", "parentizeEffect", "permanent", "reactive", "dynamic", "applyExtend" }
		do
			assert.equal(effect[field], false, field)
		end
		assert.equal(effect.parentizeApplyEffect, false)
		assert.equal(effect.show, true)
		assert.equal(effect.outline, true)
		assert.equal(effect.color:toString(), "ffffffff")
		assert.truthy(effect.color ~= Color.white, "a copy")
		assert.equal(effect.applyColor:toString(), "ffffffff")
		assert.truthy(effect.applyColor ~= effect.color, "its own copy")
		assert.equal(effect.effect, Fx.none)
		assert.equal(effect.applyEffect, Fx.none)
		assert.truthy(ObjectSet.instanceOf(effect.affinities) and effect.affinities.size == 0)
		assert.truthy(ObjectSet.instanceOf(effect.opposites) and effect.opposites.size == 0)
		assert.truthy(effect.affinities ~= effect.opposites)
		assert.truthy(ObjectMap.instanceOf(effect.transitions) and effect.transitions.size == 0)
		assert.equal(type(effect.initblock), "function")
		assert.equal(effect.allDatabaseTabs, true, "the constructor's body")
		assert.equal(effect:getContentType(), ContentType.status)
		assert.equal(effect:toString(), "probe", "its localized name")
		assert.equal(effect:showUnlock(), false)
		assert.truthy(StatusEffect.instanceOf(effect))
		assert.truthy(not StatusEffect.instanceOf({}))
	end,

	["init(run) sets the block, and init() runs it after the content's own init"] = function()
		Vars.init()
		local effect = StatusEffect.new("probe")
		effect:init() -- the default block does nothing
		local runs = 0
		effect:init(function()
			runs += 1
		end)
		assert.equal(runs, 0, "init(run) only sets it")
		effect:init()
		assert.equal(runs, 1)
		effect:init(nil)
		assert.equal(effect.initblock, nil)
		effect:init()
		assert.equal(runs, 1, "no block, nothing to run")
	end,

	["it's hidden while it has no localized name of its own, or isn't shown"] = function()
		Vars.init()
		local effect = StatusEffect.new("probe")
		assert.equal(effect:isHidden(), true, "with no bundle, its localized name is its name")
		effect.localizedName = "Probe"
		assert.equal(effect:isHidden(), false)
		effect.show = false
		assert.equal(effect:isHidden(), true)
	end,

	["opposites go both ways, and each reacts to the other"] = function()
		Vars.init()
		local burning = StatusEffect.new("burning")
		local wet = StatusEffect.new("wet")
		local freezing = StatusEffect.new("freezing")
		local other = StatusEffect.new("other")
		burning:opposite({ wet, freezing })
		assert.equal(members(burning.opposites), "freezing,wet")
		assert.equal(members(wet.opposites), "burning")
		assert.equal(members(freezing.opposites), "burning")
		assert.equal(burning.affinities.size, 0)
		assert.equal(burning:reactsWith(wet), true)
		assert.equal(burning:reactsWith(freezing), true)
		assert.equal(wet:reactsWith(burning), true)
		assert.equal(wet:reactsWith(freezing), false)
		assert.equal(burning:reactsWith(other), false)
		assert.equal(burning:reactsWith(burning), false)
		burning:opposite({})
		assert.equal(burning.transitions.size, 2)
	end,

	["an opposite cuts the current effect's time by half the applied one's, and takes over once it's gone"] = function()
		Vars.init()
		local burning = StatusEffect.new("burning")
		local wet = StatusEffect.new("wet")
		burning:opposite({ wet })
		local entry = StatusEntry.new():set(burning, 100)
		assert.equal(burning:applyTransition(nil, wet, entry, 60), true)
		assert.equal(entry.time, 70)
		assert.equal(entry.effect, burning)

		-- 10.1f - 0.3f * 0.5f, in floats: a double subtraction would give 9.950000375509262.
		entry:set(burning, Num.f32(10.1))
		burning:applyTransition(nil, wet, entry, Num.f32(0.3))
		assert.equal(entry.time, 9.950000762939453)
		assert.equal(entry.effect, burning)

		-- At exactly 0, the applied effect takes over, with its own time.
		entry:set(burning, 30)
		burning:applyTransition(nil, wet, entry, 60)
		assert.equal(entry.effect, wet)
		assert.equal(entry.time, 60)

		-- Below 0 too.
		entry:set(wet, 10)
		assert.equal(wet:applyTransition(nil, burning, entry, 50), true)
		assert.equal(entry.effect, burning)
		assert.equal(entry.time, 50)
	end,

	["an affinity links both effects, but only the one that set it reacts"] = function()
		Vars.init()
		local tarred = StatusEffect.new("tarred")
		local burning = StatusEffect.new("burning")
		local calls = {}
		tarred:affinity(burning, function(unit: any, current: any, duration: number)
			table.insert(calls, { unit = unit, current = current, duration = duration })
		end)
		assert.equal(members(tarred.affinities), "burning")
		assert.equal(members(burning.affinities), "tarred")
		assert.equal(tarred.opposites.size, 0)
		assert.equal(tarred:reactsWith(burning), true)
		assert.equal(burning:reactsWith(tarred), false)

		local unit = {}
		local entry = StatusEntry.new():set(tarred, 40)
		assert.equal(tarred:applyTransition(unit, burning, entry, 25), true)
		assert.equal(#calls, 1)
		assert.equal(calls[1].unit, unit)
		assert.equal(calls[1].current, entry)
		assert.equal(calls[1].duration, 25)
		assert.equal(burning:applyTransition(unit, tarred, entry, 25), false, "no transition: no reaction")
		assert.equal(#calls, 1)
		assert.equal(entry.time, 40)
	end,

	["trans sets the handler for an effect, the last one set winning"] = function()
		Vars.init()
		local a = StatusEffect.new("a")
		local b = StatusEffect.new("b")
		local seen = ""
		a:trans(b, function()
			seen ..= "first"
		end)
		a:trans(b, function()
			seen ..= "second"
		end)
		assert.equal(a.transitions.size, 1)
		assert.equal(a.affinities.size + a.opposites.size, 0, "trans alone shows in neither")
		a:applyTransition(nil, b, StatusEntry.new(), 1)
		assert.equal(seen, "second")
	end,

	["setStats adds Java's entries"] = function()
		-- Vectors.java's contentstats: each effect allocated with what setStats reads set the same
		-- way, over a fresh loader, as the reactive lookup scans it.
		local f32 = Num.f32
		local setups: { [string]: () -> any } = {
			statusBare = function(): any
				return StatusEffect.new("bare")
			end,
			statusMult = function(): any
				local effect = StatusEffect.new("mult")
				effect.damageMultiplier = f32(1.5)
				effect.speedMultiplier = f32(0.5)
				effect.buildSpeedMultiplier = 2
				effect.dragMultiplier = 9
				return effect
			end,
			statusDamage = function(): any
				local effect = StatusEffect.new("damage")
				effect.damage = f32(0.5)
				return effect
			end,
			statusHealing = function(): any
				local effect = StatusEffect.new("healing")
				effect.damage = f32(-0.25)
				return effect
			end,
			statusInterval = function(): any
				local effect = StatusEffect.new("interval")
				effect.intervalDamageTime = 30
				effect.intervalDamage = 4
				return effect
			end,
			statusIntervalNoDamage = function(): any
				local effect = StatusEffect.new("intervalnodamage")
				effect.intervalDamageTime = 30
				return effect
			end,
			statusIntervalNoTime = function(): any
				local effect = StatusEffect.new("intervalnotime")
				effect.intervalDamage = 4
				return effect
			end,
			statusOpposites = function(): any
				local effect = StatusEffect.new("opposites")
				effect.opposites:add(StatusEffect.new("oppone"))
				effect.opposites:add(StatusEffect.new("opptwo"))
				return effect
			end,
			statusAffinities = function(): any
				local effect = StatusEffect.new("affinities")
				effect.affinities:add(StatusEffect.new("affone"))
				effect.affinities:add(StatusEffect.new("afftwo"))
				return effect
			end,
			statusReactiveNone = function(): any
				local effect = StatusEffect.new("reactivenone")
				effect.reactive = true
				effect.affinities:add(StatusEffect.new("affthree"))
				return effect
			end,
			statusReactiveMiss = function(): any
				local effect = StatusEffect.new("reactivemiss")
				effect.reactive = true
				effect.affinities:add(StatusEffect.new("afffour"))
				local reactor = StatusEffect.new("reactor")
				reactor.affinities:add(effect)
				return effect
			end,
		}

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.contentstats do
			local setup = setups[want.name]
			if setup == nil then
				continue -- the other types' cases are their own specs'
			end
			Vars.init()
			local effect = setup()
			effect:setStats()
			assert.equal(statshape.shape(effect.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 11, "the Java status cases replayed")
	end,

	["setStats' lines of a transition's damage"] = function()
		Vars.init()
		local effect = StatusEffect.new("trans")
		effect.affinities:add(StatusEffect.new("transaff"))
		effect.transitionDamage = 7
		effect:setStats()
		assert.equal(statshape.shape(effect.stats), "optional>affinities:2")
		assert.equal(
			statshape.texts(effect.stats, "affinities"),
			{ { "transaff" }, { "/ [accent]7 ???stat.damage???" } }
		)

		Vars.init()
		local reactive = StatusEffect.new("reactive")
		reactive.reactive = true
		local reactor = StatusEffect.new("reacts")
		reactor.affinities:add(reactive)
		reactor.transitionDamage = 5
		reactive:setStats()
		assert.equal(statshape.shape(reactive.stats), "general>reactive:1")
		assert.equal(
			statshape.texts(reactive.stats, "reactive"),
			{ { "reacts / [accent]5[lightgray] ???stat.damage???" } }
		)
	end,

	["what isn't ported errors, and what upstream leaves empty is empty"] = function()
		Vars.init()
		local effect = StatusEffect.new("probe")
		assert.errors(function()
			effect:createIcons(nil)
		end, "not yet ported (rendering)")
		-- With Fx.none, a client shows nothing either.
		effect:update({}, StatusEntry.new())
		effect:applied({ x = 0, y = 0 }, 60, false)

		effect.effect = Fx.burning
		effect.applyEffect = Fx.burning
		assert.errors(function()
			effect:update({}, StatusEntry.new())
		end, "not yet ported (a client's status effects)")

		-- applied creates applyEffect where the unit is, which a listener hears.
		local made: { any } = {}
		Effect.listener = {
			create = function(what: any, x: number, y: number, rotation: number, color: any, data: any)
				table.insert(made, { what == Fx.burning, x, y, rotation, color:rgba(), data } :: { any })
			end,
		}
		local unit = { x = 3, y = 4 }
		effect.applyColor = Color.red
		effect:applied(unit, 60, false)
		effect:applied(unit, 60, true) -- extending an effect shows nothing
		assert.equal(made, { { true, 3, 4, 0, Color.red:rgba() } })
		effect.applyExtend = true
		effect.parentizeApplyEffect = true
		effect:applied(unit, 60, true)
		assert.equal(#made, 2)
		assert.truthy(made[2][6] == unit, "the unit is the effect's parent")
		Effect.listener = nil

		-- A headless server never shows any.
		Vars.headless = true
		effect:update({}, StatusEntry.new())
		effect:applied({ x = 0, y = 0 }, 60, false)
		Vars.headless = false
		effect:onRemoved({})
		effect:draw({})
		effect:draw({}, 60)
	end,

	["the base effects are StatusEffects, and their init blocks wire upstream's opposites and affinities"] = function()
		build()
		local S = StatusEffects
		assert.truthy(StatusEffect.instanceOf(S.none) and StatusEffect.instanceOf(S.burning))
		assert.equal(members(S.burning.opposites), "freezing,wet")
		assert.equal(members(S.burning.affinities), "tarred")
		assert.equal(members(S.freezing.opposites), "burning,melting")
		assert.equal(members(S.freezing.affinities), "blasted")
		assert.equal(members(S.wet.opposites), "burning,melting")
		assert.equal(members(S.wet.affinities), "shocked")
		assert.equal(members(S.melting.opposites), "freezing,wet")
		assert.equal(members(S.tarred.affinities), "burning,melting")
		assert.equal(members(S.slow.opposites), "fast")
		assert.equal(members(S.fast.opposites), "slow")
		assert.equal(members(S.shocked.affinities), "wet")
		assert.equal(members(S.blasted.affinities), "freezing")
		assert.equal(S.burning.transitions.size, 3)
		assert.equal(S.tarred.transitions.size, 2)
		assert.equal(S.wet:reactsWith(S.shocked), true)
		assert.equal(S.shocked:reactsWith(S.wet), false, "a reactive effect only reacts through its affinity's")
		assert.equal(S.freezing:reactsWith(S.blasted), true)
		assert.equal(S.blasted:reactsWith(S.freezing), false)
		assert.equal(S.tarred:reactsWith(S.burning), true)
		assert.equal(S.burning:reactsWith(S.tarred), true)
		assert.equal(S.burning:reactsWith(S.melting), false)
		assert.equal(S.none.transitions.size, 0)
		assert.equal(S.overdrive:reactsWith(S.none), false)
	end,

	["the base opposites cut each other's time"] = function()
		build()
		local entry = StatusEntry.new():set(StatusEffects.wet, 100)
		assert.equal(StatusEffects.wet:applyTransition(nil, StatusEffects.burning, entry, 60), true)
		assert.equal(entry.time, 70)
		assert.equal(entry.effect, StatusEffects.wet)
		entry:set(StatusEffects.fast, 20)
		StatusEffects.fast:applyTransition(nil, StatusEffects.slow, entry, 60)
		assert.equal(entry.effect, StatusEffects.slow)
		assert.equal(entry.time, 60)
	end,

	["tarred's reactions add the applied time to the entry's, in floats, and hand it the applied effect"] = function()
		build()
		local entry = StatusEntry.new():set(StatusEffects.tarred, Num.f32(10.1))
		assert.equal(StatusEffects.tarred:applyTransition(nil, StatusEffects.melting, entry, Num.f32(0.3)), true)
		assert.equal(entry.effect, StatusEffects.melting)
		assert.equal(entry.time, 10.40000057220459, "10.1f + 0.3f, not the double 10.400000393390656")
		entry:set(StatusEffects.tarred, 250.5)
		StatusEffects.tarred:applyTransition(nil, StatusEffects.burning, entry, 60.25)
		assert.equal(entry.effect, StatusEffects.burning)
		assert.equal(entry.time, 310.75)
	end,

	["burning's and melting's reactions with tarred deal their damage and add up the times, within a cap"] = function()
		build()
		Vars.headless = true
		local unit = dummyUnit()
		local entry = StatusEntry.new():set(StatusEffects.tarred, 100)
		StatusEffects.burning:applyTransition(unit, StatusEffects.tarred, entry, 60)
		assert.equal(table.concat(unit.hits, ","), "pierce 8", "burning's transition damage")
		assert.equal(entry.effect, StatusEffects.burning)
		assert.equal(entry.time, 160)
		StatusEffects.burning:applyTransition(unit, StatusEffects.tarred, entry, 200)
		assert.equal(entry.time, 300)
		StatusEffects.melting:applyTransition(unit, StatusEffects.tarred, entry, 60)
		assert.equal(table.concat(unit.hits, ","), "pierce 8,pierce 8,pierce 8", "melting's own 8")
		assert.equal(StatusEffects.melting.transitionDamage, 0)
		assert.equal(entry.effect, StatusEffects.melting)
		assert.equal(entry.time, 200)
		Vars.headless = false
	end,

	["freezing's reaction with blasted and wet's with shocked deal their damage, and fire their trigger on the wave team"] = function()
		build()
		local fired = {}
		local function onShock()
			table.insert(fired, "shock")
		end
		local function onBlastFreeze()
			table.insert(fired, "blastFreeze")
		end
		Events.on(EventType.Trigger.shock, onShock)
		Events.on(EventType.Trigger.blastFreeze, onBlastFreeze)
		local ok, err = pcall(function()
			local unit = dummyUnit()
			unit.team = Team.sharded
			local entry = StatusEntry.new():set(StatusEffects.freezing, 100)
			StatusEffects.freezing:applyTransition(unit, StatusEffects.blasted, entry, 60)
			assert.equal(table.concat(unit.hits, ","), "pierce 18")
			StatusEffects.wet:applyTransition(unit, StatusEffects.shocked, entry, 60)
			assert.equal(table.concat(unit.hits, ","), "pierce 18,14", "wet's damage isn't piercing")
			assert.equal(#fired, 0, "no trigger off the wave team")
			assert.equal(entry.effect, StatusEffects.freezing, "neither touches the entry")
			assert.equal(entry.time, 100)

			unit.team = Vars.state.rules.waveTeam
			StatusEffects.freezing:applyTransition(unit, StatusEffects.blasted, entry, 60)
			StatusEffects.wet:applyTransition(unit, StatusEffects.shocked, entry, 60)
			assert.equal(table.concat(fired, ","), "blastFreeze,shock")
		end)
		Events.remove(EventType.Trigger.shock, onShock)
		Events.remove(EventType.Trigger.blastFreeze, onBlastFreeze)
		if not ok then
			error(err, 0)
		end
	end,

	["a rebuilt game's reactions hand over its own effects"] = function()
		build()
		local first = StatusEffects.melting
		build()
		assert.truthy(StatusEffects.melting ~= first)
		local entry = StatusEntry.new():set(StatusEffects.tarred, 1)
		StatusEffects.tarred:applyTransition(nil, StatusEffects.melting, entry, 1)
		assert.equal(entry.effect, StatusEffects.melting)
	end,
}
