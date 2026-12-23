--!strict
-- Rodustry: original file (GPL-3.0).
-- The table of what each unit factory, reconstructor and assembler makes, element by element against Java's: in and out
-- of a campaign, with units banned and units unknown, and for an assembler plans that no content has.
-- data/upstream/vectors/unitoutputs.json (tools/extract/VectorsPayloads.java's unitOutputs), in tests/stattrees.luau's text.
local assert = require("../../../../assert")
local ContentType = require("../../../../../src/core/ctype/ContentType")
local Core = require("../../../../../src/core/arc/Core")
local fs = require("@lune/fs")
local Icon = require("../../../../../src/core/gen/Icon")
local ItemStack = require("../../../../../src/core/type/ItemStack")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local LiquidStack = require("../../../../../src/core/type/LiquidStack")
local Num = require("../../../../../src/core/java/Num")
local PayloadStack = require("../../../../../src/core/type/PayloadStack")
local Planets = require("../../../../../src/core/content/Planets")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Stat = require("../../../../../src/core/world/meta/Stat")
local Stats = require("../../../../../src/core/world/meta/Stats")
local stattrees = require("../../../../stattrees")
local TextureRegionDrawable = require("../../../../../src/core/arc/scene/style/TextureRegionDrawable")
local UnitAssembler = require("../../../../../src/core/world/blocks/units/UnitAssembler")
local Vars = require("../../../../../src/core/Vars")

local f32 = Num.f32

local cases: { any } = json.decode(fs.readFile("data/upstream/vectors/unitoutputs.json")).cases
-- The texts StatElements.spec's vectors are made with, which these are too.
local texts: any = json.decode(fs.readFile("data/upstream/vectors/statelements.json"))

local function unit(name: string): any
	return Vars.content:getByName(ContentType.unit, name)
end

local function items(list: { any }): { any }
	local stacks = {}
	for i = 1, #list, 2 do
		table.insert(stacks, ItemStack.new(Vars.content:item(list[i]), list[i + 1]))
	end
	return stacks
end

-- VectorsPayloads.madePlans.
local function madePlans(): any
	local many, few = Seq.new(), Seq.new()
	for i, part in { "copper-wall", "titanium-wall", "router", "duo", "conveyor", "junction", "sorter" } do
		many:add(PayloadStack.new(Vars.content:block(part), (i - 1) * 3 + 1))
	end
	few:add(PayloadStack.new(unit("dagger"), 2))
	local Plan = UnitAssembler.AssemblerUnitPlan
	local first = Plan.new(unit("dagger"), f32(60 * f32(12.34)), many)
	local second = Plan.new(unit("nova"), 90, few)
	second.itemReq =
		items({ "copper", 10, "lead", 2000, "sand", 3, "coal", 4, "titanium", 5, "thorium", 6, "silicon", 7 })
	second.liquidReq = {
		LiquidStack.new(Vars.content:liquid("water"), 0.25),
		LiquidStack.new(Vars.content:liquid("slag"), f32(1 / 7)),
	}
	local third = Plan.new(unit("crawler"), 6000, many)
	third.itemReq = items({ "copper", 10, "lead", 20, "sand", 30 })
	third.liquidReq = {}
	return Seq.with(first, second, third)
end

return keep({ Core, Vars, Icon }, {
	["what the unit blocks make shows as Java shows it"] = function()
		stattrees.with(texts, function()
			for _, name in { "cancel", "lock", "right" } do
				(Icon :: any)[name] = TextureRegionDrawable.new(stattrees.region("icon-" .. name))
			end
			assert.truthy(#cases > 0)
			local rules: any = Vars.state.rules
			for i, case in cases do
				local block: any = Vars.content:block(case[1])
				rules.sector = if case[2] then Planets.serpulo.sectors:get(15) else nil
				rules.bannedUnits:clear()
				for _, banned in case[3] do
					rules.bannedUnits:add(unit(banned))
				end
				for _, known in case[4] do
					unit(known).unlocked = true
				end
				local plans = block.plans
				if case[5] then
					block.plans = madePlans()
				end
				block.stats = Stats.new()
				block:setStats()
				local tree: string? = nil
				for _, cat in block.stats:toMap():entries() do
					local values = cat.value:get(Stat.output)
					if values ~= nil then
						tree = stattrees.tree(stattrees.table(values:first()))
					end
				end
				block.plans = plans
				for _, known in case[4] do
					unit(known).unlocked = false
				end
				assert.equal(tree, case[6], `case {i}, {case[1]}`)
			end
		end)
	end,
})
