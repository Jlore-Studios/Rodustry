--!strict
-- Rodustry: original file (GPL-3.0).
-- CellLiquid (src/core/type/CellLiquid.luau): its defaults and react, and neoplasm as the content build makes it.
-- Neoplasm's values after init are the content check's (tests/ContentParity.spec.luau).

local assert = require("../../assert")
local CellLiquid = require("../../../src/core/type/CellLiquid")
local Color = require("../../../src/core/arc/graphics/Color")
local Liquid = require("../../../src/core/type/Liquid")
local Liquids = require("../../../src/core/content/Liquids")
local Num = require("../../../src/core/java/Num")
local Vars = require("../../../src/core/Vars")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

return {
	["it starts with upstream's cell and spread defaults on a liquid's"] = function()
		Vars.init()
		local liquid = CellLiquid.new("cells", Color.valueOf("c33e2b"))
		assert.equal(liquid.color:toString(), "c33e2bff")
		assert.equal(CellLiquid.new("plain").color:toString(), "000000ff")
		assert.equal(liquid.cells, 6)
		assert.equal(liquid.spreadTarget, nil)
		assert.equal(liquid.maxSpread, Num.f32(0.75))
		assert.equal(liquid.spreadConversion, Num.f32(1.2))
		assert.equal(liquid.spreadDamage, Num.f32(0.11))
		assert.equal(liquid.removeScaling, Num.f32(0.25))
		assert.equal(liquid.temperature, 0.5, "Liquid's")
		assert.equal(liquid.canStayOn.size, 0)
		assert.truthy(CellLiquid.instanceOf(liquid))
		assert.truthy(Liquid.instanceOf(liquid))
		assert.equal(CellLiquid.instanceOf(Liquid.new("ordinary")), false)
	end,

	["its cell colors start as two separate copies of white"] = function()
		Vars.init()
		local liquid = CellLiquid.new("cells")
		assert.equal(liquid.colorFrom:toString(), "ffffffff")
		assert.equal(liquid.colorTo:toString(), "ffffffff")
		assert.truthy(liquid.colorFrom ~= Color.white, "a copy")
		assert.truthy(liquid.colorTo ~= Color.white, "a copy")
		assert.truthy(liquid.colorFrom ~= liquid.colorTo, "two copies")
		liquid.colorFrom:set(Color.black)
		assert.equal(liquid.colorTo:toString(), "ffffffff")
		assert.equal(Color.white:toString(), "ffffffff")
	end,

	["neoplasm is a cell liquid that spreads into water and stays on four liquids"] = function()
		build()
		local neoplasm = Liquids.neoplasm
		assert.truthy(CellLiquid.instanceOf(neoplasm))
		assert.truthy(Liquid.instanceOf(neoplasm))
		assert.equal(neoplasm.color:toString(), "c33e2bff")
		assert.equal(neoplasm.colorFrom:toString(), "e8803fff")
		assert.equal(neoplasm.colorTo:toString(), "8c1225ff")
		assert.equal(neoplasm.cells, 6)
		assert.equal(neoplasm.spreadTarget, Liquids.water)
		assert.equal(neoplasm.capPuddles, false)
		assert.equal(neoplasm.moveThroughBlocks, true)
		assert.equal(neoplasm.incinerable, false)
		assert.equal(neoplasm.blockReactive, false)
		assert.equal(neoplasm.canStayOn.size, 4)
		assert.truthy(neoplasm.canStayOn:contains(Liquids.water))
		assert.truthy(neoplasm.canStayOn:contains(Liquids.oil))
		assert.truthy(neoplasm.canStayOn:contains(Liquids.cryofluid))
		assert.truthy(neoplasm.canStayOn:contains(Liquids.arkycite), "arkycite's initializer adds itself")
		Vars.content:init()
		assert.equal(neoplasm.spreadTarget, Liquids.water, "init keeps it")
	end,

	["it reacts only with its spread target, handing the whole amount back"] = function()
		build()
		local neoplasm = Liquids.neoplasm
		assert.equal(neoplasm:react(Liquids.water, Num.f32(3.5), nil, 0, 0), Num.f32(3.5))
		assert.equal(neoplasm:react(Liquids.oil, Num.f32(3.5), nil, 0, 0), 0)
		assert.equal(neoplasm:react(neoplasm, 1, nil, 0, 0), 0)
		Vars.init()
		local liquid = CellLiquid.new("cells")
		assert.equal(liquid:react(nil, 2, nil, 0, 0), 2, "no target and no other: upstream's null == null")
		assert.equal(liquid:react(liquid, 2, nil, 0, 0), 0)
		liquid.spreadTarget = liquid
		assert.equal(liquid:react(liquid, 2, nil, 0, 0), 2)
	end,

	["update does nothing without fire or without a target (Puddles.spec has the spread)"] = function()
		build()
		assert.equal(Vars.state.rules.fire, true, "upstream's default")
		assert.truthy(not pcall(Liquids.neoplasm.update, Liquids.neoplasm, nil), "with fire, it needs a puddle")
		Vars.state.rules.fire = false
		Liquids.neoplasm:update(nil)
		Vars.init()
		CellLiquid.new("cells"):update(nil)
	end,

	["drawing a puddle errors, as a liquid's does"] = function()
		Vars.init()
		assert.errors(function()
			CellLiquid.new("cells"):drawPuddle(nil)
		end, "not yet ported (rendering)")
	end,
}
