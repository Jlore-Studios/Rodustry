--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface's small elements against data/upstream/vectors/ui-elements.json (VectorsUi.java's elements()): what
-- GridImage, WarningBar, BorderImage and ReqImage draw, which display MultiReqImage shows, what IntFormat gives, and the
-- drawables TextureAtlas makes. And the generated Tex.

local fs = require("@lune/fs")
local assert = require("../../assert")
local drawn = require("../../drawn")
local json = require("../../../tools/json")
local uiData = require("../../../tools/ui-data")
local BorderImage = require("../../../src/core/ui/BorderImage")
local Class = require("../../../src/core/java/Class")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Displayable = require("../../../src/core/ui/Displayable")
local Element = require("../../../src/core/arc/scene/Element")
local GridImage = require("../../../src/core/ui/GridImage")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local IntFormat = require("../../../src/core/ui/IntFormat")
local MultiReqImage = require("../../../src/core/ui/MultiReqImage")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local ReqImage = require("../../../src/core/ui/ReqImage")
local Scaling = require("../../../src/core/arc/util/Scaling")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local Tex = require("../../../src/core/gen/Tex")
local Texture = require("../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
local Time = require("../../../src/core/arc/util/Time")
local WarningBar = require("../../../src/core/ui/WarningBar")

local vectors = json.decode(fs.readFile("data/upstream/vectors/ui-elements.json"))
local float, f32, toInt = Num.intBitsToFloat, Num.f32, Num.toInt

local function bits(value: number): number
	assert.equal(f32(value), value, "a float")
	return Num.floatToRawIntBits(value) % 4294967296
end

-- Runs fn, then puts back what it set.
local function keeping(fn: () -> ())
	local core = Core :: any
	local names = { "batch", "camera", "atlas", "bundle" }
	local before = {}
	for _, name in names do
		before[name] = core[name]
	end
	local alphaBg, delta = Tex.alphaBg, Time.delta
	local ok, err = pcall(fn)
	for _, name in names do
		core[name] = before[name]
	end
	Tex.alphaBg, Time.delta = alphaBg, delta
	Scl.setProduct(1)
	if not ok then
		error(err, 0)
	end
end

local function simpleName(x: any): string
	return string.match(Class.of(x):getName(), "[^.$]+$") :: string
end

-- A texture that tells which filters it's given.
local function told(name: string, width: number, height: number): (any, { string })
	local texture: any = Texture.new(name, width, height)
	local filters: { string } = {}
	function texture.setFilter(self: any, min: any, mag: any)
		mag = mag or min
		table.insert(filters, `{min.name} {mag.name}`)
		Texture.setFilter(self, min, mag)
	end
	return texture, filters
end

local tests: { [string]: () -> () } = {}

tests["an atlas makes the drawables Java's does"] = function()
	keeping(function()
		for i, case in vectors.atlas do
			local product, scale, width, height, splits, pads, hasError, want = table.unpack(case, 1, 8)
			Scl.setProduct(float(product))
			local atlas = TextureAtlas.new()
			atlas:setDrawableScale(float(scale))
			local region = atlas:addRegion("a", Texture.new("a", 64, 64), 1, 2, width, height)
			region.splits, region.pads = splits, pads
			if hasError then
				atlas:addRegion("error", Texture.new("error", 9, 11), 0, 0, 9, 11)
				atlas:setErrorRegion("error")
			end
			for k, name in { "a", "missing" } do
				local label = `case {i}, {name}`
				if type(want[k]) == "string" then
					assert.errors(function()
						atlas:drawable(name)
					end, `IllegalArgumentException: {want[k]}`)
					continue
				end
				local class, sizes, same, count = table.unpack(want[k])
				local drawable = atlas:drawable(name)
				assert.equal(simpleName(drawable), class, label)
				for n, size in
					{
						drawable:getMinWidth(),
						drawable:getMinHeight(),
						drawable:getLeftWidth(),
						drawable:getRightWidth(),
						drawable:getTopHeight(),
						drawable:getBottomHeight(),
					}
				do
					assert.equal(bits(size), sizes[n], `{label}, size {n}`)
				end
				assert.equal(atlas:getDrawable(name) == drawable, same, label)
				assert.equal(atlas:getDrawables().size, count, label)
			end
		end
	end)
end

tests["the elements draw what Java's do"] = function()
	keeping(function()
		local list = drawn.setup()
		local alphaBg = told("alpha-bg", 128, 128)
		Tex.alphaBg = TextureRegionDrawable.new(TextureRegion.newInt(alphaBg, 0, 0, 128, 128))
		for i, case in vectors.draws do
			local product, kind, form, numbers, on, sizes, filters, want = table.unpack(case, 1, 8)
			local label = `case {i}`
			Scl.setProduct(float(product))
			local n = {}
			for k, value in numbers do
				n[k - 1] = float(value)
			end
			local texture, given = told("picture", 60, 50)
			local region = TextureRegion.newInt(texture, 2, 3, 40, 30)
			local e: any
			if kind == 0 then
				e = GridImage.new(1 + toInt(n[0]), 1 + toInt(n[1]))
				if on[1] then
					e:setImageSize(3 + toInt(n[2]) * 3, 2 + toInt(n[3]) * 3)
				end
			elseif kind == 1 then
				e = WarningBar.new()
				if on[1] then
					e.barWidth = n[0]
				end
				if on[2] then
					e.spacing = f32(n[1] + 5)
				end
				if on[3] then
					e.skew = n[2]
				end
			elseif kind == 4 then
				local function valid(): boolean
					return on[2]
				end
				e = ReqImage.new(if on[1] then region else WarningBar.new(), valid)
				assert.equal(e:valid(), on[2])
			else
				local thick = f32(n[0] / 8)
				if form == 0 then
					e = BorderImage.new(texture)
				elseif form == 1 then
					e = BorderImage.new(texture, thick)
				elseif form == 2 then
					e = BorderImage.new(region, thick)
				elseif form == 3 then
					e = BorderImage.new(TextureRegionDrawable.new(region))
				elseif form == 4 then
					e = BorderImage.new(nil)
				else
					e = BorderImage.new()
				end
				e.pad = if on[1] then f32(n[1] / 8) else 0
				if on[2] then
					local color = Color.new(f32(n[2] / 64), f32(n[3] / 64), f32(n[4] / 64), f32(n[5] / 64))
					assert.equal(e:border(color), e)
				end
				e:setScaling(Scaling.all[toInt(n[6]) % #Scaling.all + 1])
				e.drawAlpha = on[3]
				e.forceNearest = on[4]
			end
			for k, size in { e:getPrefWidth(), e:getPrefHeight(), e:getWidth(), e:getHeight() } do
				assert.equal(bits(size), sizes[k], `{label}, size {k}`)
			end
			e:setBounds(n[7], n[8], f32(n[9] * 8), f32(n[10] * 4))
			e.parentAlpha = f32(n[11] / 64)
			if kind ~= 4 then
				e:setScale(f32(n[0] / 32), f32(n[1] / 32))
			end
			e:act(f32(0.1))
			list:begin()
			e:draw()
			if Obj.instanceOf(e, BorderImage) then
				e:draw()
			end
			assert.equal(table.concat(given, ";"), table.concat(filters, ";"), `{label}: filters`)
			assert.equal(drawn.difference(list, want), nil, label)
		end
	end)
end

tests["a border starts as Java's"] = function()
	local border: any = BorderImage.new(TextureRegionDrawable.new(TextureRegion.new()))
	assert.equal(border.thickness, 4)
	assert.equal(border.pad, 0)
	assert.equal(border.forceNearest, false)
	assert.equal(border.drawAlpha, false)
end

tests["several displays take their turns as Java's do"] = function()
	keeping(function()
		for i, case in vectors.turns do
			local count, children, steps = table.unpack(case, 1, 3)
			local valid: { boolean } = {}
			local multi = MultiReqImage.new()
			local displays = {}
			for k = 1, count do
				displays[k] = ReqImage.new(Element.new(), function(): boolean
					return valid[k]
				end)
				multi:add(displays[k])
			end
			assert.equal(multi:getChildren().size, children)
			for s, step in steps do
				Time.delta = float(step[1])
				for k = 1, count do
					valid[k] = step[2][k]
				end
				multi:act(f32(0.1))
				for k = 1, count do
					assert.equal(displays[k].visibleField, step[3][k], `case {i}, step {s}, display {k}`)
				end
			end
		end
	end)
end

tests["numbers in a bundle's strings are written as Java writes them"] = function()
	keeping(function()
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:getProperties():put("one", "[{0}] of it")
		Core.bundle:getProperties():put("two", "{1} then {0}, {1}")
		for i, case in vectors.formats do
			local format = if case[2]
				then IntFormat.new(case[1], function(x: number): string
					return `<{Num.int32(x * 2)}>`
				end)
				else IntFormat.new(case[1])
			for k, call in case[3] do
				local function get(): string
					return if call[2] == nil then format:get(call[1]) else format:get(call[1], call[2])
				end
				if type(call[3]) == "table" then
					assert.errors(get, call[3][1])
				else
					assert.equal(get(), call[3], `case {i}, call {k}`)
				end
			end
		end
	end)
end

tests["what can be displayed is, unless it says otherwise"] = function()
	assert.equal(Displayable.displayable({}), true)
end

tests["the interface's images are upstream's, and load from the atlas"] = function()
	if fs.isDir("upstream/mindustry") then
		assert.equal(fs.readFile(uiData.TEX), uiData.tex())
	end
	keeping(function()
		local atlas = TextureAtlas.new()
		atlas:addRegion("error", Texture.new("error", 1, 1), 0, 0, 1, 1)
		atlas:setErrorRegion("error")
		atlas:addRegion("button-edge-over-4", Texture.new("button-edge-over-4", 12, 9), 0, 0, 12, 9)
		Core.atlas = atlas
		local before = table.clone(Tex)
		Tex.load()
		assert.equal(Tex.buttonEdgeOver4:getMinWidth(), 12)
		assert.equal(Tex.whiteui:getRegion(), atlas.error)
		for name in Tex do
			Tex[name] = before[name]
		end
	end)
end

return tests
