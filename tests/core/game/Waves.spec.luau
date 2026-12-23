--!strict
-- Rodustry: original file (GPL-3.0).
-- Waves and SpawnGroup (src/core/game/) against Java (data/upstream/vectors/game-waves.json, by
-- tools/extract/VectorsGame.java): the default waves, what they and random groups spawn wave by wave, their text and
-- JSON, and 60 generated wave lists with where each leaves its Rand.
local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local ItemStack = require("../../../src/core/type/ItemStack")
local Items = require("../../../src/core/content/Items")
local Json = require("../../../src/core/arc/util/serialization/Json")
local JsonIO = require("../../../src/core/io/JsonIO")
local JsonWriter = require("../../../src/core/arc/util/serialization/JsonWriter")
local Long = require("../../../src/core/java/Long")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Rand = require("../../../src/core/arc/math/Rand")
local Seq = require("../../../src/core/arc/struct/Seq")
local SpawnGroup = require("../../../src/core/game/SpawnGroup")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Team = require("../../../src/core/game/Team")
local UnitTypes = require("../../../src/core/content/UnitTypes")
local Vars = require("../../../src/core/Vars")
local Waves = require("../../../src/core/game/Waves")

local vectors = json.decode(fs.readFile("data/upstream/vectors/game-waves.json"))

Vars.init()
Vars.content:createBaseContent()

-- UnitType.init marks the naval types from their entities, which aren't ported. Until it does, these cases take the
-- marks from Java's dump of the initialized types.
local naval = {}
for _, entry in json.decode(fs.readFile("data/upstream/content/initialized/unit.json")).entries do
	naval[entry.name] = entry.naval == true
end
local function withNaval(fn: () -> ())
	local was = {}
	for _, unit in Vars.content:units() do
		was[unit] = unit.naval
		unit.naval = naval[unit.name] == true
	end
	local ok, err = pcall(fn)
	for unit, value in was do
		unit.naval = value
	end
	if not ok then
		error(err, 0)
	end
end

-- What differs between a group and Java's row for it (VectorsGame.group), or nil.
local function difference(group: any, row: { any }): string?
	local effect = if group.effect == nil then "" else group.effect.name
	local items = if group.items == nil then {} else { group.items.item.name, group.items.amount }
	if group.type.name ~= row[1] then
		return `type {group.type.name}, not {row[1]}`
	elseif group["end"] ~= row[2] then
		return `end {group["end"]}, not {row[2]}`
	elseif group.begin ~= row[3] then
		return `begin {group.begin}, not {row[3]}`
	elseif group.spacing ~= row[4] then
		return `spacing {group.spacing}, not {row[4]}`
	elseif group.max ~= row[5] then
		return `max {group.max}, not {row[5]}`
	elseif not calls.same(group.unitScaling, calls.float(row[6])) then
		return `unitScaling {group.unitScaling}, not {calls.float(row[6])}`
	elseif not calls.same(group.shields, calls.float(row[7])) then
		return `shields {group.shields}, not {calls.float(row[7])}`
	elseif not calls.same(group.shieldScaling, calls.float(row[8])) then
		return `shieldScaling {group.shieldScaling}, not {calls.float(row[8])}`
	elseif group.unitAmount ~= row[9] then
		return `unitAmount {group.unitAmount}, not {row[9]}`
	elseif group.spawn ~= row[10] then
		return `spawn {group.spawn}, not {row[10]}`
	elseif effect ~= row[11] then
		return `effect {effect}, not {row[11]}`
	elseif items[1] ~= row[12][1] or items[2] ~= row[12][2] then
		return `items {items[1]}, not {row[12][1]}`
	end
	return nil
end

