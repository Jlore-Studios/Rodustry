--!strict
-- Rodustry: original file (GPL-3.0).
-- The buildings of world/blocks/liquid, Pump, SolidPump and Fracker against their Java classes, method by method:
-- data/upstream/vectors/liquids-buildings.json holds what upstream's did (tools/extract/VectorsLiquids.java), by float
-- bits. What a method calls on Building (dumpLiquid, timer, edelta, nearby) is given and logged on both sides, so this
-- holds these classes alone. Whole worlds are the parity scenarios'.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local ArmoredConduit = require("../../../../../src/core/world/blocks/liquid/ArmoredConduit")
local ChainedBuilding = require("../../../../../src/core/world/blocks/distribution/ChainedBuilding")
local Conduit = require("../../../../../src/core/world/blocks/liquid/Conduit")
local Fracker = require("../../../../../src/core/world/blocks/production/Fracker")
local LAccess = require("../../../../../src/core/logic/LAccess")
local LiquidBridge = require("../../../../../src/core/world/blocks/liquid/LiquidBridge")
local LiquidJunction = require("../../../../../src/core/world/blocks/liquid/LiquidJunction")
local LiquidModule = require("../../../../../src/core/world/modules/LiquidModule")
local LiquidRouter = require("../../../../../src/core/world/blocks/liquid/LiquidRouter")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Num = require("../../../../../src/core/java/Num")
local Pump = require("../../../../../src/core/world/blocks/production/Pump")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local SolidPump = require("../../../../../src/core/world/blocks/production/SolidPump")
local Tile = require("../../../../../src/core/world/Tile")
local Time = require("../../../../../src/core/arc/util/Time")
local Vars = require("../../../../../src/core/Vars")

local cases: { any } = json.decode(fs.readFile("data/upstream/vectors/liquids-buildings.json"))

local float, f32 = Num.intBitsToFloat, Num.f32

-- A float's bits. A result the port forgot to round is no float, and fails here rather than round now.
local function bits(x: number): number
	if x == x and f32(x) ~= x then
		error(`{x} isn't rounded to a float`, 2)
	end
	return Num.floatToRawIntBits(x)
end

local blocks: { [string]: any } = {}
local function withContent()
	if next(blocks) == nil then
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		blocks.conduit = Conduit.new("rodustry-conduit")
		blocks.router = LiquidRouter.new("rodustry-router")
		blocks.pump = Pump.new("rodustry-pump")
		blocks.solidPump = SolidPump.new("rodustry-solid")
		blocks.fracker = Fracker.new("rodustry-fracker")
		blocks.armored = ArmoredConduit.new("rodustry-armored")
		blocks.junction = LiquidJunction.new("rodustry-junction")
		blocks.bridge = LiquidBridge.new("rodustry-bridge")
	end
end

local function liquid(id: number): any
	return Vars.content:liquid(id)
end

-- What a building under test is given, and what it called.
type Given = { log: { any }, delta: number, edelta: number, timer: boolean }

local function given(): Given
	return { log = {}, delta = 1, edelta = 1, timer = false }
end

local function take(g: Given): { any }
	local log = g.log
	g.log = {}
	return log
end

-- A building of the block's class, whose calls to Building's methods are given and logged.
local function build(block: any, g: Given): any
	local b: any = setmetatable({}, block.buildClass)
	block.buildClass.construct(b, block)
	b.block = block
	b.liquids = LiquidModule.new()
	b.delta = function(): number
		return g.delta
	end
	b.edelta = function(): number
		return g.edelta
	end
	b.dumpLiquid = function(_: any, of: any, scaling: any, outputDir: any)
		assert.equal(scaling, nil)
		assert.equal(outputDir, nil)
		table.insert(g.log, { "dumpLiquid", of.id })
	end
	b.consume = function()
		table.insert(g.log, { "consume" })
	end
	b.noSleep = function()
		table.insert(g.log, { "noSleep" })
	end
	b.sleep = function()
		table.insert(g.log, { "sleep" })
	end
	return b
end

-- Every case of a kind, each failure naming its case. Time.delta and Mathf's rand are as they were afterwards.
local function each(kind: string, atLeast: number, check: (any) -> ())
	withContent()
	local delta = Time.delta
	local count = 0
	local ok, message = pcall(function()
		for i, case in cases do
			if case.kind == kind then
				count += 1
				local good, err = pcall(check, case)
				if not good then
					error(`case {i} ({kind}): {err}`, 0)
				end
			end
		end
	end)
	Time.delta = delta
	if not ok then
		error(message, 0)
	end
	assert.truthy(count >= atLeast, `{count} cases of {kind}`)
end

