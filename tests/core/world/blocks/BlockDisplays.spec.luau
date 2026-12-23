--!strict
-- Rodustry: original file (GPL-3.0).
-- What the environment, heat and production blocks show of themselves against data/upstream/vectors/block-displays.json
-- (tools/extract/VectorsPowerBlocks.java): the editor's color, letter and number, a separator's results, and every bar.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local screens = require("../../../screens")

local AttributeCrafter = require("../../../../src/core/world/blocks/production/AttributeCrafter")
local Attribute: any = require("../../../../src/core/world/meta/Attribute")
local BeamDrill = require("../../../../src/core/world/blocks/production/BeamDrill")
local Blocks: any = require("../../../../src/core/content/Blocks")
local Button = require("../../../../src/core/arc/scene/ui/Button")
local CharacterOverlay: any = require("../../../../src/core/world/blocks/environment/CharacterOverlay")
local Color = require("../../../../src/core/arc/graphics/Color")
local ColoredFloor: any = require("../../../../src/core/world/blocks/environment/ColoredFloor")
local ColoredWall: any = require("../../../../src/core/world/blocks/environment/ColoredWall")
local Core = require("../../../../src/core/arc/Core")
local Drill = require("../../../../src/core/world/blocks/production/Drill")
local Fonts: any = require("../../../../src/core/ui/Fonts")
local GameState: any = require("../../../../src/core/core/GameState")
local HeatConductor = require("../../../../src/core/world/blocks/heat/HeatConductor")
local HeatCrafter: any = require("../../../../src/core/world/blocks/production/HeatCrafter")
local HeatProducer = require("../../../../src/core/world/blocks/heat/HeatProducer")
local Items: any = require("../../../../src/core/content/Items")
local ItemStack: any = require("../../../../src/core/type/ItemStack")
local JavaString = require("../../../../src/core/java/JavaString")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local OreBlock: any = require("../../../../src/core/world/blocks/environment/OreBlock")
local Pump = require("../../../../src/core/world/blocks/production/Pump")
local RuneOverlay: any = require("../../../../src/core/world/blocks/environment/RuneOverlay")
local Separator: any = require("../../../../src/core/world/blocks/production/Separator")
local Stat = require("../../../../src/core/world/meta/Stat")
local Stats = require("../../../../src/core/world/meta/Stats")
local Team = require("../../../../src/core/game/Team")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Vars: any = require("../../../../src/core/Vars")
local WallCrafter = require("../../../../src/core/world/blocks/production/WallCrafter")

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/block-displays.json"))

-- The content is initialized, as the recorder has its blocks: their bars are made then.
Vars.init()
Vars.content:createBaseContent()
Vars.content:init()

-- Runs as the recorder's cases do, its liquids named as they are, then puts those and the picker back.
local function hosted(run: () -> ())
	local ui, state, indexer, liquids = Vars.ui, Vars.state, Vars.indexer, {}
	local ok, e = pcall(screens.hosted, vectors, function()
		for _, font in { Fonts.def, Fonts.outline } do
			local data = font:getData()
			local chars, count = JavaString.toChars(CharacterOverlay.chars .. "zıſµéÿ'")
			for i = 0, count - 1 do
				local ch = buffer.readu16(chars, i * 2)
				if data:getGlyph(ch) == nil or ch ~= 97 and ch ~= 98 and ch ~= 99 then
					data:setGlyph(ch, data:getGlyph(if ch % 2 == 0 then 98 else 97))
				end
			end
		end
		for _, liquid in Vars.content:liquids() do
			liquids[liquid] = liquid.localizedName
			liquid.localizedName = liquid.name
		end
		run()
	end, vectors.texts)
	for liquid, name in liquids do
		liquid.localizedName = name
	end
	Vars.ui, Vars.state, Vars.indexer = ui, state, indexer
	if not ok then
		error(e, 0)
	end
end

-- The nth element of a class in the scene, from 1.
local function nth(class: any, n: number): any
	local found: { any } = {}
	Core.scene.root:forEach(function(e)
		if Obj.instanceOf(e, class) then
			table.insert(found, e)
		end
	end)
	return found[n]
end

-- One of the recorder's configs, from 0: false is none.
local function config(n: number): any
	local value = vectors.configs[n + 1]
	return if value == false then nil else value
end

local function told(block: any): string
	return if block.lastConfig == nil then "none" else tostring(block.lastConfig)
end

local function field(case: any, block: any)
	hosted(function()
		local says: { string } = {}
		screens.play(case, function(root)
			for i = 0, #vectors.configs - 1 do
				block.lastConfig = config(i)
				block:buildEditorConfig(root)
				root:row()
			end
		end, {
			type = function(v)
				local f = nth(TextField, 4)
				f:setProgrammaticChangeEvents(true)
				block.lastConfig = -7
				f:setText(vectors.typed[v + 1])
				table.insert(says, `{f:isValid()} {f:getText()} {told(block)}`)
			end,
		}, says)
	end)
end

local classes: { [string]: any } = {
	AttributeCrafter = AttributeCrafter,
	BeamDrill = BeamDrill,
	Drill = Drill,
	HeatConductor = HeatConductor,
	HeatCrafter = HeatCrafter,
	HeatProducer = HeatProducer,
	Pump = Pump,
	WallCrafter = WallCrafter,
}

local function float(bits: any): any
	return if type(bits) == "number" then Num.intBitsToFloat(bits) else bits
end

