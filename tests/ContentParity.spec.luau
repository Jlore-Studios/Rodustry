--!strict
-- Rodustry: original file (GPL-3.0).
-- The content check (tools/content/parity.luau): the port's content after init is upstream's, but for what
-- port/content-pending.json lists, and that list only shrinks.

local assert = require("./assert")
local DrawBlock = require("../src/core/world/draw/DrawBlock") :: any
local DrawDefault = require("../src/core/world/draw/DrawDefault") :: any
local parity = require("../tools/content/parity")
local lib = require("../tools/content/lib")
local Blocks = require("../src/core/content/Blocks")
local Bits = require("../src/core/arc/struct/Bits")
local Color = require("../src/core/arc/graphics/Color")
local ContentData = require("../src/core/content/ContentData")
local ObjectSet = require("../src/core/arc/struct/ObjectSet")
local Pal = require("../src/core/graphics/Pal")
local Seq = require("../src/core/arc/struct/Seq")
local Items = require("../src/core/content/Items")
local Liquids = require("../src/core/content/Liquids")
local Vars = require("../src/core/Vars")
local Weathers = require("../src/core/content/Weathers")

local function without(list: { string }, key: string): { string }
	local out = {}
	for _, k in list do
		if k ~= key then
			table.insert(out, k)
		end
	end
	return out
end

local function with(list: { string }, key: string): { string }
	local out = table.clone(list)
	table.insert(out, key)
	return out
end

