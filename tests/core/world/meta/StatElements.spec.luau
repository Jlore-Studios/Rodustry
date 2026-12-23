--!strict
-- Rodustry: original file (GPL-3.0).
-- What the StatValues put in a table, element by element against Java's: tools/extract/VectorsPower.java (Trees) writes
-- data/upstream/vectors/statelements.json, and says there how a tree is written. tests/stattrees.luau has this side of it.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local stattrees = require("../../../stattrees")

local Attribute = require("../../../../src/core/world/meta/Attribute")
local Color = require("../../../../src/core/arc/graphics/Color")
local ContentType = require("../../../../src/core/ctype/ContentType")
local Core = require("../../../../src/core/arc/Core")
local GameState = require("../../../../src/core/core/GameState")
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local ItemStack = require("../../../../src/core/type/ItemStack")
local LiquidStack = require("../../../../src/core/type/LiquidStack")
local Num = require("../../../../src/core/java/Num")
local ObjectFloatMap = require("../../../../src/core/arc/struct/ObjectFloatMap")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local PayloadStack = require("../../../../src/core/type/PayloadStack")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Stat = require("../../../../src/core/world/meta/Stat")
local StatValues = require("../../../../src/core/world/meta/StatValues")
local Stats = require("../../../../src/core/world/meta/Stats")
local Table = require("../../../../src/core/arc/scene/ui/layout/Table")
local Team = require("../../../../src/core/game/Team")
local TextureRegionDrawable = require("../../../../src/core/arc/scene/style/TextureRegionDrawable")
local Tile: any = require("../../../../src/core/world/Tile")
local Vars = require("../../../../src/core/Vars")

local f32 = Num.f32

local NULL = table.freeze({})
local java: any = json.decode(fs.readFile("data/upstream/vectors/statelements.json"), { null = NULL })

local tree, tableOf, parts = stattrees.tree, stattrees.table, stattrees.parts

-- An argument as the vectors write it: a float is its bits, a list of stacks the stacks.
local function given(v: any): any
	if v == NULL then
		return nil
	elseif type(v) == "table" and v[1] == "f" then
		return Num.intBitsToFloat(v[2])
	elseif type(v) == "table" then
		local stacks = {}
		for i, stack in v do
			local item: any = Vars.content:item(stack[1])
			stacks[i] = if item ~= nil
				then ItemStack.new(item, stack[2])
				else LiquidStack.new(Vars.content:liquid(stack[1]), given(stack[2]))
		end
		return stacks
	end
	return v
end

local function flammable(content: any): boolean
	return content.flammability > f32(0.1)
end

local function cool(liquid: any): boolean
	return liquid.temperature <= 0.5
end

local function never(_: any): boolean
	return false
end

local function multipliers(): any
	local out = ObjectFloatMap.new()
	out:put(Vars.content:item("copper"), f32(1.7))
	out:put(Vars.content:item("titanium"), f32(0.3))
	return out
end

local function named(name: string): any
	for _, kind in { "item", "liquid", "unit", "block", "status" } do
		local found = Vars.content:getByName((ContentType :: any)[kind], name)
		if found ~= nil then
			return found
		end
	end
	error(`no content {name}`)
end

-- The unit and the weapons the "weapons" calls show.
local function weapons(): any
	local tree_ = { name = "trees" }
	local list = Seq.new()
	for i = 0, 7 do
		local name = if i == 3 then "" else `made-{i}`
		list:add({
			name = name,
			region = if i == 4 then Core.atlas:find("error") else stattrees.region(`made-{i}`),
			flipSprite = i == 1,
			showStatSprite = i ~= 6,
			hasStats = function(_self: any, _unit: any): boolean
				return i ~= 5
			end,
			addStats = function(_self: any, unit: any, t: any)
				t:add(`{unit.name} has {name}`)
			end,
		})
	end
	stattrees.region("made-0-preview")
	return StatValues.weapons(tree_, list)
end

