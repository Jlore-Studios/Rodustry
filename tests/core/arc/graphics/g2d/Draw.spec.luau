--!strict
-- Rodustry: original file (GPL-3.0).
-- Draw, Fill and Lines (src/core/arc/graphics/g2d) against what upstream's drew: every overload, from random states, by
-- g2d.json (tools/extract/VectorsView.java). What the vectors can't show has cases of its own below.
local assert = require("../../../../assert")
local Circle = require("../../../../../src/core/arc/math/geom/Circle")
local Color = require("../../../../../src/core/arc/graphics/Color")
local Core = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../../../../../src/view/DrawList")
local drawn = require("../../../../drawn")
local keep = require("../../../../keep")
local Fill = require("../../../../../src/core/arc/graphics/g2d/Fill")
local FloatSeq = require("../../../../../src/core/arc/struct/FloatSeq")
local json = require("../../../../../tools/json")
local Lines = require("../../../../../src/core/arc/graphics/g2d/Lines")
local Mat = require("../../../../../src/core/arc/math/Mat")
local Num = require("../../../../../src/core/java/Num")
local Polygon = require("../../../../../src/core/arc/math/geom/Polygon")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local Tmp = require("../../../../../src/core/arc/util/Tmp")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/g2d.json"))

local modules: { [string]: any } = { Draw = Draw, Fill = Fill, Lines = Lines }

local function color(v: { number }): Color.Color
	return Color.new():set(f32(v[1]), f32(v[2]), f32(v[3]), f32(v[4]))
end

