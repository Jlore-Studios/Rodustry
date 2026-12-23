--!strict
-- Rodustry: original file (GPL-3.0).
-- What Building's own methods draw, against Java's by buildingdraws.json (tools/extract/VectorsView.java's
-- buildingDraws): 90 buildings of the game's blocks in random states, Block.drawShadow, and Drawf.construct with the
-- shader it draws by. What a building shows to a team that comes to see it is here too.
local assert = require("../../../assert")
local Building: any = require("../../../../src/core/entities/Building")
local BuildingCacheLayer = require("../../../../src/core/graphics/BuildingCacheLayer")
local Block = require("../../../../src/core/world/Block")
local BlockRenderer = require("../../../../src/core/graphics/BlockRenderer")
local BlockStatus = require("../../../../src/core/world/meta/BlockStatus")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local drawcases = require("../../../drawcases")
local Drawf = require("../../../../src/core/graphics/Drawf")
local drawn = require("../../../drawn")
local json = require("../../../../tools/json")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local UI = require("../../../../src/core/core/UI") :: any
local keep = require("../../../keep")
local LiquidModule = require("../../../../src/core/world/modules/LiquidModule")
local Lod = require("../../../../src/core/graphics/Lod")
local Num = require("../../../../src/core/java/Num")
local Shaders = require("../../../../src/core/graphics/Shaders")
local Sprites = require("../../../../src/view/Sprites")
local Team = require("../../../../src/core/game/Team")
local Tile = require("../../../../src/core/world/Tile")
local Time = require("../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../src/core/Vars")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/buildingdraws.json"))

