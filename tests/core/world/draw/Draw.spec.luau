--!strict
-- Rodustry: original file (GPL-3.0).
-- The crafter and generator drawers (src/core/world/draw, and arc's Blending) against Java: every
-- constructor case's fields replayed from data/upstream/vectors/drawers.json (tools/extract/Vectors.java),
-- floats by their bits, colors by their text, an Interp by its samples; then the live hooks by hand
-- (DrawMulti's delegation order, the plan and load guards, DrawBlock's icons and expectCrafter, the
-- adoption of dumped drawers, and what rendering and the atlas error on).

local assert = require("../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local lib = require("../../../../tools/content/lib")
local Blending = require("../../../../src/core/arc/graphics/Blending")
local Block = require("../../../../src/core/world/Block")
local Color = require("../../../../src/core/arc/graphics/Color")
local DrawArcSmelt = require("../../../../src/core/world/draw/DrawArcSmelt")
local DrawBlock = require("../../../../src/core/world/draw/DrawBlock")
local DrawBlurSpin = require("../../../../src/core/world/draw/DrawBlurSpin")
local DrawCrucibleFlame = require("../../../../src/core/world/draw/DrawCrucibleFlame")
local DrawCultivator = require("../../../../src/core/world/draw/DrawCultivator")
local DrawDefault = require("../../../../src/core/world/draw/DrawDefault")
local DrawFade = require("../../../../src/core/world/draw/DrawFade")
local DrawFlame = require("../../../../src/core/world/draw/DrawFlame")
local DrawHeatInput = require("../../../../src/core/world/draw/DrawHeatInput")
local DrawHeatOutput = require("../../../../src/core/world/draw/DrawHeatOutput")
local DrawHeatRegion = require("../../../../src/core/world/draw/DrawHeatRegion")
local DrawLiquidOutputs = require("../../../../src/core/world/draw/DrawLiquidOutputs")
local DrawLiquidRegion = require("../../../../src/core/world/draw/DrawLiquidRegion")
local DrawLiquidTile = require("../../../../src/core/world/draw/DrawLiquidTile")
local DrawMulti = require("../../../../src/core/world/draw/DrawMulti")
local DrawPlasma = require("../../../../src/core/world/draw/DrawPlasma")
local DrawPower = require("../../../../src/core/world/draw/DrawPower")
local DrawPumpLiquid = require("../../../../src/core/world/draw/DrawPumpLiquid")
local DrawRegion = require("../../../../src/core/world/draw/DrawRegion")
local DrawWarmupRegion = require("../../../../src/core/world/draw/DrawWarmupRegion")
local DrawWeave = require("../../../../src/core/world/draw/DrawWeave")
local GenericCrafter = require("../../../../src/core/world/blocks/production/GenericCrafter")
local Interp = require("../../../../src/core/arc/math/Interp")
local Num = require("../../../../src/core/java/Num")
local Vars = require("../../../../src/core/Vars")

local NULL = lib.NULL
local vectors = json.decode(fs.readFile("data/upstream/vectors/drawers.json"), { null = NULL })

local built: any = nil
local function build()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	else
		Vars.content = built
	end
end

local byName: { [string]: any } = {
	Blending = Blending,
	DrawArcSmelt = DrawArcSmelt,
	DrawBlock = DrawBlock,
	DrawBlurSpin = DrawBlurSpin,
	DrawCrucibleFlame = DrawCrucibleFlame,
	DrawCultivator = DrawCultivator,
	DrawDefault = DrawDefault,
	DrawFade = DrawFade,
	DrawFlame = DrawFlame,
	DrawHeatInput = DrawHeatInput,
	DrawHeatOutput = DrawHeatOutput,
	DrawHeatRegion = DrawHeatRegion,
	DrawLiquidOutputs = DrawLiquidOutputs,
	DrawLiquidRegion = DrawLiquidRegion,
	DrawLiquidTile = DrawLiquidTile,
	DrawMulti = DrawMulti,
	DrawPlasma = DrawPlasma,
	DrawPower = DrawPower,
	DrawPumpLiquid = DrawPumpLiquid,
	DrawRegion = DrawRegion,
	DrawWarmupRegion = DrawWarmupRegion,
	DrawWeave = DrawWeave,
}

local function classNameOf(x: any): string
	for name, class in byName do
		if getmetatable(x) == class then
			return name
		end
	end
	return "?"
end

local makers: { [string]: () -> any } = {
	block = function()
		return DrawBlock.new()
	end,
	default = function()
		return DrawDefault.new()
	end,
	multi0 = function()
		return DrawMulti.new()
	end,
	multi2 = function()
		return DrawMulti.new({ DrawDefault.new(), DrawRegion.new("-top") })
	end,
	region0 = function()
		return DrawRegion.new()
	end,
	region1 = function()
		return DrawRegion.new("-x")
	end,
	region2 = function()
		return DrawRegion.new("-x", Num.f32(2.5))
	end,
	region3 = function()
		return DrawRegion.new("-x", Num.f32(2.5), true)
	end,
	power0 = function()
		return DrawPower.new()
	end,
	power1 = function()
		return DrawPower.new("-p")
	end,
	flame0 = function()
		return DrawFlame.new()
	end,
	flame1 = function()
		return DrawFlame.new(Color.valueOf("112233"))
	end,
	plasma = function()
		return DrawPlasma.new()
	end,
	fade = function()
		return DrawFade.new()
	end,
	weave = function()
		return DrawWeave.new()
	end,
	warmup = function()
		return DrawWarmupRegion.new()
	end,
	blur0 = function()
		return DrawBlurSpin.new()
	end,
	blur1 = function()
		return DrawBlurSpin.new("-s", 3)
	end,
	liquidRegion0 = function()
		return DrawLiquidRegion.new()
	end,
	liquidRegion1 = function()
		return DrawLiquidRegion.new(nil)
	end,
	liquidTile0 = function()
		return DrawLiquidTile.new()
	end,
	liquidTile1 = function()
		return DrawLiquidTile.new(nil)
	end,
	liquidTile2 = function()
		return DrawLiquidTile.new(nil, 2)
	end,
	liquidOutputs = function()
		return DrawLiquidOutputs.new()
	end,
	pumpLiquid = function()
		return DrawPumpLiquid.new()
	end,
	heatInput0 = function()
		return DrawHeatInput.new()
	end,
	heatInput1 = function()
		return DrawHeatInput.new("-h")
	end,
	heatOutput0 = function()
		return DrawHeatOutput.new()
	end,
	heatOutput1 = function()
		return DrawHeatOutput.new(2, false)
	end,
	heatRegion0 = function()
		return DrawHeatRegion.new()
	end,
	heatRegion1 = function()
		return DrawHeatRegion.new(5)
	end,
	heatRegion2 = function()
		return DrawHeatRegion.new("-g2")
	end,
	arcSmelt = function()
		return DrawArcSmelt.new()
	end,
	crucible = function()
		return DrawCrucibleFlame.new()
	end,
	cultivator = function()
		return DrawCultivator.new()
	end,
	blendingNormal = function()
		return Blending.normal
	end,
	blendingAdditive = function()
		return Blending.additive
	end,
	blendingDisabled = function()
		return Blending.disabled
	end,
	blending2 = function()
		return Blending.new(3, 4)
	end,
	blending4 = function()
		return Blending.new(3, 4, 5, 6)
	end,
}

local function checkField(caseName: string, field: string, expected: any, actual: any)
	local at = `{caseName}.{field}`
	if expected == NULL then
		assert.equal(actual, nil, at)
	elseif expected.f ~= nil then
		assert.equal(Num.floatToIntBits(actual), expected.f, at)
	elseif expected.i ~= nil then
		assert.equal(actual, expected.i, at)
	elseif expected.z ~= nil then
		assert.equal(actual, expected.z, at)
	elseif expected.s ~= nil then
		assert.equal(actual, expected.s, at)
	elseif expected.c ~= nil then
		assert.truthy(type(actual) == "table" and actual.toString ~= nil, at)
		assert.equal(actual:toString(), expected.c, at)
	elseif expected.b ~= nil then
		assert.equal({ actual.src, actual.dst, actual.srcAlpha, actual.dstAlpha }, expected.b, at)
	elseif expected.p ~= nil then
		assert.equal(expected.p[1], "PowIn", at)
		local want = Interp.PowIn.new(Num.intBitsToFloat(expected.p[2]))
		assert.truthy(type(actual) == "function", at)
		for _, a in { 0, 0.25, 0.5, 0.75, 1 } do
			assert.equal(Num.floatToIntBits(actual(a)), Num.floatToIntBits(want(a)), `{at} at {a}`)
		end
	elseif expected.a ~= nil then
		local names = {}
		for i, item in actual do
			names[i] = classNameOf(item)
		end
		assert.equal(names, expected.a, at)
	elseif expected.o ~= nil then
		assert.truthy(type(actual) == "table", at)
	else
		error(`unhandled vector kind at {at}`)
	end
end

return {
	["every constructor case's fields are Java's"] = function()
		assert.equal(#vectors, 40, "the cases Vectors.java writes")
		for _, case in vectors do
			local make = makers[case.name]
			assert.truthy(make ~= nil, `a maker for {case.name}`)
			local drawer = make()
			assert.truthy(byName[case.class].instanceOf(drawer), `{case.name} is a {case.class}`)
			for field, expected in case.fields do
				checkField(case.name, field, expected, drawer[field])
			end
		end
	end,

	["DrawBlock's hooks are empty, and finalIcons and expectCrafter answer as Java's do"] = function()
		build()
		local base = DrawBlock.new()
		assert.truthy(DrawBlock.instanceOf(base))
		assert.truthy(DrawBlock.instanceOf(DrawDefault.new()), "a subclass instance is a DrawBlock")
		base:draw({})
		base:drawLight({})
		base:drawPlanBlock({}, {}, {})
		base:load({})
		base:getRegionsToOutline({}, {})
		assert.equal(base:icons({}), {})
		assert.errors(function()
			base:finalIcons({})
		end, "not yet ported (Core.atlas)")

		local plain = DrawDefault.new()
		assert.equal(plain:finalIcons({ region = "r" }), { "r" }, "the block's region is its icon")
		plain.iconOverride = { "-top" }
		assert.errors(function()
			plain:finalIcons({ name = "x", region = "r" })
		end, "not yet ported (Core.atlas)")

		local crafter = GenericCrafter.new("craftish")
		assert.truthy(rawequal(base:expectCrafter(crafter), crafter))
		assert.errors(function()
			base:expectCrafter(Block.new("plainish"))
		end, "ClassCastException")
		assert.errors(function()
			Blending.normal:apply()
		end, "not yet ported (Gl)")
	end,

	["DrawMulti runs its drawers in order and gathers their icons"] = function()
		local log: { string } = {}
		local function fake(name: string): any
			return {
				draw = function(_self: any)
					table.insert(log, name .. ":draw")
				end,
				drawLight = function(_self: any)
					table.insert(log, name .. ":light")
				end,
				drawPlanBlock = function(_self: any)
					table.insert(log, name .. ":plan")
				end,
				load = function(_self: any)
					table.insert(log, name .. ":load")
				end,
				getRegionsToOutline = function(_self: any, _block: any, out: any)
					table.insert(log, name .. ":outline")
					table.insert(out, name)
				end,
				icons = function(_self: any)
					return { name .. "a", name .. "b" }
				end,
			}
		end
		local multi = DrawMulti.new({ fake("one"), fake("two") })
		multi:draw({})
		multi:drawLight({})
		multi:drawPlanBlock({}, {}, {})
		multi:load({})
		local out: { string } = {}
		multi:getRegionsToOutline({}, out)
		assert.equal(log, {
			"one:draw",
			"two:draw",
			"one:light",
			"two:light",
			"one:plan",
			"two:plan",
			"one:load",
			"two:load",
			"one:outline",
			"two:outline",
		})
		assert.equal(out, { "one", "two" })
		assert.equal(multi:icons({}), { "onea", "oneb", "twoa", "twob" })
		assert.equal(DrawMulti.new():icons({}), {}, "no drawers, no icons")
	end,

	["the plan, load and draw guards that need no renderer are live"] = function()
		build()
		local region = DrawRegion.new("-x")
		region.drawPlan = false
		region:drawPlanBlock({}, {}, {}) -- upstream draws nothing
		region.drawPlan = true
		assert.errors(function()
			region:drawPlanBlock({}, {}, {})
		end, "not yet ported (rendering)")
		assert.equal(region:icons({}), {}, "an unfilled region icons as Java's null entry drops")
		region.region = "r"
		assert.equal(region:icons({}), { "r" })

		local power = DrawPower.new()
		power:drawPlanBlock({}, {}, {}) -- mixcol: upstream returns
		assert.equal(power:icons({}), {}, "mixcol has no icon")

		DrawHeatInput.new():drawPlanBlock({}, {}, {})
		DrawWarmupRegion.new():drawPlanBlock({}, {}, {})

		local outputs = DrawLiquidOutputs.new()
		outputs:draw({ block = {} }) -- no output liquids: upstream returns
		outputs:drawPlanBlock({}, {}, {})
		outputs:load(GenericCrafter.new("outish"))
		assert.errors(function()
			outputs:load(Block.new("blockish"))
		end, "ClassCastException")
		assert.errors(function()
			outputs:draw({ block = { outputLiquids = { {} } } })
		end, "not yet ported (rendering)")

		DrawPumpLiquid.new():draw({}) -- no liquid drop: upstream returns

		local tileDrawer = DrawLiquidTile.new(nil, 2)
		tileDrawer:load({})
		assert.equal(
			{ tileDrawer.padLeft, tileDrawer.padRight, tileDrawer.padTop, tileDrawer.padBottom },
			{ 2, 2, 2, 2 },
			"load fills unset pads from padding"
		)
		tileDrawer.padLeft = 5
		tileDrawer.padding = 9
		tileDrawer:load({})
		assert.equal(tileDrawer.padLeft, 5, "a set pad keeps its value")
		tileDrawer.padRight = 0
		tileDrawer:load({})
		assert.equal(tileDrawer.padRight, 0, "a zero pad is set: only a negative one takes padding")

		local fakeBuild = {
			block = { size = 2, liquidCapacity = 10 },
			x = 0,
			y = 0,
			liquids = {
				current = function(_self: any): any
					return "water"
				end,
				get = function(_self: any, _liquid: any): number
					return 5
				end,
			},
		}
		assert.errors(function()
			tileDrawer:draw(fakeBuild)
		end, "not yet ported (rendering)")

		local liquidRegion = DrawLiquidRegion.new()
		assert.errors(function()
			liquidRegion:load({ hasLiquids = false })
		end, "hasLiquids is false")
		assert.errors(function()
			liquidRegion:load({ hasLiquids = true })
		end, "not yet ported (Core.atlas)")

		local flameBlock: any = { name = "flamish", emitLight = false, lightClipSize = 0, size = 1 }
		assert.errors(function()
			DrawFlame.new():load(flameBlock)
		end, "not yet ported (Core.atlas)")
		assert.equal(flameBlock.emitLight, true, "load lights the block before the atlas")
	end,

	["adoption gives dumped drawers their classes, and leaves an unported one plain"] = function()
		local dumped = {
			["$class"] = "mindustry.world.draw.DrawMulti",
			iconOverride = nil,
			drawers = {
				{ ["$class"] = "mindustry.world.draw.DrawDefault" },
				{
					["$class"] = "mindustry.world.blocks.power.Battery$1",
					["$anon"] = true,
					["$extends"] = "mindustry.world.draw.DrawPower",
					["$overrides"] = {},
					suffix = "-power",
					mixcol = true,
					drawPlan = true,
					layer = -1,
				},
				{ ["$class"] = "mindustry.world.draw.DrawTurret", parts = {} },
			},
		}
		local adopted = DrawBlock.adopt(dumped)
		assert.truthy(DrawMulti.instanceOf(adopted))
		assert.truthy(DrawDefault.instanceOf(adopted.drawers[1]))
		assert.truthy(DrawPower.instanceOf(adopted.drawers[2]), "the anonymous power drawer is a DrawPower")
		assert.equal(adopted.drawers[2].suffix, "-power")
		assert.equal(getmetatable(adopted.drawers[3]), nil, "DrawTurret isn't ported and stays the table")
		assert.equal(adopted.drawers[3]["$class"], "mindustry.world.draw.DrawTurret")

		build()
		local smelter = Vars.content:block("silicon-smelter") :: any
		assert.truthy(
			DrawMulti.instanceOf(smelter.drawer),
			"a content crafter's dumped DrawMulti is adopted, not filled into its DrawDefault"
		)
		assert.truthy(DrawDefault.instanceOf(smelter.drawer.drawers[1]))
		assert.truthy(DrawFlame.instanceOf(smelter.drawer.drawers[2]))
		assert.equal(smelter.drawer.drawers[2].flameColor:toString(), "ffef99ff")

		local filled = DrawMulti.new({ { ["$class"] = "mindustry.world.draw.DrawRegion", suffix = "-top" } :: any })
		local again = DrawBlock.adopt(filled)
		assert.truthy(rawequal(again, filled), "an instance stays itself")
		assert.truthy(DrawRegion.instanceOf(filled.drawers[1]), "its dumped inner drawers take their classes")
		assert.equal(filled.drawers[1].suffix, "-top")
	end,
}
