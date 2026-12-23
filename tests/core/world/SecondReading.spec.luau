--!strict
-- Rodustry: original file (GPL-3.0).
-- What the second reading of world/ against its Java found, each held to data/upstream/vectors/saves-reading.json
-- (tools/extract/VectorsSavesReading.java): item counts by a multiplier, sums and flow rates that a float rounds, a
-- processor whose links lost their building or whose config is broken, the configs that a power node sends, the icons of
-- a DrawBlockParts, and drawers at the ticks where their phase wraps.
local fs = require("@lune/fs")
local assert = require("../../assert")
local drawers = require("../../drawers")
local drawn = require("../../drawn")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Block = require("../../../src/core/world/Block")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local ConfigEvent = require("../../../src/core/game/EventType").ConfigEvent
local ConsumeItemDynamic = require("../../../src/core/world/consumers/ConsumeItemDynamic")
local Core = require("../../../src/core/arc/Core")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local DrawBlockParts = require("../../../src/core/world/draw/DrawBlockParts")
local DrawMulti = require("../../../src/core/world/draw/DrawMulti")
local DrawRegion = require("../../../src/core/world/draw/DrawRegion")
local Events = require("../../../src/core/arc/Events")
local Groups: any = require("../../../src/core/gen/Groups")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../src/core/type/ItemStack")
local LiquidModule = require("../../../src/core/world/modules/LiquidModule")
local LVar = require("../../../src/core/logic/LVar")
local Liquid = require("../../../src/core/type/Liquid")
local Num = require("../../../src/core/java/Num")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Team: any = require("../../../src/core/game/Team")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local TypeIO: any = require("../../../src/core/io/TypeIO")
local Vars: any = require("../../../src/core/Vars")
local Writes = require("../../../src/core/arc/util/io/Writes")

local vectors = json.decode(fs.readFile("data/upstream/vectors/saves-reading.json"))

local function float(bits: number): number
	return Num.intBitsToFloat(bits)
end