local function solid(case: any)
	local block = blocks[case.kind]
	local g = given()
	block.size = case.size
	-- the environment's value of an attribute is GameState's: here it is the case's
	block.attribute = if case.hasAttribute
		then {
			env = function(): number
				return float(case.env)
			end,
		} :: any
		else nil
	block.result = liquid(case.result)
	block.liquidCapacity = float(case.capacity)
	block.pumpAmount = float(case.pumpAmount)
	block.updateEffectChance = float(case.chance)
	block.updateEffect = {
		at = function(_: any, x: number, y: number)
			table.insert(g.log, { "effect", bits(x), bits(y) } :: { any })
		end,
	}
	block.itemUseTime = float(case.itemUseTime)
	local b = build(block, g)
	b.x, b.y = float(case.x), float(case.y)
	b.boost, b.validTiles = float(case.boost), float(case.validTiles)
	Mathf.rand:setSeed(case.seed)
	for i, step in case.steps do
		Time.delta, g.delta, g.edelta = float(step[1]), float(step[2]), float(step[3])
		b.efficiency = float(step[4])
		if float(step[5]) >= 0 then
			b.liquids:set(block.result, float(step[5]))
		end
		b:updateTile()
		assert.equal({
			bits(b.warmupField),
			bits(b.pumpTime),
			bits(b.lastPump),
			bits(b:typeLiquid()),
			if b.liquidDrop == nil then -1 else b.liquidDrop.id,
			bits(b:warmup()),
			bits(b:totalProgress()),
			b:shouldConsume(),
			bits(b:sense(LAccess.efficiency)),
			bits(b:sense(LAccess.totalLiquids)),
			bits(b.accumulator or 0),
			take(g),
		}, {
			step[6],
			step[7],
			step[8],
			step[9],
			tonumber(step[10]) :: any,
			step[11],
			step[12],
			step[13],
			step[14],
			step[15],
			step[16],
			step[17],
		}, `step {i}`)
	end
	b:pickedUp()
	assert.equal({ bits(b.boost), bits(b.validTiles) }, case.picked)
end

-- A tile over the case's floors.
local function under(case: any): any
	local linked = Seq.new()
	for _, name in case.under do
		local floor = Vars.content:block(name[1])
		linked:add({
			floor = function(): any
				return floor
			end,
		})
	end
	return {
		x = 20,
		y = 30,
		getLinkedTiles = function(): any
			return linked
		end,
	}
end

local function dropId(b: any): string
	return if b.liquidDrop == nil then "-1" else tostring(b.liquidDrop.id)
end