return keep({ Core, Vars }, {
	["the editor picks a colored floor's color and a colored wall's"] = function()
		hosted(function()
			local floor, wall = ColoredFloor.new("shown-floor"), ColoredWall.new("shown-wall")
			floor.defaultColor = Color.valueOf("4a5b6c7d")
			floor.lastConfig, wall.lastConfig = floor.defaultColor:rgba(), wall.defaultColor:rgba()
			local says: { string } = {}
			local back = 0
			Vars.ui = {
				picker = {
					showColor = function(_self: any, color: any, alpha: boolean, consumer: (any) -> ())
						table.insert(says, `{color:toString()} {alpha} `)
						consumer(Color.new(back))
					end,
				},
			}
			local ops: { [string]: (number) -> () } = {}
			for i, block in { floor, wall } do
				ops[`config{i - 1}`] = function(v)
					block.lastConfig = config(v)
				end
				ops[`press{i - 1}`] = function(v)
					back = config(v)
					nth(Button, i):fireClick()
					table.insert(says, told(block))
				end
			end
			screens.play(vectors.cases.colors, function(root)
				floor:buildEditorConfig(root)
				wall:buildEditorConfig(root)
			end, ops, says)
		end)
	end,

	["the editor takes a letter"] = function()
		field(vectors.cases.letters, CharacterOverlay.new("shown-letters"))
	end,

	["the editor takes a rune's number"] = function()
		field(vectors.cases.runes, RuneOverlay.new("shown-runes"))
	end,

	["a separator's stats show its results"] = function()
		hosted(function()
			local made, one = Separator.new("shown-separator"), Separator.new("shown-one")
			made.results =
				ItemStack.with(Items.copper, 1, Items.sand, 2, Items.lead, 3, Items.sporePod, 1000, Items.titanium, 7)
			one.results = ItemStack.with(Items.scrap, 3)
			local hundred = Separator.new("shown-hundred")
			hundred.results = ItemStack.with(Items.copper, 29, Items.lead, 57, Items.scrap, 14)
			local had = {}
			local ok, e = pcall(screens.play, vectors.cases.separators, function(root: any)
				for _, block in { Blocks.separator, Blocks.disassembler, made, one, hundred } do
					had[block] = block.stats
					block.stats = Stats.new()
					block:setStats()
					root:tableCons(function(t: any)
						block.stats:toMap():get(Stat.output.category):get(Stat.output):peek()(t)
					end):row()
				end
			end, {})
			for block, stats in had do
				block.stats = stats
			end
			if not ok then
				error(e, 0)
			end
		end)
	end,

	["what a block's size multiplies is rounded at each step"] = function()
		hosted(function()
			-- The attribute's list shows in a game alone, whose map has one kind of vent.
			Vars.state = GameState.new()
			Vars.state:set(GameState.State.playing)
			Vars.indexer = {
				isBlockPresent = function(_self: any, block: any): boolean
					return block == Blocks.redStoneVent
				end,
			}
			local icon = Blocks.redStoneVent.uiIcon
			Blocks.redStoneVent.uiIcon = Core.atlas:find("vent-shown")
			local ok, e = pcall(screens.play, vectors.cases.products, function(root: any)
				for i, case in vectors.products do
					local name, size, number = case[1], case[2], float(case[3])
					local block = classes[name].new(`shown-sized-{i - 1}`)
					local stat = Stat.drillSpeed
					if name == "Pump" then
						block.pumpAmount = number
						stat = Stat.output
					elseif name == "AttributeCrafter" then
						block.boostScale, block.baseEfficiency, block.attribute = number, 0, Attribute.steam
						stat = Stat.tiles
					else
						block.drillTime = number
					end
					block.size = size
					block.stats = Stats.new()
					block:setStats()
					root:tableCons(function(t: any)
						block.stats:toMap():get(stat.category):get(stat):peek()(t)
					end):row()
				end
			end, {})
			Blocks.redStoneVent.uiIcon = icon
			if not ok then
				error(e, 0)
			end
		end)
	end,

	["an ore's name says when it's a wall's"] = function()
		hosted(function()
			for _, case in vectors.ores do
				local item = Vars.content:item(case[1])
				local ore = OreBlock.new(`shown-ore-{case[2]}{case[1]}`, item)
				ore.wallOre = case[2]
				ore:setup(item)
				assert.equal(ore.localizedName, case[3])
			end
		end)
	end,

	["every bar shows what Java's does"] = function()
		hosted(function()
			local compared = 0
			for i, case in vectors.bars do
				local name, fields, sets, liquids, bars = table.unpack(case, 1, 5)
				local block: any
				if fields then
					block = classes[name].new(`made-{i}`)
					for key, value in fields do
						block[key] = float(value)
					end
					block:setBars()
				else
					block = Vars.content:block(name)
				end
				local b = block:newBuilding():create(block, Team.sharded)
				for key, value in sets do
					-- A field that shares its name with a method has the Field suffix.
					local own = if type(b[key]) == "function" then key .. "Field" else key
					assert.equal(type(b[own]), "number", `{name}.{own}`)
					b[own] = float(value)
				end
				for liquid, amount in liquids do
					b.liquids:set(Vars.content:liquid(liquid), float(amount))
				end
				local at = `{i}, {name}`
				local keys = block.barMap:keys():toSeq()
				assert.equal(keys.size, #bars, `{at}: bars`)
				for k, want in bars do
					local key = keys:get(k - 1)
					assert.equal(key, want[1], `{at}: bar {k}`)
					local bar = block.barMap:get(key)(b)
					local value = bar.value
					bar:act(0)
					local got = { key, bar.nameText, bar.color:toString() }
					assert.equal(got, { want[1], want[2], want[3] }, at)
					assert.equal(Num.floatToIntBits(value), want[4], `{at}, {key}: value`)
					assert.equal(Num.floatToIntBits(bar.fraction()), want[5], `{at}, {key}: fraction`)
					compared += 1
				end
			end
			assert.truthy(compared > 2000, `{compared} bars`)
		end)
	end,
})
