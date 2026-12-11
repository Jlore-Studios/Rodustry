--!strict
-- Rodustry: original file (GPL-3.0).
-- StatusEffect (src/core/type/StatusEffect.luau): its defaults, init and its block, how opposites and affinities wire
-- their transitions, what a transition does to a unit's entry, and what isn't ported yet.

local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Fx = require("../../../src/core/content/Fx")
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local StatusEffect = require("../../../src/core/type/StatusEffect")
local StatusEntry = require("../../../src/core/entities/units/StatusEntry")
local Vars = require("../../../src/core/Vars")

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

	["what isn't ported errors, and what upstream leaves empty is empty"] = function()
		Vars.init()
		local effect = StatusEffect.new("probe")
		assert.errors(function()
			effect:update({}, StatusEntry.new())
		end, "not yet ported (Vars.headless, the player and Effect)")
		assert.errors(function()
			effect:setStats()
		end, "not yet ported (Stats)")
		assert.errors(function()
			effect:createIcons(nil)
		end, "not yet ported (rendering)")
		assert.errors(function()
			effect:applied({}, 60, false)
		end, "not yet ported (Effect)")
		effect:applied({}, 60, true) -- extending an effect shows nothing
		effect.applyExtend = true
		assert.errors(function()
			effect:applied({}, 60, true)
		end, "not yet ported (Effect)")
		effect:onRemoved({})
		effect:draw({})
		effect:draw({}, 60)
	end,
}
