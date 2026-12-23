--!strict
-- Rodustry: original file (GPL-3.0).
-- For the drawing specs: the atlas tools/extract/VectorsView.java draws from, and what a draw list holds against what
-- its Recorder wrote down (that file says how). Places and sizes match within a tolerance, since the port draws in
-- doubles where Java rounds to floats (Draw's header); colors, layers, regions and blendings match exactly.
local AirBlock = require("../src/core/world/blocks/environment/AirBlock")
local Blending = require("../src/core/arc/graphics/Blending")
local Camera = require("../src/core/arc/graphics/Camera")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local CRC32 = require("../src/core/java/CRC32")
local DrawList = require("../src/view/DrawList")
local LightRenderer = require("../src/core/graphics/LightRenderer")
local Liquid = require("../src/core/type/Liquid")
local Num = require("../src/core/java/Num")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Tile = require("../src/core/world/Tile")
local Tiles = require("../src/core/world/Tiles")
local Vars = require("../src/core/Vars")
local World = require("../src/core/core/World")

local f32 = Num.f32

local drawn = {}

drawn.blendings = { normal = Blending.normal, additive = Blending.additive, disabled = Blending.disabled } :: {
	[string]: any,
}

local names: { [any]: string } = {
	[Blending.normal] = "normal",
	[Blending.additive] = "additive",
	[Blending.disabled] = "disabled",
}

function drawn.blendName(blending: any): string
	return names[blending] or "other"
end

-- VectorsView.regions.
local REGIONS = {
	{ "error", 32, 32 },
	{ "white", 1, 1 },
	{ "circle", 201, 201 },
	{ "plain", 32, 32 },
	{ "wide", 64, 16 },
	{ "half", 48, 40 },
}

-- VectorsView.lightRegions: what the content's drawing finds by name.
local LIGHT_REGIONS = {
	{ "circle-shadow", 128, 128 },
	{ "circle-end", 100, 199 },
	{ "circle-mid", 1, 199 },
	{ "hcircle", 100, 199 },
	{ "square-shadow", 96, 96 },
	{ "block-select", 16, 16 },
	{ "casing", 8, 16 },
}

-- VectorsView.setup: an empty list as the batch, the camera and the atlas. Returns the list.
function drawn.setup(): any
	local list = DrawList.new()
	Core.batch = list
	Core.camera = Camera.new()
	Core.camera.position:set(13, -7)
	Core.camera:resize(320, 180)
	local atlas = TextureAtlas.new()
	for _, r: any in REGIONS do
		atlas:addRegion(r[1], Texture.new(r[1], r[2], r[3]), 0, 0, r[2], r[3])
	end
	atlas:find("half").scale = 0.5
	atlas:setErrorRegion("error")
	Core.atlas = atlas
	return list
end

-- Renderer.getFluidFrames and loadFluidFrames, by the atlas there is on first use.
local function getFluidFrames(self: any): { { any } }
	if self.fluidFrames == nil then
		self.fluidFrames = { {}, {} }
		for i, kind in { "liquid", "gas" } do
			for j = 0, Liquid.animationFrames - 1 do
				self.fluidFrames[i][j + 1] = Core.atlas:find(`fluid-{kind}-{j}`)
			end
		end
	end
	return self.fluidFrames
end

-- VectorsView.renderer: also a renderer that holds what drawing reads, with lighting on. Returns the list.
function drawn.setupRenderer(): any
	local list = drawn.setup()
	for _, r: any in LIGHT_REGIONS do
		Core.atlas:addRegion(r[1], Texture.new(r[1], r[2], r[3]), 0, 0, r[2], r[3])
	end
	local bubbles = {}
	for i = 0, 15 do
		bubbles[i + 1] = Core.atlas:find(REGIONS[i % 6 + 1][1])
	end
	Vars.renderer = {
		lights = LightRenderer.new(),
		drawLight = true,
		enableEffects = true,
		animateShields = false,
		bubbles = bubbles,
		getFluidFrames = getFluidFrames,
	}
	Vars.state.rules.lighting = true
	Vars.state.rules.ambientLight = Color.new(0, 0, 0, 0.5)
	return list
end

-- Undoes setupRenderer: the other specs run without a view.
function drawn.teardownRenderer()
	Vars.renderer = nil
	Vars.state.rules.lighting = false
	Core.batch = nil
	Core.camera = nil
	Core.atlas = nil
end

-- Runs body(list) with the atlas of setup, which also has a region of 32 by 32 for each of names, and no renderer.
function drawn.withAtlas(regions: { string }, body: (any) -> ())
	local list = drawn.setup()
	for _, name in regions do
		Core.atlas:addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
	end
	local world = Vars.world
	local ok, why = pcall(body, list)
	Vars.world = world
	Draw.reset()
	Core.batch, Core.camera, Core.atlas = nil :: any, nil :: any, nil :: any
	if not ok then
		error(why, 0)
	end
end

-- The names of what body draws, in order, with an atlas of withAtlas and an empty world of 8 by 8 that is being made,
-- so that its tiles tell no one of themselves.
function drawn.drawnBy(regions: { string }, body: () -> ()): { string }
	local out = {}
	drawn.withAtlas(regions, function(list)
		local map: any = World.new()
		map.generating = true
		map.tiles = Tiles.new(8, 8)
		Vars.world = map
		list:begin()
		body()
		list:finish()
		for i = 0, list.count - 1 do
			out[i + 1] = list:source(i).name
		end
	end)
	return out
end

-- A tile at 3, 4 with these blocks, or air, for drawnBy's world.
function drawn.tileOf(floor: any?, overlay: any?, block: any?): any
	local air = Vars.content:block("air") or AirBlock.new("air")
	return Tile.new(3, 4, floor or air, overlay or air, block or air)
end

-- The names of a list of regions.
function drawn.regionNames(regions: { any }): { string }
	local out = {}
	for i, region in regions do
		out[i] = region.name
	end
	return out
end

-- VectorsView.lights: draws the lights added since the last call, without the light buffer around them.
function drawn.lights()
	local lights = Vars.renderer.lights
	if lights.lights.size == 0 and lights.circleIndex == 0 then
		return
	end
	local color = Draw.getColorPacked()
	for _, run in lights.lights do
		run()
	end
	for i = 1, lights.circleIndex do
		local c = lights.circles[i]
		Draw.color(c.color)
		Draw.rect(Core.atlas:find("circle-shadow"), c.x, c.y, c.radius * 2, c.radius * 2)
	end
	Draw.color(color)
	lights.lights:clear()
	lights.circleIndex = 0
end

-- A Java float as VectorsView writes it: a number, or NaN or an infinity as a string.
function drawn.number(value: any): number
	if value == "NaN" then
		return 0 / 0
	elseif value == "Infinity" then
		return math.huge
	elseif value == "-Infinity" then
		return -math.huge
	end
	return value
end

function drawn.near(got: number, want: any): boolean
	local value = drawn.number(want)
	if value ~= value then
		return got ~= got
	elseif got == value then
		return true
	end
	return math.abs(got - value) <= 1e-3 + 2e-5 * math.abs(value)
end

-- A sprite's texture, by its name, or for one made of a pixmap, as a canvas's, by the CRC-32 of the pixels it had then.
function drawn.sourceName(list: any, i: number): string
	local source = list:source(i)
	if source ~= nil and source.name == "pixmap" then
		return tostring(CRC32.of(list:image(i).pixels))
	end
	return if source == nil then "null" else source.name
end

-- A command of the list as VectorsView writes it: a sprite, or a quad.
function drawn.command(list: any, i: number): { any }
	local blend = drawn.blendName(list:blend(i))
	local source = list:source(i)
	if list:kind(i) == DrawList.SPRITE then
		local out: { any } = { "r", drawn.sourceName(list, i), list:sprite(i) }
		table.insert(out, list:color(i))
		table.insert(out, list:mixColor(i))
		table.insert(out, list:layer(i))
		table.insert(out, blend)
		local u, v, u2, v2 = list:uv(i)
		if not (u == 0 and v == 0 and u2 == 1 and v2 == 1) then
			for _, value in { u, v, u2, v2 } do
				table.insert(out, value)
			end
		end
		return out
	elseif list:kind(i) == DrawList.QUAD then
		local out: { any } = { "q", source.name, list:layer(i), blend, list:mixColor(i) }
		for n = 0, 3 do
			for _, value in { list:corner(i, n) } do
				table.insert(out, value)
			end
		end
		return out
	elseif type(source) == "table" and source.name == "scissor" then
		return { "c", source.x, source.y, source.width, source.height }
	end
	return { list:kind(i), source }
end

-- Which entries of a written command are places (true) and which match exactly.
local function near(kind: string, index: number): boolean
	if kind == "r" then
		return (index >= 3 and index <= 9) or index >= 14
	end
	-- Each corner is x, y, color, u, v, from 6.
	return index >= 6 and (index - 6) % 5 ~= 2
end

local function show(command: { any }): string
	local out = {}
	for i, value in command do
		out[i] = tostring(value)
	end
	return table.concat(out, " ")
end

-- The first entry in which a command (drawn.command) isn't what Java wrote, or nil. skipLayer leaves the layer out.
function drawn.unlike(got: { any }, expected: { any }, skipLayer: boolean?): number?
	for k = 1, math.max(#got, #expected) do
		local layer = k == (if got[1] == "r" then 12 else 3)
		local same
		if got[k] == nil or expected[k] == nil then
			same = false
		elseif layer then
			same = skipLayer == true or got[k] == f32(expected[k])
		elseif near(got[1], k) and type(got[k]) == "number" then
			same = drawn.near(got[k], expected[k])
		else
			same = got[k] == expected[k]
		end
		if not same then
			return k
		end
	end
	return nil
end

-- How the list's command i differs from Java's, or nil. skipLayer leaves the layers out.
local function commandDifference(list: any, i: number, expected: { any }, skipLayer: boolean?): string?
	local got = drawn.command(list, i)
	local k = drawn.unlike(got, expected, skipLayer)
	return if k == nil then nil else `draw {i}, entry {k}: got {show(got)}, Java {show(expected)}`
end

-- The first difference between the list's commands and Java's, or nil. skipLayer leaves the layers out. Of a long list,
-- VectorsView.sampled writes how many commands there are and only some of them, evenly.
function drawn.difference(list: any, want: any, skipLayer: boolean?): string?
	if want.count ~= nil then
		if list.count ~= want.count then
			return `drew {list.count}, Java {want.count}`
		end
		for i, expected in want.some do
			local why = commandDifference(list, (i - 1) * want.every, expected, skipLayer)
			if why ~= nil then
				return why
			end
		end
		return nil
	end
	for i = 0, math.max(list.count, #want) - 1 do
		local expected = want[i + 1]
		if i >= list.count then
			return `drew {list.count}, Java {#want}; the first missing is {show(expected)}`
		end
		if expected == nil then
			return `drew {list.count}, Java {#want}; the first extra is {show(drawn.command(list, i))}`
		end
		local why = commandDifference(list, i, expected, skipLayer)
		if why ~= nil then
			return why
		end
	end
	return nil
end

return drawn