local function compare(groups: any, rows: { any }, label: string)
	assert.equal(groups.size, #rows, `{label}: how many groups`)
	local wrong = {}
	for i, row in rows do
		local what = difference(groups:get(i - 1), row)
		if what ~= nil then
			table.insert(wrong, `group {i - 1}: {what}`)
		end
	end
	assert.none(wrong, label)
end

-- A group from Java's row and the rest of its case.
local function build(case: any): any
	local row = case.group
	local group: any = SpawnGroup.new(UnitTypes[row[1]])
	group["end"] = row[2]
	group.begin = row[3]
	group.spacing = row[4]
	group.max = row[5]
	group.unitScaling = calls.float(row[6])
	group.shields = calls.float(row[7])
	group.shieldScaling = calls.float(row[8])
	group.unitAmount = row[9]
	group.spawn = row[10]
	group.effect = if row[11] == "" then nil else StatusEffects[row[11]]
	group.team = if case.team == -1 then nil else Team.all[case.team + 1]
	group.payloads = if case.payloads then Seq.with(UnitTypes.dagger, UnitTypes.nova) else nil
	return group
end

local function checkWaves(group: any, waves: { any }, label: string, wrong: { string })
	for _, case in waves do
		local spawned, shield = group:getSpawned(case[1]), group:getShield(case[1])
		if spawned ~= case[2] then
			table.insert(wrong, `{label}, wave {case[1]}: {spawned} units, not {case[2]}`)
		end
		if not calls.same(shield, calls.float(case[3])) then
			table.insert(wrong, `{label}, wave {case[1]}: shield {shield}, not {calls.float(case[3])}`)
		end
	end
end

return {
	["a new group has Java's defaults"] = function()
		local group: any = SpawnGroup.new()
		local names = {}
		for _, field in vectors.spawnGroup do
			names[field.name] = true
			local want = field.value
			local got = group[field.name]
			if field.type == "UnitType" then
				assert.equal(got.name, want)
			elseif field.type == "float" then
				assert.truthy(calls.same(got, calls.float(want)), field.name)
			else
				assert.equal(got, want, field.name)
			end
		end
		for name in group do
			assert.truthy(names[name], `{name} is one of Java's fields`)
		end
	end,

	["the default waves are Java's"] = function()
		assert.equal(Waves.waveVersion, vectors.waveVersion)
		compare(Vars.waves:get(), vectors.default, "the default waves")
		assert.truthy(rawequal(Vars.waves:get(), Vars.waves:get()), "made once")
	end,

	["with no units made there are no default waves, and they're looked for again"] = function()
		local dagger = UnitTypes.dagger
		UnitTypes.dagger = nil
		local waves = Waves.new()
		local size = waves:get().size
		UnitTypes.dagger = dagger
		assert.equal(size, 0)
		assert.equal(waves:get().size, #vectors.default)
	end,

	["the default groups spawn Java's units and shields each wave"] = function()
		local wrong = {}
		for i, waves in vectors.spawned do
			checkWaves(Vars.waves:get():get(i - 1), waves, `group {i - 1}`, wrong)
		end
		assert.none(wrong, "waves that differ from Java's")
	end,

	["random groups spawn Java's units and shields, spacing 0 becoming 1"] = function()
		local wrong = {}
		for i, case in vectors.random do
			local group = build(case)
			checkWaves(group, case.waves, `case {i}`, wrong)
			assert.equal(group.spacing, case.spacing)
		end
		assert.none(wrong, "waves that differ from Java's")
		assert.equal(#vectors.random, 80)
	end,

	["toString and the written JSON are Java's"] = function()
		for i, case in vectors.random do
			local group = build(case)
			assert.equal(group:toString(), case.text, `case {i}'s text`)
			-- Java's Json() writes minimal JSON; the port's Json.new() writes standard JSON unless told.
			local writer = Json.new(JsonWriter.OutputType.minimal)
			assert.equal(writer:toJson(group, SpawnGroup), case.json, `case {i}'s JSON`)
		end
	end,

	["far waves and the hash round as Java's do"] = function()
		for i, case in vectors.far do
			local group: any = SpawnGroup.new(UnitTypes.dagger)
			group.type = nil
			group.begin = case.begin
			group.max = 2147483647
			group.unitAmount = case.unitAmount
			group.unitScaling = calls.float(case.unitScaling)
			group.shields = calls.float(case.shields)
			group.shieldScaling = calls.float(case.shieldScaling)
			assert.equal(group:hashCode(), case.hash, `case {i}'s hash`)
			for _, row in case.waves do
				assert.equal(group:getSpawned(row[1]), row[2], `case {i}, wave {row[1]}`)
				assert.truthy(
					calls.same(group:getShield(row[1]), calls.float(row[3])),
					`case {i}, wave {row[1]}'s shield`
				)
			end
		end
		assert.equal(#vectors.far, 40)
	end,

	["equals tells floats apart as Float.compare does, and other values from a group"] = function()
		for _, row in vectors.equal do
			local a, b = SpawnGroup.new(UnitTypes.dagger), SpawnGroup.new(UnitTypes.dagger)
			a.shields = calls.float(row[1])
			b.shields = calls.float(row[2])
			assert.equal(a:equals(b), row[3], `{a.shields} and {b.shields}`)
		end
		assert.equal(#vectors.equal, 16)
		local group = SpawnGroup.new(UnitTypes.dagger)
		assert.equal(group:equals(nil), false)
		assert.equal(group:equals("dagger"), false)
		assert.equal(group:equals({}), false)
	end,

	["createUnit spawns the type at the origin with the effect, the items and the wave's shield"] = function()
		local function run(group: any): { any }
			local log: { any } = {}
			local unit = {
				apply = function(_self: any, effect: any, duration: number)
					table.insert(log, `apply {effect.name} {duration}`)
				end,
				addItem = function(_self: any, item: any, amount: number)
					table.insert(log, `addItem {item.name} {amount}`)
				end,
			}
			group.type = {
				spawn = function(_self: any, team: any, x: number, y: number, rotation: number, cons: (any) -> ()): any
					table.insert(log, `spawn {team.id} {x} {y} {rotation}`)
					cons(unit)
					return unit
				end,
			}
			local made: any = group:createUnit(Team.crux, 12)
			assert.truthy(rawequal(made, unit))
			table.insert(log, `shield {made.shield}`)
			return log
		end
		local group: any = SpawnGroup.new(UnitTypes.dagger)
		assert.equal(run(group), { "spawn 2 0 0 0", "shield 0" })
		group.effect = StatusEffects.boss
		group.items = ItemStack.new(Items.copper, 4)
		group.shields = 10
		group.shieldScaling = 2
		assert.equal(run(group), { "spawn 2 0 0 0", "apply boss 999999", "addItem copper 4", "shield 34" })
		group.payloads = Seq.with(UnitTypes.nova)
		assert.errors(function()
			run(group)
		end, "not yet ported (Payloadc)")
	end,

	["write leaves out an empty stack of items"] = function()
		local written: { [string]: any } = {}
		local sink = {
			writeValueNamed = function(_self: any, name: string, value: any)
				written[name] = value
			end,
		}
		local group: any = SpawnGroup.new(UnitTypes.dagger)
		group.items = ItemStack.new(Items.copper, 0)
		group:write(sink)
		assert.equal(written.items, nil)
		group.items.amount = 1
		group:write(sink)
		assert.truthy(rawequal(written.items, group.items))
	end,

	["generated waves are Java's, and leave the Rand where Java's does"] = function()
		withNaval(function()
			for i, case in vectors.generated do
				local rand = Rand.new(case.seed)
				local groups = Waves.generate(calls.float(case.difficulty), rand, case.attack, case.airOnly, case.naval)
				compare(groups, case.groups, `case {i}`)
				local hi, lo = rand:nextLong()
				assert.equal(Long.toHex(hi, lo), case.next, `case {i}'s next long`)
			end
		end)
		assert.equal(#vectors.generated, 72)
	end,

	["generate(difficulty) raises the difficulty and seeds from Mathf.rand"] = function()
		withNaval(function()
			Mathf.rand:setSeed(5)
			local first = Waves.generate(0.5)
			Mathf.rand:setSeed(5)
			local again = Waves.generate(0.5)
			Mathf.rand:setSeed(5)
			local seeded = Rand.new()
			seeded:setSeedLong(Mathf.rand:nextLong())
			local want = Waves.generate(Mathf.pow(0.5, Num.f32(1.12)), seeded, false)
			assert.equal(first.size, want.size)
			for i = 0, want.size - 1 do
				assert.truthy(first:get(i):equals(want:get(i)))
				assert.truthy(again:get(i):equals(want:get(i)))
			end
		end)
	end,

	["generate(difficulty) isn't for an attack map, whose hard waves would have megas"] = function()
		withNaval(function()
			local difficulty = Mathf.pow(Num.f32(0.9), Num.f32(1.12))
			for seed = 1, 5 do
				Mathf.rand:setSeed(seed)
				local groups = Waves.generate(Num.f32(0.9))
				Mathf.rand:setSeed(seed)
				local seeded = Rand.new()
				seeded:setSeedLong(Mathf.rand:nextLong())
				assert.equal(groups.size, Waves.generate(difficulty, seeded, false).size)
				for group in groups:iterator() do
					assert.truthy(group.type ~= UnitTypes.mega)
				end
			end
		end)
	end,

	["generate errors while no type is marked naval"] = function()
		if UnitTypes.risso.naval then
			return -- UnitType.init marks them now: Waves' guard and withNaval can go.
		end
		assert.errors(function()
			Waves.generate(0.5, Rand.new(1), false)
		end, "not yet ported")
	end,

	["canSpawn, copy, equals and hashCode"] = function()
		local group = build(vectors.random[1])
		assert.equal(group:canSpawn(77), true)
		group.spawn = 77
		assert.equal(group:canSpawn(77), true)
		assert.equal(group:canSpawn(78), false)

		local copy = group:copy()
		assert.truthy(not rawequal(copy, group))
		assert.truthy(rawequal(copy.payloads, group.payloads), "a shallow copy")
		assert.truthy(copy:equals(group))
		assert.equal(copy:hashCode(), group:hashCode())
		copy.spawn = 5
		copy.team = Team.blue
		assert.truthy(copy:equals(group), "spawn and team aren't compared, as in Java")
		assert.truthy(not group:equals(nil))
		for _, field in { "end", "begin", "spacing", "max", "unitScaling", "shields", "shieldScaling", "unitAmount" } do
			local other: any = group:copy()
			other[field] += 1
			assert.truthy(not other:equals(group), field)
			assert.truthy(other:hashCode() ~= group:hashCode(), `{field}'s hash`)
		end
		for field, value in { type = UnitTypes.zenith, effect = StatusEffects.wet, items = {} } :: { [string]: any } do
			local other: any = group:copy()
			other[field] = value
			assert.truthy(not other:equals(group), field)
			assert.truthy(other:hashCode() ~= group:hashCode(), `{field}'s hash`)
		end
	end,

	["a group read from Java's JSON is that group"] = function()
		for i, case in vectors.random do
			local group, built = JsonIO.read(SpawnGroup, case.json), build(case)
			-- A group without an effect reads as one with the effect named none.
			built.effect = built.effect or StatusEffects.none
			assert.truthy(group:equals(built), `case {i}: {case.json}`)
			assert.equal(group.spawn, built.spawn, `case {i}'s spawn`)
			assert.equal(group.team, built.team, `case {i}'s team`)
			assert.equal(
				if group.payloads == nil then "" else group.payloads:toString(),
				if built.payloads == nil then "" else built.payloads:toString(),
				`case {i}'s payloads`
			)
		end
	end,

	["making a group's unit errors not yet ported"] = function()
		local group = SpawnGroup.new()
		assert.errors(function()
			group:createUnit(Team.crux, 1)
		end, "not yet ported")
	end,
}
