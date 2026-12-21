--!strict
-- Rodustry: original file (GPL-3.0).
-- StatCat, Stat, StatUnit, BlockStatus, Stats and StatValues.fixValue against Java (data/upstream/vectors/stats.json,
-- by tools/extract/Vectors.java), and Block's unit-cap stat through setBars.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Block = require("../../../../src/core/world/Block")
local BlockStatus = require("../../../../src/core/world/meta/BlockStatus")
local JavaEnum = require("../../../../src/core/java/JavaEnum")
local Num = require("../../../../src/core/java/Num")
local Stat = require("../../../../src/core/world/meta/Stat")
local StatCat = require("../../../../src/core/world/meta/StatCat")
local StatUnit = require("../../../../src/core/world/meta/StatUnit")
local Stats = require("../../../../src/core/world/meta/Stats")
local StatValues = require("../../../../src/core/world/meta/StatValues")
local Vars = require("../../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))

local function shape(stats: any): string
	local parts = {}
	for _, entry in stats:toMap():entries() do
		for _, inner in entry.value:entries() do
			table.insert(parts, `{entry.key.name}>{inner.key.name}:{inner.value.size}`)
		end
	end
	return table.concat(parts, ";")
end

return {
	["StatCat.all and Stat.all are Java's, name, id and category"] = function()
		assert.equal(#vectors.cats, StatCat.all.size, "category count")
		for i, want in vectors.cats do
			local cat = StatCat.all:get(i - 1)
			assert.equal(cat.name, want.name, want.name)
			assert.equal(cat.id, want.id, want.name)
		end
		assert.equal(#vectors.stats, Stat.all.size, "stat count")
		for i, want in vectors.stats do
			local stat = Stat.all:get(i - 1)
			assert.equal(stat.name, want.name, want.name)
			assert.equal(stat.id, want.id, want.name)
			assert.equal(stat.category.name, want.cat, want.name)
		end
		assert.equal(Stat.maxUnits.category, StatCat.general)
		assert.equal(Stat["unitType"].category, StatCat["function"])
	end,

	["every StatUnit's name, space and icon are Java's"] = function()
		for _, want in vectors.units do
			local unit = StatUnit[want.field]
			assert.equal(unit.name, want.name, want.field)
			assert.equal(unit.space, want.space, want.field)
			if want.icon == nil then
				assert.equal(unit.icon, nil, want.field)
			else
				local chars = {}
				for _, cp in want.icon do
					table.insert(chars, utf8.char(cp))
				end
				assert.equal(unit.icon, table.concat(chars), want.field)
			end
		end
		assert.equal(StatUnit.none:localized(), "")
	end,

	["BlockStatus holds Java's colors in order"] = function()
		local values = JavaEnum.values(BlockStatus)
		assert.equal(#vectors.statuses, #values, "status count")
		for i, want in vectors.statuses do
			assert.equal(values[i].name, want.name, want.name)
			assert.equal(values[i].ordinal, want.ordinal, want.name)
			assert.equal(values[i].color:toString(), want.color, want.name)
		end
	end,

	["StatValues.fixValue is Java's autoFixed text"] = function()
		for _, want in vectors.fixes do
			assert.equal(StatValues.fixValue(Num.intBitsToFloat(want.bits)), want.text, want.text)
		end
	end,

	["the Stats script replays: dirty, sorting, remove and replace"] = function()
		local ops = vectors.script
		local stats = Stats.new()
		assert.equal(stats.useCategories, false)
		assert.equal(stats.intialized, false)
		assert.equal(stats.timePeriod, -1)
		assert.equal(stats.dirty, ops[1].dirty, "fresh dirty")
		assert.equal(shape(stats), ops[1].shape, "fresh shape")

		stats:add(Stat.health, 100)
		stats:add(Stat.powerUse, 2.5, StatUnit.powerSecond)
		stats:add(Stat.armor, 3, StatUnit.none)
		stats:add(Stat.health, true)
		assert.equal(stats.dirty, ops[2].dirty, "adds dirty")
		assert.equal(stats.dirty, ops[3].dirty, "toMap dirty before")
		assert.equal(shape(stats), ops[3].shape, "toMap shape")
		assert.equal(stats.dirty, false, "toMap clears dirty")

		stats:addPercent(Stat.speed, 0.456)
		stats:remove(Stat.range)
		assert.equal(stats.dirty, ops[4].dirty, "percent dirty")
		assert.equal(shape(stats), ops[4].shape, "percent shape")

		stats:remove(Stat.health)
		stats:replace(Stat.armor, StatValues.bool(false))
		stats:add(Stat.size, "@x@", { 3, 3 })
		assert.equal(shape(stats), ops[5].shape, "removeReplace shape")

		local want = ops[6]
		assert.equal(StatCat.all.size, want.catCount, "cats before custom")
		assert.equal(Stat.all.size, want.statCount, "stats before custom")
		local zeta = StatCat.new("zeta")
		local custom = Stat.new("custom", zeta)
		assert.equal(zeta.id, want.catId, "custom category id")
		assert.equal(custom.id, want.statId, "custom stat id")
		assert.equal(Stat.armor:compareTo(Stat.health), want.cmp, "compareTo")
		-- Other specs share this process: put the registries back.
		Stat.all:pop()
		StatCat.all:pop()
	end,

	["a StatValue's display errors on the UI, and localized on the bundle"] = function()
		local value = StatValues.number(1, StatUnit.none)
		assert.errors(function()
			value({})
		end, "not yet ported", "display")
		assert.errors(function()
			Stat.health:localized()
		end, "Core.bundle", "localized")
		assert.errors(function()
			StatValues.displayItem({})
		end, "not yet ported", "displayItem")
	end,

	["Block.setBars adds the maxUnits stat and computeStats runs Block.setStats"] = function()
		local oldState, oldContent = Vars.state, Vars.content
		Vars.init()
		local ok, err = pcall(function()
			local block = Block.new("stats-test-block")
			block.unitCapModifier = -3
			block:setBars()
			assert.equal(block.stats.dirty, true, "setBars' add is dirty")
			assert.equal(shape(block.stats), "general>maxUnits:1", "maxUnits shape")

			block.unitCapModifier = 0
			local computed = block:computeStats()
			assert.equal(computed, block.stats)
			assert.equal(computed.useCategories, true, "Block.setStats sets useCategories")
			-- size, then health only if synthetic: a plain Block is neither updated nor destructible by default.
			assert.equal(shape(computed), "general>size:1", "computeStats shape")
		end)
		Vars.state, Vars.content = oldState, oldContent
		if not ok then
			error(err, 0)
		end
	end,
}
