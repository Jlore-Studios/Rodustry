--!strict
-- Rodustry: original file (GPL-3.0).
-- What the second reading of entities/comp found, against Java's by comps.json (tools/extract/VectorsPowerComps.java):
-- a fire's sprite and light, the light of a liquid in a building, and a player's name in its color.
local assert = require("../../../assert")
local Building: any = require("../../../../src/core/entities/Building")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../drawn")
local Fire: any = require("../../../../src/core/entities/Fire")
local FireComp: any = require("../../../../src/core/entities/comp/FireComp")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local Num = require("../../../../src/core/java/Num")
local PlayerComp: any = require("../../../../src/core/entities/comp/PlayerComp")
local Sprites = require("../../../../src/view/Sprites")
local Time = require("../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../src/core/Vars")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/comps.json"))

-- Runs body(list) with the content, the game's sprites and a renderer with lighting on.
local function withRenderer(body: (any) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	table.clear(FireComp.regions)
	local ok, why = pcall(body, list)
	table.clear(FireComp.regions)
	Draw.reset()
	Draw.z(0)
	drawn.teardownRenderer()
	if not ok then
		error(why, 0)
	end
end

-- How what draw() draws differs from Java's, or nil.
local function difference(list: any, want: any, draw: () -> ()): string?
	list:begin()
	draw()
	list:finish()
	return drawn.difference(list, want)
end

local function report(failures: { string }, count: number)
	assert.equal(
		#failures,
		0,
		`{#failures} of {count} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 8))}`
	)
end

return keep({ Core, Vars, Time }, {
	["a fire draws its frame and its light as Java's does"] = function()
		withRenderer(function(list)
			Time.time = 37.5
			local failures = {}
			for i, case in vectors.fires do
				local fire = Fire.create()
				fire.x, fire.y = f32(case[1]), f32(case[2])
				fire.warmup, fire.animation = f32(case[3]), f32(case[4])
				local sprite = difference(list, case[5], function()
					Draw.reset()
					Draw.z(30)
					fire:draw()
				end)
				local light = difference(list, case[6], drawn.lights)
				if sprite ~= nil or light ~= nil then
					table.insert(failures, `{i}, warmup {case[3]}: {sprite or light}`)
				end
			end
			report(failures, #vectors.fires)
		end)
	end,

	["a liquid in a building lights as Java's does"] = function()
		withRenderer(function(list)
			-- the layer the fires leave
			Draw.z(110)
			local failures = {}
			for i, case in vectors.liquids do
				local b = Building.new()
				b.block = Vars.content:block(case[1])
				b.x, b.y = f32(case[3]), f32(case[4])
				b:drawLiquidLight(Vars.content:liquid(case[2]), f32(case[5]))
				local why = difference(list, case[6], drawn.lights)
				if why ~= nil then
					table.insert(failures, `{i}, {case[2]} {case[5]}: {why}`)
				end
			end
			report(failures, #vectors.liquids)
		end)
	end,

	["a player's name comes after its color, and one without a name is null"] = function()
		for _, case in vectors.names do
			local c = case[2]
			local color = Color.new(f32(c[1]), f32(c[2]), f32(c[3]), f32(c[4]))
			local name: any = case[1]
			assert.equal(
				PlayerComp.coloredName({ name = if type(name) == "string" then name else nil, color = color }),
				case[3]
			)
		end
	end,
})
