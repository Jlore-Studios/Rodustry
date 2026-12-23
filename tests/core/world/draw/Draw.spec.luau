--!strict
-- Rodustry: original file (GPL-3.0).
-- The block drawers (src/core/world/draw, arc's Blending, and the DrawParts they and the turrets draw
-- with, src/core/entities/part) against Java: every constructor case's fields replayed from
-- data/upstream/vectors/drawers.json (tools/extract/Vectors.java), floats by their bits, colors by
-- their text, an Interp and a PartProgress by their samples; then the live hooks by hand (DrawMulti's
-- delegation order, the plan, load and warmup guards, DrawBlock's icons and expectCrafter, the turret
-- drawer's ammo parts and outlines, and the adoption of dumped drawers and parts). What each of them
-- draws is DrawerDraws.spec's.

local assert = require("../../../assert")
local drawn = require("../../../drawn")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local lib = require("../../../../tools/content/lib")
local Blending = require("../../../../src/core/arc/graphics/Blending")
local Block = require("../../../../src/core/world/Block")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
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
local DrawBlockParts = require("../../../../src/core/world/draw/DrawBlockParts")
local DrawBubbles = require("../../../../src/core/world/draw/DrawBubbles")
local DrawCells = require("../../../../src/core/world/draw/DrawCells")
local DrawCircles = require("../../../../src/core/world/draw/DrawCircles")
local DrawFrames = require("../../../../src/core/world/draw/DrawFrames")
local DrawGlowRegion = require("../../../../src/core/world/draw/DrawGlowRegion")
local DrawMultiWeave = require("../../../../src/core/world/draw/DrawMultiWeave")
local DrawParticles = require("../../../../src/core/world/draw/DrawParticles")
local DrawPart = require("../../../../src/core/entities/part/DrawPart")
local DrawPistons = require("../../../../src/core/world/draw/DrawPistons")
local DrawPulseShape = require("../../../../src/core/world/draw/DrawPulseShape")
local DrawShape = require("../../../../src/core/world/draw/DrawShape")
local DrawSideRegion = require("../../../../src/core/world/draw/DrawSideRegion")
local DrawSoftParticles = require("../../../../src/core/world/draw/DrawSoftParticles")
local DrawSpikes = require("../../../../src/core/world/draw/DrawSpikes")
local DrawTurret = require("../../../../src/core/world/draw/DrawTurret")
local DrawWarmupRegion = require("../../../../src/core/world/draw/DrawWarmupRegion")
local DrawWeave = require("../../../../src/core/world/draw/DrawWeave")
local EffectSpawnerPart = require("../../../../src/core/entities/part/EffectSpawnerPart")
local FlarePart = require("../../../../src/core/entities/part/FlarePart")
local Fx = require("../../../../src/core/content/Fx")
local GameState = require("../../../../src/core/core/GameState")
local HaloPart = require("../../../../src/core/entities/part/HaloPart")
local HoverPart = require("../../../../src/core/entities/part/HoverPart")
local Liquid = require("../../../../src/core/type/Liquid")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local RegionPart = require("../../../../src/core/entities/part/RegionPart")
local Seq = require("../../../../src/core/arc/struct/Seq")
local ShapePart = require("../../../../src/core/entities/part/ShapePart")
local Texture = require("../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../src/core/arc/graphics/g2d/TextureAtlas")
local Time = require("../../../../src/core/arc/util/Time")
local Turret = require("../../../../src/core/world/blocks/defense/turrets/Turret")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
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

-- A region of 32 by 32 pixels by its name, from no atlas.
local function newRegion(name: string): any
	local made: any = TextureAtlas.AtlasRegion.new(Texture.new(name, 32, 32), 0, 0, 32, 32)
	made.name = name
	return made
end

-- How many draws body makes.
local function draws(list: any, body: () -> ()): number
	list:begin()
	body()
	list:finish()
	return list.count
end

-- A plan for drawPlanBlock.
local plan: any = {
	x = 2,
	y = 3,
	rotation = 1,
	drawx = function(_self: any): number
		return 16
	end,
	drawy = function(_self: any): number
		return 24
	end,
}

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
	DrawBlockParts = DrawBlockParts,
	DrawBubbles = DrawBubbles,
	DrawCells = DrawCells,
	DrawCircles = DrawCircles,
	DrawFrames = DrawFrames,
	DrawGlowRegion = DrawGlowRegion,
	DrawMultiWeave = DrawMultiWeave,
	DrawParticles = DrawParticles,
	DrawPistons = DrawPistons,
	DrawPulseShape = DrawPulseShape,
	DrawShape = DrawShape,
	DrawSideRegion = DrawSideRegion,
	DrawSoftParticles = DrawSoftParticles,
	DrawSpikes = DrawSpikes,
	DrawTurret = DrawTurret,
	DrawWarmupRegion = DrawWarmupRegion,
	DrawWeave = DrawWeave,
	EffectSpawnerPart = EffectSpawnerPart,
	FlarePart = FlarePart,
	HaloPart = HaloPart,
	HoverPart = HoverPart,
	PartMove = DrawPart.PartMove,
	PartParams = DrawPart.PartParams,
	RegionPart = RegionPart,
	ShapePart = ShapePart,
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
	blockParts0 = function()
		return DrawBlockParts.new()
	end,
	blockParts2 = function()
		local drawer = DrawBlockParts.new()
		drawer.parts:add(RegionPart.new("-b"))
		drawer.parts:add(ShapePart.new())
		return drawer
	end,
	turret0 = function()
		return DrawTurret.new()
	end,
	turret1 = function()
		local drawer = DrawTurret.new("pre-")
		drawer.parts:add(RegionPart.new("-barrel"))
		return drawer
	end,
	bubbles0 = function()
		return DrawBubbles.new()
	end,
	bubbles1 = function()
		return DrawBubbles.new(Color.valueOf("112233"))
	end,
	cells = function()
		return DrawCells.new()
	end,
	circles0 = function()
		return DrawCircles.new()
	end,
	circles1 = function()
		return DrawCircles.new(Color.valueOf("445566"))
	end,
	frames = function()
		return DrawFrames.new()
	end,
	glow0 = function()
		return DrawGlowRegion.new()
	end,
	glowLayer = function()
		return DrawGlowRegion.new(5)
	end,
	glowRotate = function()
		return DrawGlowRegion.new(true)
	end,
	glowSuffix = function()
		return DrawGlowRegion.new("-g")
	end,
	multiWeave = function()
		return DrawMultiWeave.new()
	end,
	particles = function()
		return DrawParticles.new()
	end,
	pistons = function()
		return DrawPistons.new()
	end,
	pulse0 = function()
		return DrawPulseShape.new()
	end,
	pulse1 = function()
		return DrawPulseShape.new(false)
	end,
	shape = function()
		return DrawShape.new()
	end,
	sideRegion = function()
		return DrawSideRegion.new()
	end,
	softParticles = function()
		return DrawSoftParticles.new()
	end,
	spikes0 = function()
		return DrawSpikes.new()
	end,
	spikes1 = function()
		return DrawSpikes.new(Color.valueOf("778899"))
	end,
	regionPart0 = function()
		return RegionPart.new()
	end,
	regionPart1 = function()
		return RegionPart.new("-x")
	end,
	regionPart2 = function()
		return RegionPart.new("-x", Blending.additive, Color.valueOf("aabbcc"))
	end,
	shapePart = function()
		return ShapePart.new()
	end,
	haloPart = function()
		return HaloPart.new()
	end,
	flarePart = function()
		return FlarePart.new()
	end,
	hoverPart = function()
		return HoverPart.new()
	end,
	spawnerPart = function()
		return EffectSpawnerPart.new()
	end,
	params0 = function()
		return DrawPart.PartParams.new()
	end,
	paramsSet = function()
		local params = DrawPart.PartParams.new()
		params:set(Num.f32(0.11), Num.f32(0.22), Num.f32(0.33), Num.f32(0.44), Num.f32(0.55), Num.f32(0.66), 7, -8, 90)
		params:setRecoil(Num.f32(0.99))
		return params
	end,
	move0 = function()
		return DrawPart.PartMove.new()
	end,
	moveRot = function()
		return DrawPart.PartMove.new(DrawPart.PartProgress.heat, 1, 2, 3)
	end,
	moveFull = function()
		return DrawPart.PartMove.new(DrawPart.PartProgress.reload, 1, 2, 3, 4, 5)
	end,
	progressMixA = function()
		local part = RegionPart.new()
		local progress = DrawPart.PartProgress
		part.progress = progress.add(progress.inv(progress.warmup), Num.f32(0.25))
		part.growProgress = progress.mul(progress.slope(progress.heat), 2)
		part.heatProgress = progress.clamp(progress.curve(progress.reload, Num.f32(0.25), Num.f32(0.5)))
		return part
	end,
	progressMixB = function()
		local part = RegionPart.new()
		local progress = DrawPart.PartProgress
		part.progress = progress.addPartProgress(progress.delay(progress.charge, Num.f32(0.2)), progress.life)
		part.growProgress = progress.min(progress.shorten(progress.recoil, Num.f32(0.25)), progress.warmup)
		part.heatProgress =
			progress.mod(progress.sustain(progress.life, Num.f32(0.1), Num.f32(0.3), Num.f32(0.4)), Num.f32(0.6))
		return part
	end,
	progressMixC = function()
		local part = RegionPart.new()
		local progress = DrawPart.PartProgress
		part.progress =
			progress.blend(progress.compress(progress.warmup, Num.f32(0.2), Num.f32(0.8)), progress.heat, Num.f32(0.3))
		part.growProgress = progress.mulPartProgress(progress.loop(progress.reload, Num.f32(0.7)), progress.charge)
		part.heatProgress = progress.curveInterp(progress.constant(Num.f32(0.42)), Interp.pow3In)
		return part
	end,
	progressMixD = function()
		local part = RegionPart.new()
		local progress = DrawPart.PartProgress
		part.progress = progress.apply(progress.warmup, progress.heat, function(a: number, b: number): number
			return Num.f32(Num.f32(a * 2) - b)
		end)
		return part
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
	elseif expected.e ~= nil then
		assert.truthy(type(actual) == "function", at)
		for i, a in { 0, 0.25, 0.5, 0.75, 1 } do
			assert.equal(Num.floatToIntBits(actual(Num.f32(a))), expected.e[i], `{at} at {a}`)
		end
	elseif expected.g ~= nil then
		assert.truthy(type(actual) == "function", at)
		local probes = {
			{ 0.11, 0.22, 0.33, 0.44, 0.55, 0.66, 0.77 },
			{ 0.77, 0.66, 0.55, 0.33, 0.22, 0.11, 0.44 },
			{ 1, 0.5, 0.25, 0, 0.75, 0.125, 0.875 },
		}
		for i, probe in probes do
			local params = DrawPart.PartParams.new()
			params.warmup = Num.f32(probe[1])
			params.reload = Num.f32(probe[2])
			params.smoothReload = Num.f32(probe[3])
			params.heat = Num.f32(probe[4])
			params.recoil = Num.f32(probe[5])
			params.charge = Num.f32(probe[6])
			params.life = Num.f32(probe[7])
			assert.equal(Num.floatToIntBits(actual(params)), expected.g[i], `{at} probe {i}`)
		end
	elseif expected.q ~= nil then
		local names = {}
		assert.truthy(Seq.instanceOf(actual), at)
		for i = 0, actual.size - 1 do
			names[i + 1] = classNameOf(actual:get(i))
		end
		assert.equal(names, expected.q, at)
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
		assert.equal(#vectors, 81, "the cases Vectors.java writes")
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
		drawn.withAtlas({ "x-top" }, function()
			assert.equal(drawn.regionNames(base:finalIcons({})), { "error" }, "no icons")
			local overridden = DrawDefault.new()
			overridden.iconOverride = { "-top" }
			assert.equal(drawn.regionNames(overridden:finalIcons({ name = "x", region = "r" })), { "x-top" })
		end)

		local plain = DrawDefault.new()
		assert.equal(plain:finalIcons({ region = "r" }), { "r" }, "the block's region is its icon")

		local crafter = GenericCrafter.new("craftish")
		assert.truthy(rawequal(base:expectCrafter(crafter), crafter))
		assert.errors(function()
			base:expectCrafter(Block.new("plainish"))
		end, "ClassCastException")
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
		assert.equal(region:icons({}), {}, "an unfilled region icons as Java's null entry drops")
		region.region = newRegion("r")
		assert.equal(drawn.regionNames(region:icons({})), { "r" })
		drawn.withAtlas({}, function(list)
			assert.equal(
				draws(list, function()
					region:drawPlanBlock({}, plan, {})
				end),
				1
			)
		end)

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
		outputs:draw({ block = { outputLiquids = { {} }, liquidOutputDirections = { -1 } } }) -- no direction: skipped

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
		build()
		local held = Vars.content:liquid("water")
		local list = drawn.setupRenderer()
		local frames = table.create(Liquid.animationFrames, newRegion("fluid"))
		Vars.renderer.fluidFrames = { frames, frames }
		tileDrawer = DrawLiquidTile.new(held)
		tileDrawer:load({})
		assert.equal(
			draws(list, function()
				tileDrawer:draw(fakeBuild)
			end),
			4,
			"a frame on each tile of the block"
		)
		drawn.teardownRenderer()

		local liquidRegion = DrawLiquidRegion.new()
		assert.errors(function()
			liquidRegion:load({ hasLiquids = false })
		end, "hasLiquids is false")
		drawn.withAtlas({ "tank-liquid" }, function()
			liquidRegion:load({ hasLiquids = true, name = "tank" })
			assert.equal(liquidRegion.liquid.name, "tank-liquid")
		end)

		local flameBlock: any = { name = "flamish", emitLight = false, lightClipSize = 0, size = 1 }
		drawn.withAtlas({ "flamish-top" }, function()
			local flame = DrawFlame.new()
			flame:load(flameBlock)
			assert.equal(flame.top.name, "flamish-top")
		end)
		assert.equal(flameBlock.emitLight, true, "load lights the block")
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
				{
					["$class"] = "mindustry.world.draw.DrawTurret",
					parts = {
						{
							["$anon"] = true,
							["$class"] = "mindustry.content.Blocks$1$1",
							["$extends"] = "mindustry.entities.part.RegionPart",
							["$overrides"] = {},
							suffix = "-barrel",
							childParam = { ["$class"] = "mindustry.entities.part.DrawPart$PartParams", warmup = 0 },
							moves = { { ["$class"] = "mindustry.entities.part.DrawPart$PartMove", x = 1 } },
							children = {},
						},
					},
				},
				{ ["$class"] = "mindustry.world.draw.DrawNope" },
			},
		}
		local adopted = DrawBlock.adopt(dumped)
		assert.truthy(DrawMulti.instanceOf(adopted))
		assert.truthy(DrawDefault.instanceOf(adopted.drawers[1]))
		assert.truthy(DrawPower.instanceOf(adopted.drawers[2]), "the anonymous power drawer is a DrawPower")
		assert.equal(adopted.drawers[2].suffix, "-power")
		assert.truthy(DrawTurret.instanceOf(adopted.drawers[3]), "the turret drawer takes its class")
		assert.truthy(RegionPart.instanceOf(adopted.drawers[3].parts:get(0)), "its dumped part takes its class")
		assert.equal(adopted.drawers[3].parts:get(0).suffix, "-barrel")
		assert.truthy(
			DrawPart.PartParams.instanceOf(adopted.drawers[3].parts:get(0).childParam),
			"the part's child params take theirs"
		)
		assert.truthy(
			DrawPart.PartMove.instanceOf(adopted.drawers[3].parts:get(0).moves:get(0)),
			"and its move takes its"
		)
		assert.equal(getmetatable(adopted.drawers[4]), nil, "a class the port hasn't stays the table")
		assert.equal(adopted.drawers[4]["$class"], "mindustry.world.draw.DrawNope")

		build()
		local smelter = Vars.content:block("silicon-smelter") :: any
		assert.truthy(
			DrawMulti.instanceOf(smelter.drawer),
			"a content crafter's dumped DrawMulti is adopted, not filled into its DrawDefault"
		)
		assert.truthy(DrawDefault.instanceOf(smelter.drawer.drawers[1]))
		assert.truthy(DrawFlame.instanceOf(smelter.drawer.drawers[2]))
		assert.equal(smelter.drawer.drawers[2].flameColor:toString(), "ffef99ff")

		local duo = Vars.content:block("duo") :: any
		assert.truthy(DrawTurret.instanceOf(duo.drawer), "a content turret's drawer is a DrawTurret")
		assert.truthy(duo.drawer.parts.size > 0, "duo holds barrel parts")
		assert.truthy(RegionPart.instanceOf(duo.drawer.parts:get(0)), "duo's first part is a RegionPart")
		assert.truthy(
			DrawPart.PartParams.instanceOf(duo.drawer.parts:get(0).childParam),
			"duo's part params take their class"
		)

		local filled = DrawMulti.new({ { ["$class"] = "mindustry.world.draw.DrawRegion", suffix = "-top" } :: any })
		local again = DrawBlock.adopt(filled)
		assert.truthy(rawequal(again, filled), "an instance stays itself")
		assert.truthy(DrawRegion.instanceOf(filled.drawers[1]), "its dumped inner drawers take their classes")
		assert.equal(filled.drawers[1].suffix, "-top")
	end,

	["the warmup-guarded drawers return cold and draw warm"] = function()
		local list = drawn.setupRenderer()
		local function buildAt(warmup: number): any
			return {
				block = { size = 2 },
				id = 7,
				x = 8,
				y = 16,
				warmup = function(_self: any): number
					return warmup
				end,
				totalProgress = function(_self: any): number
					return 40
				end,
				rotdeg = function(_self: any): number
					return 90
				end,
			}
		end
		for _, make in
			{
				function()
					return DrawBubbles.new()
				end,
				function()
					return DrawCircles.new()
				end,
				function()
					return DrawGlowRegion.new()
				end,
				function()
					return DrawSpikes.new()
				end,
			}
		do
			local drawer = make()
			drawer.region = newRegion("glow")
			local function count(warmup: number): number
				return draws(list, function()
					drawer:draw(buildAt(warmup))
				end)
			end
			assert.equal(count(0), 0)
			assert.equal(count(Num.f32(0.001)), 0)
			assert.truthy(count(Num.f32(0.5)) > 0, "warm")
		end

		local function count(drawer: any, warmup: number): number
			return draws(list, function()
				drawer:draw(buildAt(warmup))
			end)
		end
		assert.equal(count(DrawParticles.new(), 0), 0)
		assert.truthy(
			count(DrawParticles.new(), Num.f32(0.001)) > 0,
			"particles start above zero warmup, not above the 0.001 guard"
		)

		local soft = DrawSoftParticles.new()
		soft.region = newRegion("soft")
		assert.equal(count(soft, 0), 0)
		soft.color.a = 0
		assert.equal(count(soft, 1), 0, "a clear base color")
		soft.color.a = Num.f32(0.5)
		assert.truthy(count(soft, 1) > 0)
		drawn.teardownRenderer()
	end,

	["the region drawers' icons, plans and loads answer as Java's do"] = function()
		local frames = DrawFrames.new()
		frames.regions = { "f0", "f1" }
		assert.equal(frames:icons({}), { "f0" }, "the first frame is the icon")
		drawn.withAtlas({ "x-frame0", "x-frame1", "x-frame2" }, function()
			frames:load({ name = "x" })
			assert.equal(drawn.regionNames(frames.regions), { "x-frame0", "x-frame1", "x-frame2" })
		end)

		local weave = DrawMultiWeave.new()
		weave.weave = "w"
		assert.equal(weave:icons({}), { "w" })
		weave.fadeWeave = true
		assert.equal(weave:icons({}), {}, "a fading weave has no icon")

		local pistons = DrawPistons.new()
		pistons:drawPlanBlock({}, {}, {}) -- no icon region found: upstream draws nothing
		pistons.iconRegion = newRegion("icon")
		assert.equal(drawn.regionNames(pistons:icons({})), { "icon" })

		local side = DrawSideRegion.new()
		side.top1, side.top2 = newRegion("t1"), newRegion("t2")
		assert.equal(drawn.regionNames(side:icons({})), { "t1" })
		drawn.withAtlas({ "x-middle", "x-glow" }, function(list)
			for _, drawer: any in { pistons, side } do
				assert.equal(
					draws(list, function()
						drawer:drawPlanBlock({}, plan, {})
					end),
					1
				)
			end
			assert.equal(list:source(0).name, "t1", "a plan facing up has the first top")
			local cells = DrawCells.new()
			cells:load({ name = "x" })
			assert.equal(cells.middle.name, "x-middle")
			local glow = DrawGlowRegion.new()
			glow:load({ name = "x" })
			assert.equal(glow.region.name, "x-glow")
		end)
	end,

	["DrawBlockParts fills the shared params and runs its parts in order"] = function()
		local drawer = DrawBlockParts.new()
		drawer:draw({}) -- no parts: upstream returns
		assert.equal(drawer:icons({}), {}, "no preview falls back to DrawBlock's icons")
		drawer:drawPlanBlock({}, {}, {})
		drawer.preview = newRegion("p")
		drawn.withAtlas({}, function(list)
			assert.equal(drawn.regionNames(drawer:icons({})), { "p" })
			assert.equal(
				draws(list, function()
					drawer:drawPlanBlock({}, plan, {})
				end),
				1
			)
		end)

		local seen: { any } = {}
		local function fake(name: string): any
			return {
				draw = function(_self: any, params: any)
					table.insert(seen, { name, params.warmup, params.reload, params.x, params.rotation })
				end,
				getOutlines = function(_self: any, out: any)
					out:add(name)
				end,
			}
		end
		drawer.parts:add(fake("one"))
		drawer.parts:add(fake("two"))
		local fakeBuild = {
			x = 3,
			y = 4,
			progress = function(_self: any): number
				return Num.f32(0.25)
			end,
			warmup = function(_self: any): number
				return Num.f32(0.5)
			end,
			rotdeg = function(_self: any): number
				return 90
			end,
		}
		drawer:draw(fakeBuild)
		assert.equal(seen, {
			{ "one", Num.f32(0.5), Num.f32(0.75), 3, 90 },
			{ "two", Num.f32(0.5), Num.f32(0.75), 3, 90 },
		}, "reload runs backwards from progress, as upstream sets it")
		assert.truthy(rawequal(DrawPart.params, DrawPart.params), "the shared params object")
		local out = Seq.new()
		drawer:getRegionsToOutline({}, out)
		assert.equal(out:toArray(), { "one", "two" })
	end,

	["DrawTurret's parts turn with the turret, not with how its block was placed"] = function()
		local drawer = DrawTurret.new("pre-")
		drawer.base, drawer.preview = newRegion("base"), newRegion("preview")
		local seen: { any } = {}
		local function part(name: string): any
			return {
				recoilIndex = -1,
				draw = function(_self: any, params: any)
					table.insert(seen, { name, params.x, params.rotation })
				end,
			}
		end
		drawer.parts:add(part("own"))
		drawer:setAmmoParts({ "copper", Seq.with(part("ammo")) })
		-- Building's int rotation is 2, for left. The turret's own, which hides it in Java, is 30 degrees.
		local turret: any = setmetatable({
			block = { region = newRegion("top"), elevation = 1 },
			x = 3,
			y = 4,
			rotation = 2,
			rotationField = 30,
			recoilOffset = Vec2.new(1, 0),
			heat = 0,
			curRecoil = 0,
			charge = 0,
			progress = function(_self: any): number
				return 0
			end,
			warmup = function(_self: any): number
				return 0
			end,
			getAmmoContent = function(_self: any): any
				return "copper"
			end,
		}, { __index = Turret.TurretBuild })
		drawn.withAtlas({}, function(list)
			draws(list, function()
				drawer:draw(turret)
			end)
		end)
		assert.equal(seen, { { "own", 4, 30 }, { "ammo", 4, 30 } })
	end,

	["DrawTurret holds its ammo parts, outlines and icons as Java's does"] = function()
		build()
		local drawer = DrawTurret.new("pre-")
		local barrel = RegionPart.new("-barrel")
		barrel.regions = { "r1" }
		drawer.parts:add(barrel)
		local ammoSeq = Seq.new()
		local ammoPart = RegionPart.new("-ammo")
		ammoPart.regions = { "a1" }
		ammoSeq:add(ammoPart)
		drawer:setAmmoParts({ "copperish", ammoSeq })
		assert.equal(drawer.ammoParts:get("copperish"), { ammoPart }, "the Seq is copied out to an array")
		ammoSeq:add(RegionPart.new("-late"))
		assert.equal(drawer.ammoParts:get("copperish"), { ammoPart }, "later Seq growth doesn't reach the copy")

		local outlined = 0
		local out = Seq.new()
		drawer:getRegionsToOutline({
			region = nil,
			outlinedIcon = 1,
			resetGeneratedIcons = function(_self: any)
				outlined += 1
			end,
		}, out)
		assert.equal(out:toArray(), { "r1", "a1" }, "its parts' regions, then its ammo parts'")
		assert.equal(outlined, 1, "the generated icons are reset")

		assert.equal(drawer:icons({}), {}, "no regions loaded")
		drawer.base, drawer.preview = newRegion("base"), newRegion("prev")
		assert.equal(drawn.regionNames(drawer:icons({})), { "base", "prev" })
		drawer.top = newRegion("top")
		drawn.withAtlas({}, function()
			assert.equal(drawn.regionNames(drawer:icons({})), { "base", "prev", "top" }, "a top that was found")
		end)

		local bare = DrawTurret.new()
		bare:drawTurret({ region = nil }, {})
		bare:drawHeat({}, { heat = 0 })
		bare:drawHeat({}, { heat = 1 }) -- no heat region: upstream returns

		assert.errors(function()
			drawer:load(Block.new("blockish-turret"))
		end, "can only be used on turrets")
		drawn.withAtlas(
			{ "turretish-load", "turretish-load-heat", "pre-block-1", "turretish-load-barrel" },
			function(list)
				local turret = Turret.new("turretish-load")
				turret.region = Core.atlas:find(turret.name)
				drawer:load(turret)
				assert.equal(
					drawn.regionNames({ drawer.base, drawer.preview, drawer.top, drawer.heat, barrel.regions[1] }),
					{ "pre-block-1", "turretish-load", "error", "turretish-load-heat", "turretish-load-barrel" },
					"the base by its prefix and the block's size, and the block's own region for a preview"
				)
				assert.equal(barrel.turretShading, true)
				assert.equal(
					draws(list, function()
						drawer:drawHeat(turret, {
							heat = 1,
							x = 0,
							y = 0,
							recoilOffset = { x = 0, y = 0 },
							drawrot = function(_self: any): number
								return 0
							end,
						})
					end),
					1,
					"a hot turret with a heat region"
				)
			end
		)
	end,

	["RegionPart's outlines and the params and progress basics answer as Java's do"] = function()
		local part = RegionPart.new("-x")
		part.regions = { "r1", "r2" }
		local child = RegionPart.new("-c")
		child.regions = { "c1" }
		part.children:add(child)
		local out = Seq.new()
		part:getOutlines(out)
		assert.equal(out:toArray(), { "r1", "r2", "c1" }, "its regions, then its children's")
		part.outline = false
		local out2 = Seq.new()
		part:getOutlines(out2)
		assert.equal(out2:toArray(), { "c1" }, "no outline keeps only the children's")
		drawn.withAtlas({ "name-x", "name-c" }, function(list)
			part:load("name")
			assert.equal(drawn.regionNames(part.regions), { "name-x" })
			assert.equal(drawn.regionNames(child.regions), { "name-c" }, "its children load with it")
			assert.equal(
				draws(list, function()
					part:draw(DrawPart.PartParams.new())
				end),
				3,
				"its region, then its child's outline and region"
			)
		end)

		local params = DrawPart.PartParams.new()
		params.sideOverride = 1
		params.sideMultiplier = -1
		params.life = Num.f32(0.5)
		assert.truthy(rawequal(params:set(1, 2, 3, 4, 5, 6, 7, 8, 9), params), "set returns the params")
		assert.equal(
			{ params.sideOverride, params.sideMultiplier, params.life },
			{ -1, 1, 0 },
			"set resets the side state"
		)
		assert.truthy(rawequal(params:setRecoil(11), params))
		assert.equal(params.recoil, 11)

		local progress = DrawPart.PartProgress
		assert.equal(progress.getClamp(progress.constant(2), params), 1, "clamped by default")
		assert.equal(progress.getClamp(progress.constant(2), params, false), 2, "and not when told")
		assert.equal(progress.getClamp(progress.constant(-1), params, true), 0)

		local held = Time.time
		Time.time = 30
		assert.equal(
			Num.floatToIntBits(progress.sin(progress.warmup, 6, 2)(params)),
			Num.floatToIntBits(Num.f32(params.warmup + Mathf.sin(6, 2))),
			"sin adds Mathf.sin's wave"
		)
		assert.equal(
			Num.floatToIntBits(progress.sin(progress.warmup, 5, 6, 2)(params)),
			Num.floatToIntBits(Num.f32(params.warmup + Mathf.sin(Num.f32(30 + 5), 6, 2))),
			"the offset form shifts Time.time first"
		)
		assert.equal(
			Num.floatToIntBits(progress.absin(progress.warmup, 6, 2)(params)),
			Num.floatToIntBits(Num.f32(params.warmup + Mathf.absin(6, 2))),
			"absin adds Mathf.absin's wave"
		)
		assert.equal(progress.time(params), 30, "the time progress reads Time.time")
		Time.time = held
	end,

	["the spawner part holds Fx's effect and stops while paused"] = function()
		build()
		local spawner = EffectSpawnerPart.new()
		assert.truthy(rawequal(spawner.effect, Fx.sparkShoot), "the constructor takes Fx.sparkShoot")
		local made = 0
		spawner.effect = {
			at = function()
				made += 1
			end,
		}
		spawner.effectChance, spawner.useProgress = 1, false
		drawn.withAtlas({}, function(list)
			local function count(): number
				return draws(list, function()
					spawner:draw(DrawPart.PartParams.new())
				end)
			end
			local heldState, heldDelta = Vars.state.state, Time.delta
			Time.delta = 1
			assert.equal({ count(), made }, { 0, 1 })
			Vars.state.state = GameState.State.paused
			assert.equal({ count(), made }, { 0, 1 }, "paused")
			spawner.debugDraw = true
			assert.equal({ count(), made }, { 1, 1 }, "the debug rectangles come before the paused check")
			Vars.state.state, Time.delta = heldState, heldDelta
		end)
	end,
}
