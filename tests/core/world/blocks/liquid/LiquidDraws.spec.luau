--!strict
-- Rodustry: original file (GPL-3.0).
-- What the blocks of world/blocks/liquid, Pump, SolidPump and Fracker draw against what their Java classes draw, with the
-- game's own sprites: data/upstream/vectors/liquids-draws.json (tools/extract/VectorsLiquids.java). Every liquid block's
-- building, a conduit's plan by the plans around it, the bridges in a line of conduits, and what a pump shows where it is
-- placed. Each drawing ends with a sprite that shows the color, scale and layer it left.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local json = require("../../../../../tools/json")
local Attribute = require("../../../../../src/core/world/meta/Attribute")
local Blocks: any = require("../../../../../src/core/content/Blocks")
local BuildPlan = require("../../../../../src/core/entities/units/BuildPlan")
local Conduit = require("../../../../../src/core/world/blocks/liquid/Conduit")
local Core = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../../drawn")
local I18NBundle = require("../../../../../src/core/arc/util/I18NBundle")
local InputHandler = require("../../../../../src/core/input/InputHandler")
local LiquidBlock = require("../../../../../src/core/world/blocks/liquid/LiquidBlock")
local Num = require("../../../../../src/core/java/Num")
local Pump = require("../../../../../src/core/world/blocks/production/Pump")
local QuadTree = require("../../../../../src/core/arc/math/geom/QuadTree")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local SolidPump = require("../../../../../src/core/world/blocks/production/SolidPump")
local Sprites = require("../../../../../src/view/Sprites")
local Team = require("../../../../../src/core/game/Team")
local Tile: any = require("../../../../../src/core/world/Tile")
local Tiles: any = require("../../../../../src/core/world/Tiles")
local Time = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")
local World = require("../../../../../src/core/core/World")

local float = Num.intBitsToFloat

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-draws.json"))

local FLOATS: { [string]: boolean } = { smoothLiquid = true, pumpTime = true }

-- Runs body with the content, the sprites and a renderer that has the cracks, then puts all of it back.
local function withRenderer(body: (list: any) -> ())
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	local time, world, player, bundle = Time.time, Vars.world, Vars.player, Core.bundle
	Vars.world = World.new()
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	local cracks: { { any } } = {}
	for size = 1, 7 do
		cracks[size] = {}
		for i = 0, 7 do
			cracks[size][i + 1] = Core.atlas:find(`cracks-{size}-{i}`)
		end
	end
	Vars.renderer.blocks = { cracks = cracks, recacheBuilding = function() end }
	local ok, why = pcall(body, list)
	Time.time, Vars.world, Vars.player, Core.bundle = time, world, player, bundle
	Draw.reset()
	Draw.scl()
	Draw.z(0)
	drawn.teardownRenderer()
	if not ok then
		error(why, 0)
	end
end

-- VectorsLiquids.drawn, compared with what Java's drew.
local function check(label: string, list: any, want: any, job: () -> ())
	list:begin()
	Draw.reset()
	Draw.z(30)
	job()
	Draw.rect(Core.atlas:find("router"), 1, 2)
	Draw.reset()
	Draw.scl()
	list:finish()
	local why = drawn.difference(list, want)
	if why ~= nil then
		error(`{label}: {why}`, 0)
	end
end