-- Runs body(list) with the content, the sprites, and a renderer that has the cracks.
local function withRenderer(body: (any) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	local cracks = {}
	for size = 1, BlockRenderer.maxCrackSize do
		cracks[size] = {}
		for i = 0, BlockRenderer.crackRegions - 1 do
			cracks[size][i + 1] = Core.atlas:find(`cracks-{size}-{i}`)
		end
	end
	Vars.renderer.blocks = { cracks = cracks }
	local ok, why = pcall(body, list)
	Draw.reset()
	Draw.z(0)
	drawn.teardownRenderer()
	if not ok then
		error(why, 0)
	end
end

local loaded: { [any]: boolean } = {}
local function find(name: string): any
	local block = Vars.content:block(name)
	if not loaded[block] then
		loaded[block] = true
		block:loadIcon()
		-- Block's: a class's own may not be ported, and this is about what Building reads.
		Block.load(block)
	end
	return block
end

local function report(failures: { string }, count: number)
	assert.equal(
		#failures,
		0,
		`{#failures} of {count} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 12))}`
	)
end

local METHODS = {
	"draw",
	"drawCached",
	"payloadDraw",
	"drawTeamTop",
	"drawTeam",
	"drawCracks",
	"drawStatus",
	"drawConfigure",
	"drawItemSelection",
	"drawLight",
}

return keep({ Core, Vars, Lod, Time }, {
	["a building draws what Java's does: itself, its team, cracks, status, liquid light and overlays"] = function()
		withRenderer(function(list)
			local failures, count = {}, 0
			for i, case in vectors.buildings do
				local block = find(case.block)
				local b = Building.new()
				b.block = block
				b.tile = Tile.new(case.tile[1], case.tile[2])
				b.x, b.y = f32(case.x), f32(case.y)
				b.team = Team.get(case.team)
				b.rotation = case.rotation
				b.health, b.maxHealth = f32(case.health), f32(case.maxHealth)
				b.enabled = case.enabled
				b.efficiency = f32(case.efficiency)
				b.visualLiquid = f32(case.visualLiquid)
				if block.hasLiquids then
					b.liquids = LiquidModule.new()
					b.liquids:add(Vars.content:liquid(case.liquid), f32(case.held))
				end
				local before = table.clone(block)
				block.drawCached, block.drawDynamic = case.cached, case.dynamic
				block.buildingCacheLayer = BuildingCacheLayer[case.cacheLayer]
				block.variants = case.variants
				if case.swapped then
					block.variantRegions =
						{ Core.atlas:find("router"), Core.atlas:find("duo"), Core.atlas:find("container") }
				end
				Time.delta = f32(case.delta)
				Vars.state.tick = case.tick
				Lod.alpha2 = f32(case.alpha2)
				local selection: any = { fullIcon = Core.atlas:find("dagger") }
				if case.selection ~= "vectors-wide" then
					selection = if case.selection == "copper"
						then Vars.content:item("copper")
						else Vars.content:block("duo")
					selection:loadIcon()
				end
				assert.equal(b:status(), (BlockStatus :: any)[case.status], case.block)
				for k, name in METHODS do
					list:begin()
					Draw.reset()
					Draw.z(30)
					b[name](b, selection)
					if name == "drawLight" then
						drawn.lights()
					end
					list:finish()
					count += 1
					local why = drawn.difference(list, case.drawn[name])
					if why == nil and Draw.z() ~= f32(case.layers[k]) then
						why = `it leaves the layer {Draw.z()}, Java {case.layers[k]}`
					end
					if why ~= nil then
						table.insert(failures, `{i} {case.block}.{name}: {why}`)
					end
				end
				assert.near(b.visualLiquid, case.visualLiquidAfter, 1e-6, `{i} {case.block}: the liquid it shows`)
				for _, field in { "drawCached", "drawDynamic", "buildingCacheLayer", "variants", "variantRegions" } do
					block[field] = before[field]
				end
			end
			report(failures, count)
		end)
	end,

	["a block's own shadow draws as Java's does"] = function()
		withRenderer(function(list)
			local block = Block.new("vectors-shadow")
			block.customShadowRegion = Core.atlas:find("router")
			block.variantShadowRegions =
				{ Core.atlas:find("router"), Core.atlas:find("duo"), Core.atlas:find("container") }
			local failures = {}
			for i, case in vectors.shadows do
				block.size, block.variants = case.size, case.variants
				block.offset = (case.size + 1) % 2 * 4
				local tile: any = Tile.new(case.tile[1], case.tile[2])
				tile.blockField = block
				list:begin()
				Draw.z(30)
				block:drawShadow(tile)
				list:finish()
				local why = drawn.difference(list, case.drawn)
				if why ~= nil then
					table.insert(failures, `{i}: {why}`)
				end
			end
			report(failures, #vectors.shadows)
		end)
	end,

	["Drawf.construct draws each of its forms as Java's does, by a shader with the values Java's has"] = function()
		withRenderer(function(list)
			local failures = {}
			for i, case in vectors.constructs do
				local block = find(case.block)
				local b = { block = block, x = f32(case.x), y = f32(case.y) }
				local region, color = block.fullIcon, drawcases.color(case.color)
				local r, p, a, t = f32(case.rotation), f32(case.progress), f32(case.alpha), f32(case.time)
				list:begin()
				Draw.z(30)
				if case.form == 0 then
					Drawf.construct(b, block, r, p, a, t)
				elseif case.form == 1 then
					Drawf.construct(b.x, b.y, region, r, p, a, t)
				elseif case.form == 2 then
					Drawf.construct(b.x, b.y, region, color, r, p, a, t)
				elseif case.form == 3 then
					Drawf.construct(b, region, r, p, a, t)
				elseif case.form == 4 then
					Drawf.construct(b, region, color, r, p, a, t)
				else
					Drawf.construct(b, region, color, r, p, a, t, f32(case.size))
				end
				list:finish()
				local why = drawn.difference(list, case.drawn)
				if why ~= nil then
					table.insert(failures, `{i}, form {case.form}: {why}`)
				end
				local want = case.shader
				for k = 0, list.count - 1 do
					local shader: any = list:shader(k)
					assert.equal(shader ~= nil, table.find(case.shaded, k) ~= nil, `{i}: draw {k} has the shader`)
					if shader ~= nil then
						assert.equal(shader.name, "unitbuild")
						assert.equal(shader.region.name, want.region)
						assert.near(shader.progress, want.progress, 1e-6)
						assert.near(shader.time, want.time, 1e-4)
						for n, part in { "r", "g", "b", "a" } do
							assert.equal(shader.color[part], f32(want.color[n]), `{i}: {part}`)
						end
					end
				end
			end
			report(failures, #vectors.constructs)
		end)
	end,

	["a draw keeps its shader as it was, whatever is drawn with it next"] = function()
		withRenderer(function(list)
			local region = Core.atlas:find("router")
			list:begin()
			Drawf.construct(0, 0, region, Color.red, 0, 0.25, 1, 20)
			Drawf.construct(0, 0, region, Color.blue, 0, 0.75, 0.5, 40)
			Shaders.light.ambient:set(1, 0, 0, 1)
			Draw.blit(Shaders.light)
			Shaders.light.ambient:set(0, 1, 0, 1)
			Draw.blit(Shaders.water)
			list:finish()
			local first, second = list:shader(0), list:shader(1)
			assert.equal({ first.progress, first.time, first.color.a }, { 0.25, -1, 1 })
			assert.equal({ second.progress, second.time, second.color.a }, { 0.75, -2, 0.5 })
			assert.equal({ first.color.r, first.color.b, second.color.r, second.color.b }, { 1, 0, 0, 1 })
			assert.equal(list:source(2).shader.ambient.r, 1)
			assert.equal(list:source(2).shader.name, "light")
			assert.truthy(list:source(3).shader == Shaders.water, "one without values of its own is itself")
			Shaders.init()
		end)
	end,

	["a building that a team comes to see is seen from then on"] = function()
		Vars.init()
		local told = {}
		Vars.renderer = {
			blocks = {
				updateShadow = function(_self: any, build: any)
					table.insert(told, { "shadow", build } :: any)
				end,
				recacheBuilding = function(_self: any, layer: any, tile: any)
					table.insert(told, { layer, tile } :: any)
				end,
			},
			minimap = {
				update = function(_self: any, tile: any)
					table.insert(told, { "minimap", tile } :: any)
				end,
			},
		}
		Vars.headless = false
		local block = { drawCached = true, buildingCacheLayer = BuildingCacheLayer.under }
		for _, id in { 1, 33, 70 } do
			table.clear(told)
			Vars.player = {
				team = function()
					return Team.get(id)
				end,
			}
			local b = Building.new()
			b.block, b.tile, b.team = block, { build = b }, Team.get(id)
			b.visibleFlagsLo = 4
			b:updateFogVisibility()
			b:updateFogVisibility()
			assert.equal(b.wasVisible, true)
			-- 1L << 70 is 1L << 6.
			local hi, lo = if id == 33 then 2 else 0, if id == 1 then 6 elseif id == 70 then 68 else 4
			assert.equal({ b.visibleFlagsHi, b.visibleFlagsLo }, { hi, lo }, `team {id}`)
			assert.equal(#told, 3, "once")
			assert.truthy(told[1][1] == "shadow" and told[1][2] == b)
			assert.truthy(told[2][1] == "minimap" and told[2][2] == b.tile)
			assert.truthy(told[3][1] == BuildingCacheLayer.under and told[3][2] == b.tile)
		end
		-- One in the fog stays unseen.
		Vars.state.rules.fog = true
		local hidden = Building.new()
		hidden.block, hidden.team = block, Team.crux
		hidden.inFogTo = function()
			return true
		end
		table.clear(told)
		hidden:updateFogVisibility()
		assert.equal({ hidden.wasVisible, #told } :: { any }, { false, 0 } :: { any })
	end,

	["a building selected draws its block's overlay, and an inactive unit factory's says how long it waits"] = function()
		Vars.init()
		local got: { any } = {}
		local b = Building.new()
		b.x, b.y, b.rotation = 3, 4, 2
		b.block = {
			drawOverlay = function(_self: any, x: number, y: number, rotation: number)
				got = { x, y, rotation }
			end,
		}
		b.status = function()
			return BlockStatus.active
		end
		b:drawSelect()
		assert.equal(got, { 3, 4, 2 })
		b.status = function()
			return BlockStatus.inactiveUnitFactory
		end
		local texts: { any } = {}
		b.block.drawPlaceText = function(_self: any, text: string, x: number, y: number, valid: boolean)
			table.insert(texts, { text, x, y, valid })
		end
		b.tile = { x = 6, y = 7 }
		b.team = Team.crux
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:getProperties():put("rules.unitfactoryactivation.objective", "in {0}")
		local rules = Vars.state.rules :: any
		rules.unitFactoryActivationDelay = 60 * 60 * 2
		rules.teams:get(Team.crux).unitFactoryActivationDelay = 60 * 5
		Vars.state.tick = 60 * 3
		b:drawSelect()
		-- 2 minutes and 5 seconds, 3 of them gone.
		assert.equal(texts[1], { "in " .. UI.formatTime(60 * 122), 6, 7, false })
		Vars.state.tick = 60 * 1000
		b:drawSelect()
		assert.equal(texts[2], { "in " .. UI.formatTime(0), 6, 7, false })
		assert.errors(function()
			b:drawDisabled()
		end, "not yet ported (drawDisabled, a client's)")
	end,
})