local function hex(bytes: buffer): string
	return (string.gsub(buffer.tostring(bytes), ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

local function unhex(text: string): buffer
	return buffer.fromstring((string.gsub(text, "%x%x", function(pair)
		return string.char(tonumber(pair, 16) :: number)
	end)))
end

-- The game with its content, as a server has it, and the clock put back after.
local function game(run: () -> ()): () -> ()
	return function()
		local time, delta = Time.time, Time.delta
		Vars.init()
		Vars.headless = true
		Vars.initWorld()
		Vars.content:createBaseContent()
		Vars.content:init()
		local ok, err = pcall(run)
		Time.time, Time.delta = time, delta
		if not ok then
			error(err, 0)
		end
	end
end

local function named(name: string): any
	return Vars.content:block(name)
end

local function item(name: string): any
	return Vars.content:item(name)
end

local function plains()
	Groups.clear()
	Vars.world:loadGenerator(30, 30, function(tiles: any)
		for x = 0, 29 do
			for y = 0, 29 do
				tiles:set(x, y, Tile.new(x, y, named("stone"), named("air"), named("air")))
			end
		end
	end)
end

local function place(name: string, x: number, y: number): any
	local tile = Vars.world:tile(x, y)
	tile:setBlock(named(name), Team.sharded, 0)
	return tile.build
end

-- Runs with the regions of VectorsView, and a renderer that holds what drawing reads.
local function drawing(run: (any) -> ())
	local list = drawn.setupRenderer()
	local ok, err = pcall(run, list)
	Draw.reset()
	Draw.z(0)
	drawn.teardownRenderer()
	if not ok then
		error(err, 0)
	end
end

return keep({ Core, Vars }, {
	["has takes as many items as Java's for a multiplier"] = game(function()
		for _, case in vectors.has do
			local multiplier = float(case.multiplier)
			for amount, fewest in case.fewest do
				local stacks = { ItemStack.new(item("silicon"), amount) }
				local items = ItemModule.new()
				items:set(item("silicon"), fewest)
				local at = `{amount} at {multiplier}`
				assert.truthy(items:has(stacks, multiplier), `{at} takes {fewest}`)
				if fewest > 0 then
					items:remove(item("silicon"), 1)
					assert.equal(items:has(stacks, multiplier), false, `{at} doesn't take {fewest - 1}`)
				end
				assert.equal(ItemModule.empty:has(stacks, multiplier), case.empty[amount], `{at}, the empty module`)
			end
		end
	end),

	["a factory runs from the count that its multiplier asks"] = game(function()
		Vars.state.rules.unitCostMultiplier = Num.f32(0.7)
		local block = named("air-factory")
		local build = block:newBuilding():create(block, Team.sharded)
		build.currentPlan = 0
		local consume: any
		for _, one in block.consumers do
			if ConsumeItemDynamic.instanceOf(one) then
				consume = one
			end
		end
		for count, want in vectors.factory do
			assert.equal(consume:efficiency(build), float(want), `with {count - 1} silicon`)
			build.items:add(item("silicon"), 1)
		end
	end),

	["sums are floats at every step"] = game(function()
		for i, case in vectors.sums do
			local items = ItemModule.new()
			for id, amount in case.items do
				if amount > 0 then
					items:add(Vars.content:item(id - 1), amount)
				end
			end
			local sum = items:sum(function(held, amount)
				return Num.f32(held.flammability * amount)
			end)
			assert.equal(sum, float(case.sum), `case {i}`)
		end
	end),

	["flow rates are floats"] = game(function()
		Time.time = 1000
		for i, case in vectors.flows do
			local liquid = case.liquid ~= nil
			local module: any = if liquid then LiquidModule.new() else ItemModule.new()
			local content = if liquid then Vars.content:liquid("water") else item("copper")
			for tick, want in case.rates do
				Time.time += 20
				module:updateFlow()
				assert.equal(module:getFlowRate(content), float(want), `case {i}, tick {tick}`)
				module:handleFlow(
					content,
					if liquid then float(case.liquid) else case.items[(tick - 1) % #case.items + 1]
				)
			end
			module:stopFlow()
		end
		-- the timers of the two classes are static: back to where a game starts
		Time.time = 0
		for _, module: any in { ItemModule.new(), LiquidModule.new() } do
			module:updateFlow()
			module:stopFlow()
		end
	end),

	["a link that lost its building keeps its place until the next update"] = game(function()
		local at = { { 12, 10 }, { 10, 12 }, { 8, 10 }, { 10, 8 } }
		for _, case in vectors.lost do
			plains()
			local build = place("micro-processor", 10, 10)
			for _, a in at do
				place("router", a[1], a[2])
			end
			local function same(want: any, when: string)
				local where = `{case.gone} gone, then {case["then"]}, {when}`
				local got = {}
				for i = -1, #want.links do
					local index, to = LVar.new("at"), LVar.new("to")
					index:setnum(i)
					build:readLVar(index, to)
					table.insert(got, if to.objval ~= nil then to.objval:pos() else false)
				end
				assert.equal(got, want.got, where)
				assert.equal(build.executor.linkIds.size, want.ids, where)
				assert.equal(build.linksVar.numval, want.count, where)
			end
			local function link(i: number)
				build:configured(nil, Point2.pack(at[i + 1][1], at[i + 1][2]))
			end
			build:updateCode('print "a"')
			for i = 0, 2 do
				link(i)
			end
			build:updateTile()
			same(case.before, "before")
			Vars.world:tile(at[case.gone + 1][1], at[case.gone + 1][2]):remove()
			link(case["then"])
			same(case.after, "after")
			build:updateTile()
			same(case.next, "next")
		end
	end),

	["code that isn't UTF-8 is read as Java reads it"] = game(function()
		for _, case in vectors.codes do
			plains()
			local build = place("micro-processor", 10, 10)
			build:configured(nil, unhex(case.config))
			assert.equal(hex(buffer.fromstring(build.code)), case.code)
		end
	end),

	["a config that ends early stays as it is, and any other error goes on"] = game(function()
		for i, case in vectors.points do
			local config = unhex(case.config)
			local ok, made = pcall(function()
				return named("micro-processor"):pointConfig(config, function(p: any)
					if case.throwing then
						error("the transformer's own", 0)
					end
					p:set(-p.y, p.x)
				end)
			end)
			local got = if not ok then "throws" elseif made == config then "same" else "made"
			assert.equal(got, case.result, `case {i}: {made}`)
		end
	end),

	["a node tapped twice sends the points that Java's does"] = game(function()
		local told: { any } = {}
		Events.on(ConfigEvent, function(e: any)
			table.insert(told, e.value)
		end)
		local node: any
		for i, case in vectors.taps do
			if (i - 1) % 3 == 0 then
				plains()
				node = place("power-node", 10, 10)
				if case.near == 1 then
					place("battery", 13, 10)
				end
				node.power.links:clear()
			end
			table.clear(told)
			node:onConfigureBuildTapped(node)
			local out = ByteArrayOutputStream.new()
			TypeIO.writeObject(Writes.new(DataOutputStream.new(out)), told[1])
			assert.equal(hex(out:toByteArray()), case.bytes, `tap {i}`)
			assert.equal(node.power.links.size, case.links, `tap {i}`)
		end
	end),

	["a drawer with parts has an icon only if it has a preview"] = game(function()
		drawing(function()
			for _, name in { "reading-some-preview", "reading-some-top", "reading-none-top" } do
				Core.atlas:addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
			end
			for _, case in vectors.icons do
				local block = Block.new(case.block)
				local parts = DrawBlockParts.new()
				local both = DrawMulti.new({ DrawRegion.new("-top"), DrawBlockParts.new() })
				parts:load(block)
				both:load(block)
				assert.equal(drawn.regionNames(parts:icons(block)), case.alone, case.block)
				assert.equal(drawn.regionNames(both:icons(block)), case.beside, case.block)
			end
		end)
	end),

	["a phase wraps at the tick that Java's does"] = game(function()
		drawing(function(list)
			local failures = {}
			for i, entry in vectors.drawers do
				local block = named("silicon-smelter")
				local drawer = drawers.class(entry.class).new()
				if entry.class == "DrawBubbles" then
					drawer.color:set(Num.f32(0x74 / 255), Num.f32(0x57 / 255), Num.f32(0xce / 255), 1)
				end
				drawer:load(block)
				local why = drawers.difference(list, drawer, block, entry.case)
				if why ~= nil then
					table.insert(failures, `{i} {entry.class}: {why}`)
				end
			end
			assert.equal(failures, {})
		end)
	end),

	["a liquid bridge draws its liquid from the amount that Java's does"] = game(function()
		plains()
		drawing(function(list)
			local block = named("reinforced-bridge-conduit")
			block:load()
			local frames: { { any } } = { {}, {} }
			for i, name in { "plain", "wide" } do
				for j = 1, Liquid.animationFrames do
					frames[i][j] = Core.atlas:find(name)
				end
			end
			Vars.renderer.fluidFrames = frames
			Time.time = 0
			for i, case in vectors.bridges do
				local build = block:newBuilding():create(block, Team.sharded)
				build.tile = Tile.new(3, 4)
				build.x, build.y = 24, 32
				build.liquids:set(Vars.content:liquid("water"), float(case.amount))
				list:begin()
				Draw.z(30)
				build:draw()
				list:finish()
				assert.equal(drawn.difference(list, case.drawn), nil, `amount {i}`)
				Draw.reset()
			end
		end)
	end),
})