local function setWorld(floors: { string }?)
	Vars.world.tiles = Tiles.new(16, 16)
	for i = 0, 255 do
		local floor = if floors == nil then Blocks.stone else Vars.content:block(floors[i + 1])
		Vars.world.tiles:seti(i, Tile.new(i % 16, i // 16, floor, Blocks.air, Blocks.air))
	end
end

local function toPlans(rows: { any }): any
	local out = Seq.new()
	for _, row in rows do
		out:add(BuildPlan.new(row[1], row[2], row[3], Vars.content:block(row[4])))
	end
	return out
end

local function planText(p: any): string
	local config = if p.config == nil then "" else ` {p.config.x} {p.config.y}`
	return `{p.x} {p.y} {p.rotation} {p.block.name}{config}`
end

return keep({}, {
	["every liquid block's building draws what Java's does"] = function()
		withRenderer(function(list)
			local base = LiquidBlock.new("rodustry-liquid")
			base.bottomRegion = Core.atlas:find("liquid-tank-bottom")
			base.liquidRegion = Core.atlas:find("mechanical-pump-liquid")
			base.topRegion = Core.atlas:find("liquid-router")
			base.liquidCapacity = 10
			local loaded: { [string]: any } = { ["rodustry-liquid"] = base }

			for n, case in java.builds do
				local block = loaded[case.block]
				if block == nil then
					block = Vars.content:block(case.block)
					block:loadIcon()
					block:load()
					loaded[case.block] = block
				end
				block.rotate = case.rotate
				block.size = case.size
				if Conduit.instanceOf(block) then
					block.padCorners = case.pad
				end
				local b = block:newBuilding():create(block, Team.sharded)
				b.tile = Tile.new(case.at[1], case.at[2])
				b.x, b.y, b.rotation = float(case.at[3]), float(case.at[4]), case.at[5]
				b.health = float(case.health)
				if b.liquids ~= nil then
					b.liquids:add(Vars.content:liquid(case.liquid), float(case.amount))
				end
				Time.time = float(case.time)
				for name, value in case.own do
					if name == "liquidDrop" then
						b.liquidDrop = if value == "-1" then nil else Vars.content:liquid(tonumber(value) :: number)
					else
						assert.truthy(b[name] ~= nil, name)
						b[name] = if FLOATS[name] then float(value) else value
					end
				end
				check(`{case.block} {n}`, list, case.draw, function()
					b:draw()
				end)
				if Conduit.instanceOf(block) then
					check(`{case.block} {n} cached`, list, case.cached, function()
						b:drawCached()
					end)
				end
			end
		end)
	end,

	["a conduit's plan joins the plans around it as Java's does"] = function()
		withRenderer(function(list)
			setWorld()
			for n, case in java.plans do
				local plans = toPlans(case.plans)
				local plan = plans:first()
				plan.block:loadIcon()
				plan.block:load()
				local from: any = plans
				if case.by == "tree" then
					local tree = QuadTree.new(Rect.new(0, 0, 128, 128))
					for _, p in plans do
						tree:insert(p)
					end
					from = InputHandler.QueryEachable.new(tree, {})
				elseif case.by == "list" then
					from = InputHandler.QueryEachable.new(nil, { Seq.new(), plans })
				end
				check(`plan {n}`, list, case.draw, function()
					Draw.alpha(float(case.alpha))
					plan.block:drawPlanRegion(plan, from)
				end)
			end
		end)
	end,

	["the plan that a square of tiles finds is Java's"] = function()
		withRenderer(function()
			for n, case in java.finds do
				local plans, other = toPlans(case.plans), toPlans(case.other)
				local tree = QuadTree.new(Rect.new(0, 0, 128, 128))
				for _, p in plans do
					tree:insert(p)
				end
				local from = InputHandler.QueryEachable.new(tree, { other })
				local function wanted(p: any): boolean
					return (p.x + p.y) % 3 == case.rest
				end
				local found = if case.size == 0
					then from:find(case.x, case.y, wanted)
					else from:find(case.x, case.y, case.size, wanted)
				local got = if found == nil
					then -1
					elseif plans:contains(found) then plans:indexOf(found, true)
					else 10 + other:indexOf(found, true)
				assert.equal(got, case.found, `find {n}`)
			end
		end)
	end,

	["a line of conduits crosses walls by the bridges Java's does"] = function()
		withRenderer(function()
			Vars.player = {
				team = function(): any
					return Team.sharded
				end,
			}
			for n, case in java.lines do
				setWorld()
				for _, wall in case.walls do
					local tile = Vars.world:tile(wall[1], wall[2])
					if wall[3] == "conduit" then
						tile:setBlock(Blocks.conduit, Team.crux, 1)
					else
						tile.blockField = Vars.content:block(wall[3])
					end
				end
				local plans = toPlans(case.before)
				local block = plans:first().block
				local bridge = block.bridgeReplacement
				if not case.bridge then
					block.bridgeReplacement = nil
				end
				block:handlePlacementLine(plans)
				block.bridgeReplacement = bridge
				local got, want = {}, {}
				for _, p in plans do
					table.insert(got, planText(p))
				end
				for _, row in case.after do
					table.insert(want, table.concat(row, " "))
				end
				assert.equal(got, want, `line {n}`)
			end
		end)
	end,

	["a pump shows where it is placed what Java's does"] = function()
		withRenderer(function(list)
			Core.bundle = I18NBundle.createEmptyBundle()
			Core.bundle:getProperties():put("bar.pumpspeed", "pumps {0}")
			Core.bundle:getProperties():put("bar.efficiency", "makes {0}%")
			for _, liquid in Vars.content:liquids() do
				liquid:loadIcon()
			end
			local text: { any } = {}
			local function placed(pump: any): any
				function pump.drawPotentialLinks(_self: any, x: number, y: number)
					table.insert(text, { "links", x, y } :: { any })
				end
				function pump.drawPlaceText(_self: any, s: string, x: number, y: number, valid: boolean): number
					table.insert(text, { "text", s, x, y, valid } :: { any })
					return 24.5
				end
				return pump
			end
			local pump, solid = placed(Pump.new("rodustry-placed")), placed(SolidPump.new("rodustry-placedsolid"))
			local attributes: { any } = { Attribute.water, Attribute.oil, Attribute.heat }
			local map = -1
			for n, case in java.places do
				if case.map ~= map then
					map = case.map
					setWorld(java.maps[map + 1])
				end
				local block = if case.solid then solid else pump
				block.size = case.size
				block.offset = (case.size + 1) % 2 * 4
				block.pumpAmount = float(case.pumpAmount)
				solid.baseEfficiency = float(case.base)
				solid.attribute = attributes[case.attribute]
				table.clear(text)
				check(`place {n}`, list, case.draw, function()
					block:drawPlace(case.x, case.y, 0, case.valid)
				end)
				assert.equal(text, case.text, `place {n}`)
			end
		end)
	end,
})