return {
	["A pump finds the liquid and how much of it is under it"] = function()
		each("pumpProximity", 30, function(case)
			local g = given()
			blocks.pump.size = case.size
			local b = build(blocks.pump, g)
			b.tile = under(case)
			assert.equal(
				{ bits(b.warmupField), bits(b.totalProgressField), bits(b.consTimer), bits(b.amount), dropId(b) },
				case.made
			)
			b.amount, b.liquidDrop = 7, liquid(0)
			b:onProximityUpdate()
			assert.equal({ bits(b.amount), dropId(b) }, case.found)
			assert.equal(take(g), case.log)
		end)
	end,

	["A solid pump finds its ground and what it adds, and leaves PumpBuild's update out"] = function()
		each("solidProximity", 30, function(case)
			local g = given()
			local block = blocks.solidPump
			local attribute: any = if case.hasAttribute then {} else nil
			block.size, block.attribute, block.baseEfficiency = case.size, attribute, float(case.baseEfficiency)
			block.sumAttribute = function(_: any, attr: any, x: number, y: number): number
				table.insert(g.log, { "sumAttribute", attr == attribute, x, y } :: { any })
				return float(case.sum)
			end
			local b = build(block, g)
			b.tile = under(case)
			assert.equal({
				bits(b.warmupField),
				bits(b.pumpTime),
				bits(b.boost),
				bits(b.validTiles),
				bits(b.lastPump),
				bits(b.amount),
				dropId(b),
			}, case.made)
			b.validTiles = 5
			local ok, err = pcall(b.onProximityUpdate, b)
			block.sumAttribute = nil
			assert.truthy(ok, tostring(err))
			assert.equal({ bits(b.boost), bits(b.validTiles), bits(b.amount), dropId(b) }, case.found)
			assert.equal(take(g), case.log)
		end)
	end,

	["A conduit blends and caps by what is around it"] = function()
		each("conduitProximity", 60, function(case)
			local g = given()
			local ours, theirs = {}, {}
			local beside: { [string]: any } = {
				ours = { team = ours, block = { hasLiquids = true } },
				theirs = { team = theirs, block = { hasLiquids = true } },
				dry = { team = ours, block = { hasLiquids = false } },
			}
			local block = blocks.conduit
			local tile = {}
			block.buildBlending = function(_: any, on: any, rotation: number, directional: any, world: boolean): any
				table.insert(g.log, { "buildBlending", on == tile, rotation, directional == nil, world } :: { any })
				return case.blend
			end
			local b = build(block, g)
			b.team, b.tile, b.rotation = ours, tile, case.rotation
			b.recache = function()
				table.insert(g.log, { "recache" })
			end
			b.front = function(): any
				return beside[case.front]
			end
			b.back = function(): any
				return beside[case.back]
			end
			assert.equal(
				{ bits(b.smoothLiquid), b.blendbits, b.xscl, b.yscl, b.blending, b.capped, b.backCapped } :: { any },
				case.made
			)
			local ok, err = pcall(b.onProximityUpdate, b)
			block.buildBlending = nil
			assert.truthy(ok, tostring(err))
			assert.equal({ b.blendbits, b.xscl, b.yscl, b.blending, b.capped, b.backCapped } :: { any }, case.found)
			assert.equal(take(g), case.log)
		end)
	end,

	["A conduit moves its liquid on, wakes while it holds any and smooths what it shows"] = function()
		each("conduit", 80, function(case)
			local block = blocks.conduit
			local g = given()
			block.liquidCapacity, block.leaks = float(case.capacity), case.leaks
			local b = build(block, g)
			b.timer = function(_: any, index: number, ticks: number): boolean
				table.insert(g.log, { "timer", index == block.timerFlow, bits(ticks) } :: { any })
				return g.timer
			end
			b.moveLiquidForward = function(_: any, leaks: boolean, of: any): number
				table.insert(g.log, { "moveLiquidForward", leaks, of.id } :: { any })
				return 0
			end
			b.smoothLiquid = float(case.smooth)
			for i, step in case.steps do
				Time.delta, g.timer = float(step[1]), step[2]
				b.liquids:reset(liquid(step[3]), float(step[4]))
				b:updateTile()
				assert.equal({ bits(b.smoothLiquid), take(g) }, { step[5], step[6] }, `step {i}`)
			end
		end)
	end,

	["A liquid bridge moves its liquid once it has warmed up, and dumps it unlinked"] = function()
		each("bridge", 60, function(case)
			local g = given()
			local b = build(blocks.bridge, g)
			local other = {}
			b.moveLiquid = function(_: any, next: any, of: any): number
				table.insert(g.log, { "moveLiquid", next == other, of.id } :: { any })
				return float(case.flow)
			end
			b.dumpLiquid = function(_: any, of: any, scaling: number)
				table.insert(g.log, { "dumpLiquid", of.id, bits(scaling) } :: { any })
			end
			local held = tonumber(case.liquid) :: number
			if held >= 0 then
				b.liquids:add(liquid(held), 3)
			end
			b.warmupField, b.moved = float(case.warmup), case.before
			b:updateTransport(other)
			assert.equal({ b.moved, take(g) } :: { any }, { case.moved, case.moves })
			b:doDump()
			assert.equal(take(g), case.dumps)
		end)
	end,

	["A liquid router dumps what it holds"] = function()
		each("router", 6, function(case)
			local g = given()
			local b = build(blocks.router, g)
			b.liquids:add(liquid(case.liquid), 3)
			b:updateTile()
			assert.equal(take(g), case.log)
		end)
	end,

	["A pump fills, consumes, warms up and dumps as Java's does"] = function()
		each("pump", 160, function(case)
			local block = blocks.pump
			local g = given()
			block.liquidCapacity, block.pumpAmount = float(case.capacity), float(case.pumpAmount)
			block.consumeTime, block.warmupSpeed = float(case.consumeTime), float(case.warmupSpeed)
			local b = build(block, g)
			assert.equal({ b.warmupField, b.totalProgressField, b.consTimer, b.amount }, { 0, 0, 0, 0 })
			local drop = tonumber(case.drop) :: number
			b.liquidDrop = if drop < 0 then nil else liquid(drop)
			b.amount = float(case.amount)
			for i, step in case.steps do
				Time.delta, g.delta, g.edelta = float(step[1]), float(step[2]), float(step[3])
				b.efficiency, b.enabled = float(step[4]), step[5]
				if float(step[6]) >= 0 then
					b.liquids:set(b.liquidDrop, float(step[6]))
				end
				b:updateTile()
				assert.equal({
					bits(b.warmupField),
					bits(b.totalProgressField),
					bits(b.consTimer),
					bits(if b.liquidDrop == nil then 0 else b.liquids:get(b.liquidDrop)),
					bits(b:warmup()),
					bits(b:progress()),
					bits(b:totalProgress()),
					b:shouldConsume(),
					bits(b:sense(LAccess.efficiency)),
					bits(b:sense(LAccess.totalLiquids)),
					take(g),
				}, {
					step[7],
					step[8],
					step[9],
					step[10],
					step[11],
					step[12],
					step[13],
					step[14] :: any,
					step[15],
					step[16],
					step[17],
				}, `step {i}`)
			end
			b:pickedUp()
			assert.equal(bits(b.amount), case.picked)
		end)
	end,

	["A solid pump draws from the ground, and its effect takes Java's random numbers"] = function()
		each("solidPump", 120, solid)
	end,

	["A fracker uses its items on time, and stops with its warmup falling"] = function()
		each("fracker", 120, solid)
	end,

	["Conduits, armored conduits and routers take liquid from where Java's do"] = function()
		each("accept", 600, function(case)
			local g = given()
			local b = build(blocks[case.block], g)
			b.tile = if case.placed then Tile.new(20, 20) else nil
			b.rotation = case.rotation
			b.liquids:reset(liquid(case.has), float(case.amount))
			local tile = Tile.new(case.sourceX, case.sourceY)
			local source: any = {
				block = Vars.content:block(case.source),
				tile = tile,
				proximity = Seq.new(),
				relativeTo = function(_: any, x: number, y: number): number
					return tile:absoluteRelativeTo(x, y)
				end,
			}
			assert.truthy(source.block ~= nil, case.source)
			if case.near then
				source.proximity:add(b)
			end
			assert.equal(b:acceptLiquid(if case.itself then b else source, liquid(case.asks)), case.accepts)
			assert.equal(take(g), case.log)
		end)
	end,

	["A junction passes liquid straight on, or keeps it"] = function()
		each("junction", 60, function(case)
			local g = given()
			local b = build(blocks.junction, g)
			b.tile = Tile.new(20, 20)
			b.enabled = case.enabled
			local next: any = {
				block = Vars.content:block(if case.isJunction then "reinforced-liquid-junction" else "liquid-router"),
				acceptLiquid = function(): boolean
					return case.accepts
				end,
			}
			next.getLiquidDestination = function(_: any, from: any, of: any): any
				table.insert(g.log, { "destination", from == b, of.id } :: { any })
				return next
			end
			b.nearby = function(_: any, rotation: number): any
				table.insert(g.log, { "nearby", rotation })
				return if case.exists then next else nil
			end
			local tile = Tile.new(case.sourceX, case.sourceY)
			local source = {
				relativeTo = function(_: any, x: number, y: number): number
					return tile:absoluteRelativeTo(x, y)
				end,
			}
			local to = b:getLiquidDestination(source, liquid(case.liquid))
			assert.truthy(rawequal(to, if case.passes then next else b), "where it goes")
			assert.equal(take(g), case.log)
		end)
	end,

	["A dragged conduit becomes a junction where Java's does"] = function()
		local became = 0
		each("replacement", 160, function(case)
			local content = Vars.content
			local tile = {
				block = function(): any
					return content:block(case.on)
				end,
			}
			local plan = {
				x = 10,
				y = 10,
				rotation = case.rotation,
				block = content:block(case.plan),
				tile = function(): any
					return if case.exists then tile else nil
				end,
				build = function(): any
					return { rotation = case.onRotation }
				end,
			}
			local plans = Seq.new()
			for _, around in case.plans do
				plans:add({ x = around[1], y = around[2], block = content:block(around[3]) })
			end
			local becomes = content:block(case.asked):getReplacement(plan, plans)
			assert.equal(becomes.name, case.becomes)
			if case.becomes ~= case.asked then
				became += 1
			end
		end)
		assert.truthy(became >= 10, `{became} became junctions`)
	end,

	["A conduit's next is the conduit ahead of it"] = function()
		withContent()
		local b = build(blocks.conduit, given())
		assert.equal(b[ChainedBuilding], true, "a conduit is a ChainedBuilding")
		b.rotation = 2
		local ahead: any = nil
		b.tile = {
			nearby = function(_: any, rotation: number): any
				assert.equal(rotation, 2)
				return ahead
			end,
		}
		assert.equal(b:next(), nil, "the map's edge")
		ahead = { build = nil }
		assert.equal(b:next(), nil, "an empty tile")
		ahead = { build = build(blocks.router, given()) }
		assert.equal(b:next(), nil, "a router")
		ahead = { build = build(blocks.armored, given()) }
		assert.truthy(rawequal(b:next(), ahead.build), "an armored conduit is a conduit")
	end,
}
