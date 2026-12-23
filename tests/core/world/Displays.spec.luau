--!strict
-- Rodustry: original file (GPL-3.0).
-- What a block, a building and a tile show a player against data/upstream/vectors/world-displays.json
-- (tools/extract/VectorsWorldDisplays.java): Block's bars, BuildingComp's display and displayConsumption, and Tile's
-- display. Each case's whole tree and drawing after every step.
local fs = require("@lune/fs")
local assert = require("../../assert")
local entities = require("../../entities")
local json = require("../../../tools/json")
local keep = require("../../keep")
local screens = require("../../screens")
local Bar = require("../../../src/core/ui/Bar")
local Block = require("../../../src/core/world/Block")
local Blocks = require("../../../src/core/content/Blocks")
local Category = require("../../../src/core/type/Category")
local Consume = require("../../../src/core/world/consumers/Consume")
local ConsumeLiquid = require("../../../src/core/world/consumers/ConsumeLiquid")
local ConsumeLiquids = require("../../../src/core/world/consumers/ConsumeLiquids")
local ConsumePower = require("../../../src/core/world/consumers/ConsumePower")
local Core = require("../../../src/core/arc/Core")
local Fonts = require("../../../src/core/ui/Fonts")
local GameState = require("../../../src/core/core/GameState")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local Items = require("../../../src/core/content/Items")
local LiquidModule = require("../../../src/core/world/modules/LiquidModule")
local Liquids = require("../../../src/core/content/Liquids")
local LiquidStack = require("../../../src/core/type/LiquidStack")
local Num = require("../../../src/core/java/Num")
local Pal = require("../../../src/core/graphics/Pal")
local Planets = require("../../../src/core/content/Planets")
local PowerGraph = require("../../../src/core/world/blocks/power/PowerGraph")
local PowerModule = require("../../../src/core/world/modules/PowerModule")
local Team = require("../../../src/core/game/Team")
local Tile = require("../../../src/core/world/Tile")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/world-displays.json"))
local f32 = Num.f32

-- Runs as the recorder's cases do, then puts back the content's icons and names.
local function hosted(run: () -> ())
	screens.hosted(vectors, function()
		for _, font in { (Fonts :: any).def, (Fonts :: any).outline } do
			local data = font:getData()
			for _, ch in utf8.codes("0123456789.-") do
				data:setGlyph(ch, data:getGlyph(string.byte(if ch % 2 == 0 then "b" else "a")))
			end
		end
		Vars.state = GameState.new()
		Vars.player = { team = Team.sharded } :: any
		local had: { [any]: any } = {}
		for _, contents in { Vars.content:liquids(), Vars.content:blocks() } do
			for _, content in contents do
				had[content] = { content.uiIcon, content.localizedName }
			end
		end
		for _, liquid in Vars.content:liquids() do
			liquid.uiIcon = Core.atlas:find("liquid-" .. liquid.name)
			liquid.localizedName = liquid.name
		end
		local ok, err = pcall(run)
		for content, was in had do
			content.uiIcon, content.localizedName = was[1], was[2]
		end
		if not ok then
			error(err, 0)
		end
	end, vectors.texts)
end

local function made(block: any, team: any): any
	local build = block:newBuilding()
	build.block = block
	build.team = team
	build.tile = Tile.new(0, 0)
	build.tile.build = build
	return build
end

local function icon(content: any): any
	return Core.atlas:find("item-" .. content.name)
end

local function liquids(name: string): any
	local block: any = Block.new(name)
	block.hasItems, block.configurable, block.hasLiquids = true, true, true
	block.itemCapacity = 37
	block.liquidCapacity = 23
	block.consPower = ConsumePower.new(f32(3.7), 0, false)
	block.consumers = {
		ConsumeLiquid.new(Liquids.water, f32(0.1)),
		ConsumeLiquids.new(LiquidStack.with(Liquids.oil, 1, Liquids.cryofluid, 2)),
	}
	return block
end