local function report(result: parity.Result): string
	local lines = {}
	for i = 1, math.min(#result.failures, 10) do
		local m = result.failures[i]
		table.insert(lines, `{m.ref}: {m.why}`)
	end
	for _, key in result.stale do
		table.insert(lines, `stale pending: {key}`)
	end
	return table.concat(lines, "\n")
end

local built = false
local function check(pending: { string }?): parity.Result
	local result = parity.check(pending, built)
	built = true
	return result
end

-- Runs a test with mismatches in the content, since the port's has none: every unit type's allowLegStep is the other
-- way around, and build-tower has no unit type.
local function broken(test: () -> ()): () -> ()
	return function()
		check()
		local units, tower = Vars.content:units(), Blocks.buildTower
		local unitType = tower.unitType
		local function flip()
			for _, unit in units do
				unit.allowLegStep = not unit.allowLegStep
			end
		end
		flip()
		tower.unitType = nil
		local ok, err = pcall(test)
		flip()
		tower.unitType = unitType
		if not ok then
			error(err, 0)
		end
	end
end

local UNIT, TOWER = "unit", "block/build-tower"

return {
	["the content after init is upstream's, but for what is pending"] = function()
		local result = check()
		assert.equal(parity.readPending(), {}, "nothing is pending")
		assert.truthy(
			#result.failures == 0 and #result.stale == 0,
			"run lune run tools/content parity:\n" .. report(result)
		)
		assert.truthy(result.compared > 0, "it compares something")
	end,

	["a mismatch nothing pending covers fails"] = broken(function()
		local result = check({ TOWER })
		assert.truthy(#result.failures > 0)
		local found = nil
		for _, m in result.failures do
			if m.ref == "unit/corvus" and m.field == "allowLegStep" then
				found = m
			end
		end
		assert.truthy(found ~= nil, "corvus's allowLegStep mismatches")
		assert.equal(#result.stale, 0)
	end),

	["no entry is a stand-in now, so block is compared and its mismatches are fields"] = broken(function()
		-- build1, a ConstructBlock, used to be the stand-in here: its mismatch was itself
		-- ("... isn't ported (a stand-in)"). ConstructBlock was the last unported content
		-- class, so no entry of any type is a stand-in, block is compared instead of skipped
		-- whole, and what surfaces without "block" pending is field mismatches.
		local result = check({ UNIT })
		assert.truthy(#result.failures > 0)
		local found = nil
		for _, m in result.failures do
			assert.truthy(string.find(m.why, "(a stand-in)", 1, true) == nil, `{m.ref}: {m.why}`)
			if m.ref == "block/build-tower" and m.field == "unitType" then
				found = m
			end
		end
		assert.truthy(found ~= nil, "build-tower's unitType mismatches")
	end),

	["a pending string that covers no mismatch is stale"] = function()
		local result = check(with(parity.readPending(), "item.hardness"))
		assert.equal(#result.failures, 0)
		assert.equal(table.concat(result.stale, ","), "item.hardness")
		result = check(with(parity.readPending(), "item/copper.hardness"))
		assert.equal(table.concat(result.stale, ","), "item/copper.hardness")
	end,

	["a pending entry covers its fields, and a field of a type covers it in every entry"] = broken(function()
		-- corvus's allowLegStep is the entry-field mismatch these forms have to cover.
		local pending = { TOWER }
		local result = check(pending)
		local failing = #result.failures
		local corvus, legStep = 0, 0
		for _, m in result.failures do
			if m.ref == "unit/corvus" then
				corvus += 1
			end
			if m.field == "allowLegStep" then
				legStep += 1
			end
		end
		assert.truthy(corvus > 0 and legStep > 0, "corvus's allowLegStep mismatches on its own")
		result = check(with(pending, "unit/corvus"))
		assert.equal(#result.failures, failing - corvus, "corvus's fields")
		result = check(with(pending, "unit/corvus.allowLegStep"))
		assert.equal(#result.failures, failing - 1)
		result = check(with(pending, "unit.allowLegStep"))
		assert.equal(#result.failures, failing - legStep)
	end),

	["unit targetFlags match, Java's nulls among them"] = function()
		local result = check()
		for _, m in result.failures do
			assert.truthy(m.field ~= "targetFlags", `{m.ref}: {m.why}`)
		end
	end,

	["a class pending covers its entries, an anonymous class that only sets fields counting as its superclass"] = broken(
		function()
			check()
			local classes: { [string]: boolean } = {}
			for _, entry in ContentData.entries("unit") do
				local class = if entry["$anon"] and #entry["$overrides"] == 0
					then entry["$extends"]
					else entry["$class"]
				classes[`unit:{class}`] = true
			end
			local pending = { TOWER }
			local names = {}
			for key in classes do
				table.insert(names, key)
			end
			table.sort(names)
			for _, key in names do
				table.insert(pending, key)
			end
			local result = check(pending)
			assert.equal(#result.failures, 0, report(result))
			assert.equal(#result.stale, 0, report(result))
			result = check(without(pending, "unit:mindustry.type.UnitType"))
			assert.truthy(#result.failures > 0)
			assert.equal(result.failures[1].class, "mindustry.type.UnitType")
			-- A type pending whole that is compared (unit, and block since ConstructBlock: neither
			-- has a stand-in left) can take narrower strings; only one skipped whole refuses them,
			-- and no type is skipped whole now.
			result = check({ TOWER, UNIT, "unit:mindustry.type.UnitType" })
			assert.equal(table.concat(result.stale, ","), "")
			result = check({ UNIT, "block:mindustry.world.blocks.defense.BuildTurret" })
			assert.equal(table.concat(result.stale, ","), "", "build-tower's unitType gives the class string work")
			result = check({ UNIT, TOWER, "block:mindustry.world.Block" })
			assert.equal(
				table.concat(result.stale, ","),
				"block:mindustry.world.Block",
				"stale in the plain way: plain Blocks match, so it covers nothing"
			)
		end
	),

	["a narrower string under a compared type is stale only if it covers nothing"] = broken(function()
		local result = check({ UNIT, "block/build-tower" })
		assert.equal(table.concat(result.stale, ","), "", "build-tower's unitType gives the entry string work")
		result = check({ UNIT, TOWER, "block/duo" })
		assert.equal(table.concat(result.stale, ","), "block/duo", "duo matches whole, so its string covers nothing")
	end),

	["it compares numbers to the bit, and null to nil"] = function()
		check()
		assert.equal(parity.compare(lib.number("0.1"), 0.10000000149011612), nil)
		assert.truthy(parity.compare(lib.number("0.1"), 0.1) ~= nil, "a double isn't the float")
		assert.equal(parity.compare(lib.NULL, nil), nil)
		assert.truthy(parity.compare(lib.NULL, 0) ~= nil)
		assert.equal(parity.compare({ ["$float"] = "NaN" }, 0 / 0), nil)
		assert.equal(parity.compare({ ["$double"] = "0.8" }, 0.8), nil)
	end,

	["a Java array's nulls count in its length, which is the array's n, and its values are at their own indices"] = function()
		check()
		-- An object's class counts, even without a field to tell it by.
		local entry: any = { ["$class"] = "mindustry.world.draw.DrawDefault" }
		local marked: any = { ["$class"] = "mindustry.world.draw.DrawDefault" }
		assert.equal(parity.compare(entry, DrawDefault.new()), nil)
		assert.truthy(parity.compare(entry, DrawBlock.new()) ~= nil, "its superclass isn't it")
		assert.truthy(parity.compare(entry, marked) ~= nil, "after init no plain table is left")
		assert.equal(parity.compare(entry, marked, true), nil, "before it one stands for its class")
		assert.truthy(parity.compare(entry, {}, true) ~= nil)
		local anonymous = { ["$class"] = "X$1", ["$extends"] = "mindustry.world.draw.DrawBlock", ["$overrides"] = {} }
		assert.equal(parity.compare(anonymous, DrawBlock.new()), nil)
		assert.truthy(parity.compare(anonymous, DrawDefault.new()) ~= nil, "it overrides nothing, so it's no subclass")
		anonymous["$overrides"] = { "draw" }
		assert.equal(parity.compare(anonymous, DrawDefault.new()), nil)
		assert.equal(parity.compare({ 1, lib.NULL, lib.NULL }, table.pack(1, nil, nil)), nil)
		assert.equal(parity.compare({ lib.NULL, lib.NULL }, { n = 2 }), nil)
		assert.equal(parity.compare({ lib.NULL, 2 }, table.pack(nil, 2)), nil)
		assert.truthy(parity.compare({ 1, lib.NULL, lib.NULL }, { 1 }) ~= nil, "one of another length")
		assert.truthy(parity.compare({ lib.NULL }, {}) ~= nil, "an empty one")
		assert.truthy(parity.compare({ 1, lib.NULL, lib.NULL }, { n = 3 }) ~= nil)
		assert.truthy(parity.compare({ 1, lib.NULL, 2 }, table.pack(1, nil, nil)) ~= nil)
		assert.truthy(parity.compare({ lib.NULL, 2 }, { 2 }) ~= nil, "a null before a value still has to be null")
		-- an array that says how long it is compares whole
		assert.equal(parity.compare({ 1, lib.NULL }, { [1] = 1, n = 2 }), nil)
		assert.equal(parity.compare({ lib.NULL, 2, lib.NULL }, { [2] = 2, n = 3 }), nil)
		assert.truthy(parity.compare({ 1, lib.NULL }, { [1] = 1, n = 3 }) ~= nil)
		assert.truthy(parity.compare({ lib.NULL, lib.NULL }, { n = 1 }) ~= nil)
	end,

	["it compares content by reference and colors by their text"] = function()
		check()
		assert.equal(parity.compare({ ["$ref"] = "item/copper" }, Items.copper), nil)
		assert.truthy(parity.compare({ ["$ref"] = "item/lead" }, Items.copper) ~= nil)
		assert.equal(parity.compare({ ["$color"] = "596ab8ff" }, Color.valueOf("596ab8ff")), nil)
		assert.truthy(parity.compare({ ["$color"] = "596ab8ff" }, Color.valueOf("596ab9ff")) ~= nil)
	end,

	["colors are the objects they are in Java: shared, a static field's, or a field's own"] = function()
		local function mismatches(object: any, field: string, color: any): { string }
			check()
			local before = object[field]
			object[field] = color(before)
			local found = {}
			for _, m in check().failures do
				table.insert(found, `{m.ref}{m.why}`)
			end
			object[field] = before
			return found
		end
		local function copy(color: any): any
			return color:cpy()
		end
		local got = mismatches(Weathers.sandstorm, "noiseColor", copy)
		assert.equal(#got, 1)
		assert.truthy(string.find(got[1], "^weather/sandstorm%.noiseColor: expected the shared color %d+, got another"))
		assert.equal(
			mismatches(Blocks.duo, "heatColor", copy),
			{ "block/duo.heatColor: expected mindustry.graphics.Pal.turretHeat itself, got another color" }
		)
		assert.equal(
			mismatches(Blocks.overdriveProjector, "baseColor", function()
				return Pal.redLight
			end),
			{
				"block/overdrive-projector.baseColor: expected a color of its own, got a static field's color",
			}
		)
	end,

	["it compares a list in order and a set by its members"] = function()
		check()
		local refs = { { ["$ref"] = "item/copper" }, { ["$ref"] = "item/lead" } }
		assert.equal(parity.compare(refs, Seq.with(Items.copper, Items.lead)), nil)
		assert.truthy(parity.compare(refs, Seq.with(Items.lead, Items.copper)) ~= nil)
		assert.truthy(parity.compare(refs, Seq.with(Items.copper)) ~= nil)
		local set = ObjectSet.new()
		set:add(Items.lead)
		set:add(Items.copper)
		assert.equal(parity.compare(refs, set), nil)
		set:add(Liquids.water)
		assert.truthy(parity.compare(refs, set) ~= nil)
	end,

	["a Bits compares by its words"] = function()
		check()
		local bits = Bits.new()
		for _, i in { 1, 2, 3 } do
			bits:set(i)
		end
		assert.equal(parity.compare({ ["$class"] = "arc.struct.Bits", bits = { 14 } }, bits), nil)
		assert.truthy(parity.compare({ ["$class"] = "arc.struct.Bits", bits = { 46 } }, bits) ~= nil)
		assert.truthy(parity.compare({ ["$class"] = "arc.struct.Bits", bits = { 14, 0 } }, bits) ~= nil)
	end,

	["an object met again is the same object"] = function()
		check()
		local shared = { ["$class"] = "X", n = 1 }
		local expected = { ["$class"] = "Y", a = shared, b = { ["$same"] = ".a" } }
		local one = { n = 1 }
		assert.equal(parity.compare(expected, { a = one, b = one }), nil)
		assert.truthy(parity.compare(expected, { a = one, b = { n = 1 } }) ~= nil)
	end,
}