local function abilities(): any
	local list = Seq.new()
	for _, name in { "a", "b", "c", "d", "e", "f" } do
		list:add({
			display = name ~= "b",
			displayTable = function(_self: any, t: any)
				t:add(name)
			end,
		})
	end
	return StatValues.abilities(list)
end

-- Each call's value, or the element it makes, by its name in the vectors.
local VALUES: { [string]: (...any) -> any } = {
	liquid = function(name: string, amount: number, perSecond: boolean): any
		return StatValues.liquid(named(name), amount, perSecond)
	end,
	liquidFilter = function(amount: number, perSecond: boolean): any
		return StatValues.liquids(flammable, amount, perSecond)
	end,
	liquids = function(period: number, perSecond: boolean?, stacks: any): any
		if perSecond == nil then
			return StatValues.liquids(period, stacks)
		end
		return StatValues.liquids(period, perSecond, stacks)
	end,
	items = function(first: any, stacks: any): any
		return if first == nil then StatValues.items(stacks) else StatValues.items(first, stacks)
	end,
	itemFilter = function(period: number?): any
		return if period == nil then StatValues.items(flammable) else StatValues.items(period, flammable)
	end,
	content = function(name: string): any
		return StatValues.content(named(name))
	end,
	contentList = function(_items: string, check: any, noneText: string?): any
		local items = Vars.content:items()
		if check == false then
			return StatValues.content(items)
		end
		return StatValues.content(
			items,
			if check == 1000
				then never
				else function(i: any): boolean
					return i.id % 2 == 0
				end,
			noneText
		)
	end,
	blocks = function(kind: string): any
		if kind == "list" then
			return StatValues.blocks(Seq.with(named("router"), named("duo")))
		end
		return StatValues.blocks(function(b: any): boolean
			return b.id % 40 == 0
		end)
	end,
	statusEffects = function(any: boolean): any
		return StatValues.statusEffects(if any then Seq.with(named("wet"), named("burning")) else Seq.new())
	end,
	blockEfficiency = function(name: string, multiplier: number, startZero: boolean): any
		return StatValues.blockEfficiency(named(name), multiplier, startZero)
	end,
	drillables = function(drillTime: number, multiplier: number, size: number, some: boolean): any
		local OreBlock = require("../../../../src/core/world/blocks/environment/OreBlock")
		return StatValues.drillables(
			drillTime,
			multiplier,
			size,
			if some then multipliers() else nil,
			OreBlock.instanceOf :: any
		)
	end,
	boosters = function(reload: number, used: number, multiplier: number, base: boolean): any
		return StatValues.boosters(reload, used, multiplier, base, cool)
	end,
	itemEffMultiplier = function(period: number, some: boolean): any
		local function efficiency(item: any): number
			return item.flammability
		end
		if some then
			return StatValues.itemEffMultiplier(efficiency, period, function(item: any): boolean
				return item.cost < 1
			end, multipliers())
		end
		return StatValues.itemEffMultiplier(efficiency, period, flammable)
	end,
	liquidEffMultiplier = function(used: number): any
		return StatValues.liquidEffMultiplier(function(l: any): number
			return l.heatCapacity
		end, used, cool)
	end,
	speedBoosters = function(unit: string, amount: number, speed: number, strength: boolean): any
		return StatValues.speedBoosters(unit, amount, speed, strength, cool)
	end,
	itemBoosters = StatValues.itemBoosters,
	weapons = function(headless: boolean): any
		Vars.headless = headless
		return weapons()
	end,
	abilities = function(headless: boolean): any
		Vars.headless = headless
		return abilities()
	end,
}

local ELEMENTS: { [string]: (...any) -> any } = {
	displayItem = function(name: string, amount: number, period: number, showName: boolean): any
		return StatValues.displayItem(named(name), amount, period, showName)
	end,
	displayItemInt = function(name: string, amount: number, period: number, showName: boolean): any
		return StatValues.displayItemInt(named(name), amount, period, showName)
	end,
	displayItemPercent = function(name: string, percent: number, showName: boolean): any
		return StatValues.displayItemPercent(named(name), percent, showName)
	end,
	stack = function(name: string, amount: number, tooltip: boolean): any
		return StatValues.stack(named(name), amount, tooltip)
	end,
	stackOf = function(name: string, amount: number?, tooltip: any): any
		local content = named(name)
		if amount == nil then
			return StatValues.stack(content)
		elseif tooltip == false then
			return StatValues.stack(content, amount, false)
		elseif tooltip == 0 then
			return StatValues.stack(content, amount)
		end
		return StatValues.stack(
			if name == "dagger" then PayloadStack.new(content, amount) else ItemStack.new(content, amount)
		)
	end,
}