-- A module that says it has the flow it's given.
local function flowing(module: any, has: string): any
	module.rates, module.has = {}, {}
	module.getFlowRate = function(self: any, content: any): number
		return self.rates[content.id] or 0
	end
	module[has] = function(self: any, content: any): boolean
		return self.has[content.id] == true
	end
	return module
end

local function says(text: string, optional: boolean, booster: boolean): any
	local cons: any = Consume.new()
	cons.build = function(_self: any, build: any, root: any)
		root:add(text .. build.block.localizedName)
	end
	cons.optional, cons.booster = optional, booster
	return cons
end

return keep({ Core, Vars }, {
	["a block's bars draw what Java's do"] = function()
		hosted(function()
			local blocks: { any } = {
				liquids("world-bars-all"),
				liquids("world-bars-locked"),
				Block.new("world-bars-buffered"),
				Block.new("world-bars-chosen"),
			}
			blocks[3].consPower = ConsumePower.new(0, f32(12345.6), true)
			blocks[3].hasLiquids = true
			blocks[3].liquidCapacity = 7
			blocks[3].hasItems = true
			blocks[4].hasLiquids = true
			blocks[4].liquidCapacity = 0
			blocks[4].configurable = true
			local chosen: any = nil
			local builds: { any } = {}
			local graph: any = PowerGraph.new()
			graph.produced, graph.stored = 0, 0
			graph.getPowerProduced = function(): number
				return graph.produced
			end
			graph.getBatteryStored = function(): number
				return graph.stored
			end
			for i, block in blocks do
				block:setBars()
				local build = made(block, Team.sharded)
				build.maxHealth, build.health = 340, 340
				build.items = ItemModule.new()
				build.liquids = LiquidModule.new()
				build.power = PowerModule.new()
				build.power.graph = graph
				builds[i] = build
			end
			blocks[4]:addLiquidBarFunc(function()
				return chosen
			end)
			blocks[4]:addBar("gone", function()
				return Bar.new("abc", Pal.accent, function()
					return 1
				end)
			end)
			blocks[4]:removeBar("gone")
			local function each(set: (any, number) -> ()): (number) -> ()
				return function(v)
					for _, build in builds do
						set(build, v)
					end
				end
			end
			screens.play(vectors.cases.bars, function(root)
				local rules = Vars.state.rules
				for i, build in builds do
					rules.sector = if i == 2 then Planets.serpulo.sectors:first() else nil
					root:tableCons(function(t)
						t:defaults():growX():height(18):pad(4)
						build:displayBars(t)
						t:add("ab")
					end):width(300)
					if i % 2 == 0 then
						root:row()
					end
				end
				rules.sector = nil
				blocks[4].liquidCapacity = 11
			end, {
				health = each(function(build, v)
					build.health = v
				end),
				status = each(function(build, v)
					build.power.status = v
				end),
				nan = each(function(build)
					build.power.status = 0 / 0
				end),
				produced = function(v)
					graph.produced = v
				end,
				stored = function(v)
					graph.stored = v
				end,
				enabled = each(function(build, v)
					build.enabled = v > 0
				end),
				copper = each(function(build, v)
					build.items:set(Items.copper, v)
				end),
				water = each(function(build, v)
					build.liquids:set(Liquids.water, v)
				end),
				oil = each(function(build, v)
					build.liquids:set(Liquids.oil, v)
				end),
				chosen = function(v)
					chosen = if v < 0 then nil else Vars.content:liquid(v)
				end,
				capacity = function(v)
					for _, block in blocks do
						block.liquidCapacity = v
					end
				end,
				room = function(v)
					for _, block in blocks do
						block.itemCapacity = v
					end
				end,
				battery = function(v)
					blocks[3].consPower = ConsumePower.new(0, v, true)
				end,
			})
		end)
	end,

	["a building shows what Java's does, and rows for what flows"] = function()
		hosted(function()
			local active = false
			Vars.net = {
				active = function(): boolean
					return active
				end,
			} :: any
			local items, fluids = flowing(ItemModule.new(), "hasFlowItem"), flowing(LiquidModule.new(), "hasFlowLiquid")
			local builds: { any } = {}
			for i, category in
				{
					Category.distribution,
					Category.liquid,
					Category.production,
					Category.distribution,
					Category.distribution,
					Category.liquid,
				}
			do
				local n = i - 1
				local block: any = Block.new("world-shows-" .. n)
				block.localizedName = string.sub("ab ca", 1, 1 + n % 5)
				block.uiIcon = icon(Vars.content:item(n))
				block.category = category
				block.displayFlow = n ~= 4
				block.consumers =
					{ says("a", false, false), says("b", true, true), says("c", true, false), says("bb", false, true) }
				block:setBars()
				local build = made(block, if n == 3 then Team.crux else Team.sharded)
				build.maxHealth, build.health = 100, 77
				if n ~= 1 then
					build.items = items
				end
				if n ~= 5 then
					build.liquids = fluids
				end
				if n ~= 2 then
					build.lastAccessed = "bab"
				end
				builds[i] = build
			end
			local shown: any
			screens.play(vectors.cases.building, function(root)
				root:add("abc"):row()
				root:tableCons(function(t)
					shown = t
				end):width(330)
				root:add("cab")
			end, {
				show = function(v)
					shown:clear()
					builds[v + 1]:display(shown)
				end,
				active = function(v)
					active = v > 0
				end,
				item = function(v)
					items.has[v] = true
				end,
				noitem = function(v)
					items.has[v] = false
				end,
				liquid = function(v)
					fluids.has[v] = true
				end,
				rates = function(v)
					for i = 0, 63 do
						items.rates[i], fluids.rates[i] = f32(v * (i + 1)), f32(v / (i + 1))
					end
				end,
			})
		end)
	end,

	["a building deselects only itself, and only on a client"] = function()
		entities.content()
		local build, other = made(Block.new("world-deselects"), Team.sharded), {}
		local hidden = 0
		local selected: any = build
		Vars.control = {
			input = {
				config = {
					getSelected = function(): any
						return selected
					end,
					hideConfig = function()
						hidden += 1
					end,
				},
			},
		} :: any
		Vars.headless = false
		build:deselect()
		assert.equal(hidden, 1)
		selected = other
		build:deselect()
		assert.equal(hidden, 1)
		selected = build
		Vars.headless = true
		build:deselect()
		assert.equal(hidden, 1)
	end,

	["a tile shows its block, its overlay or its floor, as Java's does"] = function()
		hosted(function()
			local all: any = Blocks
			for i, block in
				{
					all.stone,
					all.sand,
					all.oreCopper,
					all.graphiticWall,
					all.stoneWall,
					all.wallOreBeryllium,
					all.air,
				}
			do
				block.uiIcon = icon(Vars.content:item(i - 1))
				block.localizedName = string.sub("abc cab", 1, i)
			end
			local tiles = {}
			for i, on in
				{
					{ all.stone, all.air, all.air },
					{ all.sand, all.air, all.air },
					{ all.stone, all.oreCopper, all.air },
					{ all.sand, all.oreCopper, all.graphiticWall },
					{ all.stone, all.wallOreBeryllium, all.stoneWall },
					{ all.stone, all.air, all.stoneWall },
					{ all.stone, all.air, all.air },
				}
			do
				local tile: any = Tile.new(0, 0)
				tile.floorField, tile.overlayField, tile.blockField = on[1], on[2], on[3]
				tiles[i] = tile
			end
			local block: any = Block.new("world-shows-tile")
			block.localizedName = "bbb"
			block.uiIcon = icon(Items.lead)
			tiles[7].build = made(block, Team.sharded)
			screens.play(vectors.cases.tile, function(root)
				for _, tile in tiles do
					root:tableCons(function(t)
						tile:display(t)
					end):width(330)
					root:add("c"):row()
				end
			end, {})
		end)
	end,
})
