--!strict
-- Rodustry: original file (GPL-3.0).
-- For the drawing specs: runs the calls tools/extract/VectorsView.java's Cases made at random, from the state each
-- started in, and says how one differs from what Java drew, returned and left behind.
local Circle = require("../src/core/arc/math/geom/Circle")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local drawn = require("./drawn")
local Drawf = require("../src/core/graphics/Drawf")
local Fill = require("../src/core/arc/graphics/g2d/Fill")
local FloatSeq = require("../src/core/arc/struct/FloatSeq")
local Lines = require("../src/core/arc/graphics/g2d/Lines")
local Lod = require("../src/core/graphics/Lod")
local Num = require("../src/core/java/Num")
local Rect = require("../src/core/arc/math/geom/Rect")
local Vars = require("../src/core/Vars")
local Vec2 = require("../src/core/arc/math/geom/Vec2")

local f32 = Num.f32

local drawcases = {}

local modules: { [string]: any } = { Draw = Draw, Drawf = Drawf, Fill = Fill, Lines = Lines }

function drawcases.color(v: { number }): Color.Color
	return Color.new():set(f32(v[1]), f32(v[2]), f32(v[3]), f32(v[4]))
end

local function decode(letter: string, v: any): any
	if letter == "C" then
		return drawcases.color(v)
	elseif letter == "P" then
		return Num.intBitsToFloat(Num.int32(v))
	elseif letter == "T" then
		return Core.atlas:find(v)
	elseif letter == "V" then
		return Vec2.new(v[1], v[2])
	elseif letter == "B" then
		return Rect.new(v[1], v[2], v[3], v[4])
	elseif letter == "K" then
		return Circle.new(v[1], v[2], v[3])
	elseif letter == "L" then
		return drawn.blendings[v]
	elseif letter == "D" then
		-- A block, by its size and offset.
		return { size = v[1], offset = v[2] }
	elseif letter == "W" then
		local out = {}
		for i, p in v do
			out[i] = Vec2.new(p[1], p[2])
		end
		return out
	elseif letter == "Q" then
		local out = FloatSeq.new()
		for _, value in v do
			out:add(value)
		end
		return out
	elseif type(v) == "number" and letter ~= "I" then
		return f32(v)
	end
	return v
end

local function bits(packed: number): number
	return bit32.band(Num.floatToRawIntBits(packed), 0xffffffff)
end

-- Runs one of g2d.json's cases, and says how it differs from Java, or nil.
function drawcases.run(list: any, case: any): string?
	local s = case.state
	list:begin()
	Draw.reset()
	Draw.blend()
	Lines.stroke(f32(s[1]))
	Draw.color(drawcases.color(s[2]))
	Draw.mixcol(drawcases.color(s[3]), s[4])
	Draw.z(f32(s[5]))
	Draw.scl(f32(s[6]), f32(s[7]))

	local args = {}
	for i, v in case.args do
		args[i] = decode(string.sub(case.sig, i, i), v)
	end
	local fn = case.fn
	Lines.useLegacyLine = fn == "legacyLine"
	Lines.setCirclePrecision(if fn == "preciseCircleVertices" then Num.f32(0.9) else Num.f32(0.4))
	if fn == "legacyLine" then
		fn = "line"
	elseif fn == "preciseCircleVertices" then
		fn = "circleVertices"
	end
	if case.on == "Drawf" then
		Vars.renderer.animateShields = fn == "buildBeam"
		local far = fn == "laserFar"
		Lod.alpha1 = if far then f32(0.4) else 1
		Lod.alpha2 = if far then 0 else 1
		if fn == "buildBeamLines" then
			fn = "buildBeam"
		elseif far then
			fn = "laser"
		end
	end
	local returned = modules[case.on][fn](table.unpack(args, 1, #case.args))
	if Vars.renderer ~= nil then
		drawn.lights()
	end
	list:finish()

	local difference = drawn.difference(list, case.drawn)
	if difference ~= nil then
		return difference
	end
	if case.returned ~= nil then
		if type(case.returned) == "table" then
			local want = drawcases.color(case.returned)
			if not returned:equals(want) then
				return `returned {returned:toString()}, Java {want:toString()}`
			end
		elseif returned ~= f32(case.returned) then
			return `returned {returned}, Java {case.returned}`
		end
	end
	local after: { any } = {
		Lines.getStroke(),
		bits(Draw.getColorPacked()),
		bits(Draw.getMixColorPacked()),
		Draw.z(),
		Draw.xscl,
		Draw.yscl,
		drawn.blendName(Draw.getBlend()),
	}
	for i, want in case.after do
		if type(want) == "number" and i ~= 2 and i ~= 3 then
			want = f32(want)
		end
		if after[i] ~= want then
			return `left entry {i} of the state {after[i]}, Java {want}`
		end
	end
	return nil
end

return drawcases