local function decode(letter: string, v: any): any
	if letter == "C" then
		return color(v)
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
local function run(list: any, case: any): string?
	local s = case.state
	list:begin()
	Draw.reset()
	Draw.blend()
	Lines.stroke(f32(s[1]))
	Draw.color(color(s[2]))
	Draw.mixcol(color(s[3]), s[4])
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
	local returned = modules[case.on][fn](table.unpack(args, 1, #case.args))
	list:finish()

	local difference = drawn.difference(list, case.drawn)
	if difference ~= nil then
		return difference
	end
	if case.returned ~= nil then
		if type(case.returned) == "table" then
			local want = color(case.returned)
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

return keep({ Core }, {
	["every call draws what Java's does"] = function()
		local list = drawn.setup()
		local failures = {}
		for i, case in vectors.cases do
			local ok, difference = pcall(run, list, case)
			if not ok or difference ~= nil then
				table.insert(failures, `case {i}, {case.on}.{case.fn}({case.sig}): {difference}`)
			end
		end
		Lines.useLegacyLine = false
		Lines.setCirclePrecision(Num.f32(0.4))
		assert.none(failures, "differ from Java")
	end,

	["the vectors cover every method"] = function()
		local covered: { [string]: boolean } = {}
		for _, case in vectors.cases do
			covered[`{case.on}.{case.fn}`] = true
		end
		-- The rest have cases below or are covered under another name.
		for _, name in
			string.split(
				"Draw.blit Draw.batch Draw.stencil Draw.beginStencil Draw.beginStenciled Draw.endStencil Draw.getShader "
					.. "Draw.shader Draw.sort Draw.zTransform Draw.getColorPacked Draw.getMixColorPacked Draw.getBlend "
					.. "Draw.fbo Draw.draw Draw.drawRange Draw.vert Draw.flush Draw.discard Draw.proj Draw.trans Draw.wrap "
					.. "Draw.rectv Fill.polyBegin Fill.polyPoint Fill.polyEnd Lines.linePoint Lines.beginLine "
					.. "Lines.endLine Lines.setCirclePrecision",
				" "
			)
		do
			covered[name] = true
		end
		local missing = {}
		for owner, module in modules do
			for name, value in module do
				if type(value) == "function" and not covered[`{owner}.{name}`] then
					table.insert(missing, `{owner}.{name}`)
				end
			end
		end
		table.sort(missing)
		assert.none(missing, "without a vector")
	end,

	["beginLine, linePoint and endLine join as Java's do, wrapped and with flat ends"] = function()
		local list = drawn.setup()
		local failures = {}
		for i, case in vectors.polylines do
			list:begin()
			Draw.reset()
			Lines.stroke(3)
			Lines.beginLine()
			for p = 1, #case.points, 2 do
				Lines.linePoint(case.points[p], case.points[p + 1])
			end
			Lines.endLine(case.wrap, case.flat)
			local difference = drawn.difference(list, case.drawn, true)
			if difference ~= nil then
				table.insert(failures, `polyline {i}: {difference}`)
			end
		end
		assert.none(failures, "differ from Java")
	end,

	["a line is built between beginLine and endLine only"] = function()
		drawn.setup()
		assert.errors(function()
			Lines.linePoint(1, 2)
		end, "Not building")
		assert.errors(function()
			Lines.endLine()
		end, "Not building")
		Lines.beginLine()
		assert.errors(function()
			Lines.beginLine()
		end, "Already building")
		Lines.linePoint(Vec2.new(1, 2))
		Lines.endLine()
	end,

	["rectv moves the corners as Java's does"] = function()
		local list = drawn.setup()
		local failures = {}
		local function tweak(v: Vec2.Vec2)
			v:set(v.x * 1.1, v.y * 0.9)
		end
		for i, case in vectors.rectv do
			list:begin()
			Draw.reset()
			local x, y, w, h, ox, oy, rot = table.unpack(case.args)
			local region = Core.atlas:find("wide")
			if case.form == 0 then
				Draw.rectv(region, x, y, w, h, tweak)
			elseif case.form == 1 then
				Draw.rectv(region, x, y, w, h, rot, tweak)
			else
				Draw.rectv(region, x, y, w, h, ox, oy, rot, tweak)
			end
			local difference = drawn.difference(list, case.drawn, true)
			if difference ~= nil then
				table.insert(failures, `rectv {i}: {difference}`)
			end
		end
		assert.none(failures, "differ from Java")
	end,

	["Fill.poly takes a Polygon, a FloatSeq, or an array and its length"] = function()
		local list = drawn.setup()
		local points = { 0, 0, 4, 0, 4, 4, 2, 6, 0, 4 }
		Draw.reset()
		Fill.poly(Polygon.new(points))
		local count = list.count
		assert.equal(count, 1, "five points: the fan's pairs of triangles stop before the last point")
		local seq = FloatSeq.new()
		for _, value in points do
			seq:add(value)
		end
		Fill.poly(seq)
		Fill.poly(points, 10)
		Fill.polyBegin()
		for i = 1, 9, 2 do
			Fill.polyPoint(points[i], points[i + 1])
		end
		Fill.polyEnd()
		assert.equal(list.count, 4)
		for i = 1, 3 do
			assert.equal(drawn.command(list, i), drawn.command(list, 0))
		end
		Fill.poly(points, 4)
		assert.equal(list.count, 4, "a line has no inside")
		assert.errors(function()
			Fill.quad(1, 2, 3)
		end, "no overload")
	end,

	["Fill.quad takes a texture's coordinates at each corner"] = function()
		local list = drawn.setup()
		Draw.reset()
		local white = Color.whiteFloatBits
		local texture = Texture.new("t", 2, 2)
		Fill.quad(texture, 1, 2, white, 0, 0.5, 3, 4, white, 0.25, 1, 5, 6, white, 0.5, 0, 7, 8, white, 1, 0.75)
		assert.equal(list.count, 1)
		assert.truthy(list:source(0) == texture)
		local packed = bits(white)
		assert.equal({ list:corner(0, 0) }, { 1, 2, packed, 0, 0.5 })
		assert.equal({ list:corner(0, 1) }, { 3, 4, packed, 0.25, 1 })
		assert.equal({ list:corner(0, 2) }, { 5, 6, packed, 0.5, 0 })
		assert.equal({ list:corner(0, 3) }, { 7, 8, packed, 1, 0.75 })
	end,

	["zTransform changes the layer a draw gets, not the one z() gives back"] = function()
		local list = drawn.setup()
		Draw.reset()
		Draw.zTransform(function(z)
			return z + 100
		end)
		Draw.z(5)
		assert.equal(Draw.z(), 5)
		Fill.rect(0, 0, 1, 1)
		Draw.zTransform()
		Draw.z(6)
		Fill.rect(0, 0, 1, 1)
		assert.equal(list:layer(0), 105)
		assert.equal(list:layer(1), 6)
	end,

	["shaders, stencils, blits and matrices reach the list"] = function()
		local list = drawn.setup()
		Draw.reset()
		local water = { name = "water" }
		Draw.shader(water)
		assert.equal(Draw.getShader(), water)
		Fill.rect(0, 0, 1, 1)
		Draw.shader()
		assert.equal(Draw.getShader(), nil)
		Fill.rect(0, 0, 1, 1)
		assert.equal(list:shader(0), water)
		assert.equal(list:shader(1), nil)

		list:begin()
		local inside: { string } = {}
		Draw.stencil(function()
			table.insert(inside, "stencil")
			Fill.rect(0, 0, 1, 1)
		end, function()
			table.insert(inside, "contents")
			Fill.rect(0, 0, 1, 1)
		end)
		assert.equal(inside, { "stencil", "contents" })
		local kinds, sources = {}, {}
		for i = 0, list.count - 1 do
			kinds[i + 1] = list:kind(i)
			sources[i + 1] = if list:kind(i) == DrawList.STENCIL then list:source(i) else "draw"
		end
		assert.equal(sources, { "begin", "draw", "contents", "draw", "end" })

		list:begin()
		local texture = Texture.new("screen", 10, 20)
		Draw.blit(water)
		Draw.blit(texture, water)
		Draw.blit({
			getTexture = function(_self: any)
				return texture
			end,
		}, water)
		assert.equal(list:kind(0), DrawList.BLIT)
		assert.equal(list:source(0), { shader = water } :: any)
		assert.truthy(list:source(1).texture == texture and list:source(1).shader == water)
		assert.truthy(list:source(2).texture == texture)

		list:begin()
		local mat = Mat.new():setToTranslation(3, 4)
		Draw.proj(mat)
		Draw.trans(mat)
		assert.equal(list:kind(0), DrawList.PROJECTION)
		assert.equal(list:kind(1), DrawList.TRANSFORM)
		assert.equal(list:source(0).val, mat.val)
		assert.truthy(list:source(0) ~= mat, "the list holds a copy")
		assert.equal(Draw.proj().val, mat.val)
		assert.equal(Draw.trans().val, mat.val)
		Draw.proj(Core.camera)
		assert.equal(Draw.proj().val, Core.camera.mat.val)
		Draw.proj(-160 + 13, -90 - 7, 320, 180)
		assert.equal(Draw.proj().val, Core.camera.mat.val)
		assert.equal(list:source(list.count - 1).val, Core.camera.mat.val)
	end,

	["batch(next, run) draws into another batch while run runs"] = function()
		local list = drawn.setup()
		Draw.reset()
		local other = DrawList.new()
		Draw.batch(other, function()
			assert.truthy(Core.batch == other)
			Fill.rect(0, 0, 1, 1)
		end)
		assert.truthy(Core.batch == list)
		assert.equal(list.count, 0)
		assert.equal(other.count, 1)
		Draw.batch(other)
		assert.truthy(Core.batch == other)
	end,

	["fbo draws the part of a world's texture the camera sees"] = function()
		local list = drawn.setup()
		Draw.reset()
		local texture = Texture.new("world", 100, 50)
		Draw.fbo(texture, 100, 50, 8)
		assert.equal(list.count, 1)
		local x, y, w, h = list:rect(0)
		assert.equal({ x, y, w, h }, { 13, -7, 320, 180 })
		local region = list:source(0)
		assert.near(region.u, (13 - 160) / 800, 1e-6)
		assert.near(region.u2, (13 + 160) / 800, 1e-6)
		assert.near(region.v, (-7 + 90) / 400, 1e-6)
		assert.near(region.v2, (-7 - 90) / 400, 1e-6)
		assert.truthy(Draw.wrap(texture).texture == texture)
		-- Offset by a tile and a half, which moves what is read and not where it is drawn.
		Draw.fbo(texture, 100, 50, 8, 12)
		assert.equal({ list:rect(1) }, { 13, -7, 320, 180, 0 })
		assert.near(Tmp.tr1.u, (25 - 160) / 800, 1e-6)
		assert.near(Tmp.tr1.v, (5 + 90) / 400, 1e-6)
	end,

	["drawRange runs its ends around a layer"] = function()
		local list = drawn.setup()
		Draw.reset()
		Draw.sort(true)
		local order: { string } = {}
		local function note(name: string): () -> ()
			return function()
				table.insert(order, name)
			end
		end
		Draw.drawRange(10, 0.5, note("wide begins"), note("wide ends"))
		Draw.drawRange(10, note("begins"), note("ends"))
		Draw.draw(10, note("middle"))
		Draw.draw(9, note("before"))
		assert.equal(order, {})
		Draw.flush()
		assert.equal(order, { "before", "wide begins", "begins", "middle", "ends", "wide ends" })
		Draw.sort(false)
		assert.equal(list.count, 0)
	end,
})
