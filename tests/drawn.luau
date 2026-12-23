--!strict
-- Rodustry: original file (GPL-3.0).
-- For the drawing specs: the atlas tools/extract/VectorsView.java draws from, and what a draw list holds against what
-- its Recorder wrote down (that file says how). Places and sizes match within a tolerance, since the port draws in
-- doubles where Java rounds to floats (Draw's header); colors, layers, regions and blendings match exactly.
local Blending = require("../src/core/arc/graphics/Blending")
local Camera = require("../src/core/arc/graphics/Camera")
local Core = require("../src/core/arc/Core")
local DrawList = require("../src/view/DrawList")
local Num = require("../src/core/java/Num")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")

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

-- A command of the list as VectorsView writes it: a sprite, or a quad.
function drawn.command(list: any, i: number): { any }
	local blend = drawn.blendName(list:blend(i))
	local source = list:source(i)
	if list:kind(i) == DrawList.SPRITE then
		local name = if source.name ~= nil
			then source.name
			elseif source.texture == nil then "null"
			else source.texture.name
		local out: { any } = { "r", name, list:sprite(i) }
		table.insert(out, list:color(i))
		table.insert(out, list:mixColor(i))
		table.insert(out, list:layer(i))
		table.insert(out, blend)
		return out
	elseif list:kind(i) == DrawList.QUAD then
		local out: { any } = { "q", source.name, list:layer(i), blend, list:mixColor(i) }
		for n = 0, 3 do
			for _, value in { list:corner(i, n) } do
				table.insert(out, value)
			end
		end
		return out
	end
	return { list:kind(i), source }
end

-- Which entries of a written command are places (true) and which match exactly.
local function near(kind: string, index: number): boolean
	if kind == "r" then
		return index >= 3 and index <= 9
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

-- The first difference between the list's commands and Java's, or nil. skipLayer leaves the layers out.
function drawn.difference(list: any, want: { any }, skipLayer: boolean?): string?
	for i = 0, math.max(list.count, #want) - 1 do
		local expected = want[i + 1]
		if i >= list.count then
			return `drew {list.count}, Java {#want}; the first missing is {show(expected)}`
		end
		local got = drawn.command(list, i)
		if expected == nil then
			return `drew {list.count}, Java {#want}; the first extra is {show(got)}`
		end
		for k = 1, math.max(#got, #expected) do
			local layer = k == (if got[1] == "r" then 12 else 3)
			local same
			if layer then
				same = skipLayer == true or got[k] == f32(expected[k])
			elseif near(got[1], k) and type(got[k]) == "number" then
				same = drawn.near(got[k], expected[k])
			else
				same = got[k] == expected[k]
			end
			if not same then
				return `draw {i}, entry {k}: got {show(got)}, Java {show(expected)}`
			end
		end
	end
	return nil
end

return drawn