local CLASSES: { [string]: () -> any } = {
	BulletType = function(): any
		return require("../../../../src/core/entities/bullet/BulletType")
	end,
	LaserBulletType = function(): any
		return require("../../../../src/core/entities/bullet/LaserBulletType")
	end,
	EmpBulletType = function(): any
		return require("../../../../src/core/entities/bullet/EmpBulletType")
	end,
	ContinuousLaserBulletType = function(): any
		return require("../../../../src/core/entities/bullet/ContinuousLaserBulletType")
	end,
}

local function bullet(from: any): any
	local made = CLASSES[from.class]().new()
	for name, value in from.fields do
		assert.truthy(made[name] ~= nil, `a {from.class} has a {name}`)
		made[name] = given(value)
	end
	if from.status ~= nil then
		made.status = named(from.status)
	end
	if from.intervalBullet ~= nil then
		made.intervalBullet = bullet(from.intervalBullet)
	end
	if from.fragBullet ~= nil then
		made.fragBullet = bullet(from.fragBullet)
	end
	if from.spawnBullets ~= nil then
		made.spawnBullets = Seq.new()
		for _, one in from.spawnBullets do
			made.spawnBullets:add(bullet(one))
		end
	end
	if from.spawnUnit ~= nil then
		local list = Seq.new()
		if from.spawnUnit ~= false then
			list:add({ bullet = bullet(from.spawnUnit) })
		end
		made.spawnUnit = { weapons = list }
	end
	return made
end

-- What a content's own class still lacks, each in a file of the lane named: the content's type, and its error, or a name
-- whose setStats stops before the stat. Any other difference fails, and one that lands is compared from then on, so its
-- line here can go whenever a lane sees it.
local WAITS: { { string } } = {
	-- world: Block.setStats' "none. unable to clog" line, for a block that holds items without a capacity.
	{ "block", "electrolyzer" },
	{ "block", "atmospheric-concentrator" },
	{ "block", "vent-condenser" },
	-- defense
	{ "block", "ForceProjector: not yet ported (UI)" },
	-- payloads
	{ "block", "UnitFactory: not yet ported (UI)" },
	{ "block", "Reconstructor: not yet ported (UI)" },
	{ "block", "UnitAssembler: not yet ported (UI)" },
	-- production
	{ "block", "Separator: not yet ported (UI)" },
	-- units: the panel an ability's text is in, and the ores a unit mines.
	{ "unit", "Ability: not yet ported" },
	{ "unit", "UnitType: not yet ported (UI)" },
}

local function waits(kind: string, what: string): boolean
	for _, wait in WAITS do
		if wait[1] == kind and string.find(what, wait[2], 1, true) ~= nil then
			return true
		end
	end
	return false
end

return keep({ Core, Vars }, {
	["every content's stats show Java's elements"] = function()
		stattrees.with(java, function()
			local wrong: { string } = {}
			local compared = 0
			for _, entry in java.content do
				local kind, name = entry[1], entry[2]
				local content: any = Vars.content:getByName((ContentType :: any)[kind], name)
				local stats: { [string]: any } = {}
				if content ~= nil then
					content.stats = Stats.new()
					-- StatTexts.spec holds the stats there are to Java's, and says what waits.
					pcall(content.setStats, content)
					for _, cat in content.stats:toMap():entries() do
						for _, stat in cat.value:entries() do
							stats[stat.key.name] = stat.value
						end
					end
				end
				for _, stat in entry[3] do
					local values = stats[stat[1]]
					for i, want in stat[2] do
						if want == NULL then
							continue
						end
						local ok, got = pcall(function(): string
							return tree(tableOf(values:get(i - 1)))
						end)
						if not ok then
							if not waits(kind, if values == nil then name else got) then
								table.insert(wrong, `{kind} {name} {stat[1]}: {got}`)
							end
						elseif got ~= want then
							table.insert(wrong, `{kind} {name} {stat[1]} {parts(got, want)}`)
						else
							compared += 1
						end
					end
				end
			end
			assert.none(wrong, "values that don't show Java's elements")
			assert.truthy(compared > 480, `{compared} values compared`)
		end)
	end,

	["every factory's elements are Java's"] = function()
		stattrees.with(java, function()
			local wrong: { string } = {}
			for i, call in java.calls do
				local name, want = call[1], call[#call]
				local args = table.create(#call - 2)
				for j = 2, #call - 1 do
					args[j - 1] = given(call[j])
				end
				local got
				if VALUES[name] ~= nil then
					got = tree(tableOf(VALUES[name](table.unpack(args, 1, #call - 2))))
				else
					got = tree(ELEMENTS[name](table.unpack(args, 1, #call - 2)))
				end
				Vars.headless = false
				if got ~= want then
					table.insert(wrong, `call {i}, {name}, {parts(got, want)}`)
				end
			end
			assert.none(wrong, "calls that don't show Java's elements")
		end)
	end,

	["a light's button picks its color"] = function()
		stattrees.with(java, function()
			local Styles: any = require("../../../../src/core/ui/Styles")
			local Icon: any = require("../../../../src/core/gen/Icon")
			Styles.cleari = ImageButton.ImageButtonStyle.new()
			Styles.cleari.imageDown = TextureRegionDrawable.new(stattrees.region("clear-down"))
			Icon.pencil = TextureRegionDrawable.new(stattrees.region("icon-pencil"))
			local block: any = named("illuminator")
			for _, case in java.lights do
				local light = block:newBuilding():create(block, Team.sharded)
				light.tile = Tile.new(3, 3)
				light.color = case[1]
				local t = Table.new()
				light:buildConfiguration(t)
				assert.equal(tree(t), case[3])
				local shown: { any } = {}
				Vars.headless = true
				Vars.ui = {
					picker = {
						show = function(_self: any, color: any, alpha: boolean, cons: (any) -> ())
							shown = { color:toString(), alpha }
							cons(Color.new():setInt(case[2]))
						end,
					},
				}
				t:getCells():first():get():fireClick()
				Vars.ui, Vars.headless = nil, false
				assert.equal(shown, { case[4], case[5] })
				assert.equal(light.color, case[6])
			end
		end)
	end,

	["a value fills a table of no cells, and of one, as Java's does"] = function()
		stattrees.with(java, function()
			local ammo = ObjectMap.new()
			ammo:put(named("copper"), CLASSES.BulletType().new(1, 9))
			local values: { [string]: any } = {
				blocks = StatValues.blocks(Attribute.heat, false, 0.5, 1, ItemStack.list(named("sand"), 3), 60, true),
				drillables = VALUES.drillables(600, 50, 4, false),
				boosters = VALUES.boosters(60, f32(0.2), 1.5, true),
				ammo = StatValues.ammo(ammo),
				itemEffMultiplier = VALUES.itemEffMultiplier(60, false),
				liquidEffMultiplier = VALUES.liquidEffMultiplier(f32(0.1)),
				speedBoosters = VALUES.speedBoosters("", f32(0.1), 1.5, true),
				itemBoosters = StatValues.itemBoosters("", 60, 1.5, 8, { ItemStack.new(named("silicon"), 1) }),
			}
			local wrong: { string } = {}
			for _, case in java.bare do
				for cells = 0, 1 do
					local t = Table.new()
					if cells == 1 then
						t:add("name")
					end
					values[case[1]](t)
					local got = tree(t)
					if got ~= case[2 + cells] then
						table.insert(wrong, `{case[1]}, {cells} cells, {parts(got, case[2 + cells])}`)
					end
				end
			end
			assert.none(wrong, "values that don't show Java's elements")
		end)
	end,

	["a reactor tells its heat on Erekir, of the planet shown or the game's"] = function()
		stattrees.with(java, function()
			local reactor: any = named("thorium-reactor")
			local Planets = require("../../../../src/core/content/Planets")
			local wrong: { string } = {}
			for i, case in java.heats do
				Vars.ui = nil
				if case[1] then
					Vars.ui = {
						planet = {
							isShown = function(): boolean
								return case[2] ~= ""
							end,
							state = { planet = (Planets :: any)[case[2]] },
						},
					}
				end
				Vars.state.state = if case[3] then GameState.State.playing else GameState.State.menu
				Vars.state.rules.planet = (Planets :: any)[case[4]]
				reactor.heatOutput = Num.intBitsToFloat(case[5])
				reactor.stats = Stats.new()
				reactor:setStats()
				Vars.ui = nil
				local values: any
				for _, cat in reactor.stats:toMap():entries() do
					values = values or cat.value:get(Stat.output)
				end
				local got = if values == nil then "none" else tree(tableOf(values:first()))
				local want = if case[6] == NULL then "none" else case[6]
				if got ~= want then
					table.insert(wrong, `case {i}, {parts(got, want)}`)
				end
			end
			assert.none(wrong, "reactors that don't tell it as Java's")
		end)
	end,

	["a list of floors follows the game and its map"] = function()
		stattrees.with(java, function()
			local maps = { {}, {} }
			local outputs = ItemStack.list(named("sand"), 3, named("scrap"), 1)
			Vars.state = GameState.new()
			local wrong: { string } = {}
			for i, list in java.maps do
				local attribute, args = (Attribute :: any)[list[1]], list[2]
				local value
				if #args <= 4 then
					value = StatValues.blocks(attribute, args[1], given(args[2]), args[3], args[4])
				else
					local some = if args[4] then outputs elseif args[7] == nil then Seq.new() else nil
					value = StatValues.blocks(
						attribute,
						args[1],
						given(args[2]),
						given(args[3]),
						some,
						given(args[5]),
						args[6],
						args[7]
					)
				end
				local t: any = nil
				for j, step in list[3] do
					Vars.state.state = if step[1] then GameState.State.playing else GameState.State.menu
					Vars.state.map = maps[step[2]]
					Vars.indexer = {
						isBlockPresent = function(_self: any, block: any): boolean
							return step[3] ~= 0 and block.id % step[3] == 0
						end,
					} :: any
					if t == nil or j == #list[3] then
						t = tableOf(value)
					else
						t:act(0)
					end
					local got = tree(t)
					if got ~= step[4] then
						table.insert(wrong, `list {i}, step {j}, {parts(got, step[4])}`)
					end
				end
			end
			assert.none(wrong, "lists that aren't Java's")
		end)
	end,

	["what bullets do is told as Java tells it, and unfolds as it does"] = function()
		stattrees.with(java, function()
			local wrong: { string } = {}
			local clicks = 0
			for i, entry in java.bullets do
				local map = ObjectMap.new()
				for _, pair in entry[1] do
					map:put(named(pair[1]), bullet(pair[2]))
				end
				Vars.headless = entry[3]
				local t = tableOf(StatValues.ammo(map, table.unpack(entry[2])))
				local got = tree(t)
				if got ~= entry[4] then
					table.insert(wrong, `bullet {i}, {parts(got, entry[4])}`)
				elseif #entry > 4 and entry[5] ~= NULL then
					clicks += 1
					for j, nth in { 1000, 2 } do
						local after = stattrees.clicked(t, nth)
						if after ~= entry[4 + j] then
							table.insert(wrong, `bullet {i}, click {j}, {parts(after, entry[4 + j])}`)
						end
					end
				end
				Vars.headless = false
			end
			assert.none(wrong, "bullets that aren't told as Java tells them")
			assert.truthy(clicks > 20, `{clicks} tables with something to unfold`)
		end)
	end,
})
