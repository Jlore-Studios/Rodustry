--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.scene.style's drawables against Java's results in data/upstream/vectors/scene-style.json
-- (tools/extract/VectorsArcScene.java): the sizes each has, made and copied and set, to the bit, and what each draws.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local scenes = require("../../../scenes")
local BaseDrawable = require("../../../../src/core/arc/scene/style/BaseDrawable")
local Batch = require("../../../../src/core/arc/graphics/g2d/Batch")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local NinePatch = require("../../../../src/core/arc/graphics/g2d/NinePatch")
local NinePatchDrawable = require("../../../../src/core/arc/scene/style/NinePatchDrawable")
local Num = require("../../../../src/core/java/Num")
local ScaledNinePatchDrawable = require("../../../../src/core/arc/scene/style/ScaledNinePatchDrawable")
local Scl = require("../../../../src/core/arc/scene/ui/layout/Scl")
local Texture = require("../../../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../../../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../../../src/core/arc/scene/style/TextureRegionDrawable")
local TiledDrawable = require("../../../../src/core/arc/scene/style/TiledDrawable")
local Tmp = require("../../../../src/core/arc/util/Tmp")
local TransformDrawable = require("../../../../src/core/arc/scene/style/TransformDrawable")

local f32 = Num.f32
local bits, float = scenes.bits, scenes.float

-- What was drawn, as VectorsArcScene's Recorder writes it.
local Recorder: any = setmetatable({}, Batch :: any)
Recorder.__index = Recorder
function Recorder.draw(self: any, t: any, x: number, y: number, ox: number, oy: number, w: number, h: number, r: number)
	assert.truthy(t.texture == self.texture, "a region of another texture")
	table.insert(
		self.out,
		{ "r", tonumber(bits(self:getPackedColor())), x, y, ox, oy, w, h, r, t.u, t.v, t.u2, t.v2 } :: { any }
	)
end
function Recorder.drawVertices(self: any, _texture: any, v: { number }, offset: number, count: number)
	local call: { any } = { "q" }
	for i = offset, offset + count - 1 do
		table.insert(call, if i % 6 == 2 or i % 6 == 5 then tonumber(bits(v[i + 1])) else v[i + 1])
	end
	table.insert(self.out, call)
end
function Recorder.flush() end

local batch: any

-- The port draws in doubles, where Java rounds to floats.
local function near(got: number, want: number): boolean
	return math.abs(got - want) <= 5e-5 + 1e-5 * math.abs(want)
end

local function compare(want: any, where: string)
	local got = batch.out
	assert.equal(#got, #want, `{where}: how many`)
	for i, call in want do
		assert.equal(#got[i], #call, `{where} {i}`)
		for k, v in call do
			local mine = got[i][k]
			local same = mine == v or type(v) == "number" and type(mine) == "number" and v < 1e6 and near(mine, v)
			assert.truthy(same, `{where} {i}: number {k} is {mine}, and Java's is {v}`)
		end
	end
end

local function draws(d: any, a: { number }, plain: any, turned: any, where: string)
	batch.out = {}
	Draw.color(1, 0.5, 0.25, 0.75)
	d:draw(a[1], a[2], a[3], a[4])
	compare(plain, `{where}, drawn`)
	batch.out = {}
	Draw.color(1, 0.5, 0.25, 0.75)
	local function turn()
		d:draw(a[1], a[2], a[5], a[6], a[3], a[4], a[7], a[8], a[9])
	end
	if turned == nil or type(turned) ~= "table" then
		assert.errors(turn, "UnsupportedOperationException")
	else
		turn()
		compare(turned, `{where}, turned`)
	end
end

local function sizes(d: any): string
	return `{bits(
		d:getLeftWidth(),
		d:getRightWidth(),
		d:getTopHeight(),
		d:getBottomHeight(),
		d:getMinWidth(),
		d:getMinHeight()
	)} {d:toString()}`
end

local makers: { [string]: (region: any, patch: any, by: number, set: number) -> any } = {}
function makers.base()
	return BaseDrawable.new()
end
function makers.nine(_, patch)
	return NinePatchDrawable.new(patch)
end
function makers.scaled(_, patch)
	return ScaledNinePatchDrawable.new(patch)
end
function makers.scaledBy(_, patch, by)
	return ScaledNinePatchDrawable.new(patch, by)
end
function makers.region(region)
	return TextureRegionDrawable.new(region)
end
function makers.regionScale(region, _, by)
	return TextureRegionDrawable.new(region, by)
end
function makers.tiled(region)
	return TiledDrawable.new(region)
end
function makers.copyBase(region, _, by, set)
	local from = TextureRegionDrawable.new(region, by)
	from:setName("named")
	from:setLeftWidth(set)
	return BaseDrawable.new(from)
end
function makers.copyNine(_, patch, by)
	return NinePatchDrawable.new(ScaledNinePatchDrawable.new(patch, by))
end
function makers.copyScaled(_, patch)
	local from = NinePatchDrawable.new(patch)
	from:setName("patch")
	return ScaledNinePatchDrawable.new(from)
end
function makers.copyRegion(region, _, by, set)
	local from = TextureRegionDrawable.new(region, by):tint(0.5, 1, 0.5, 1)
	from:setTopHeight(set)
	return TextureRegionDrawable.new(from)
end
function makers.copyTiled(region, _, by, set)
	local from = TextureRegionDrawable.new(region, by)
	from:setBottomHeight(set)
	return TiledDrawable.new(from)
end

-- Runs with a screen, and a recorder as the batch.
local function recorded(run: () -> ())
	scenes.hosted(function()
		batch = setmetatable({ out = {} }, Recorder)
		Batch.construct(batch)
		Core.batch = batch
		local ok, e = pcall(run)
		Scl.setProduct(1)
		if not ok then
			error(e, 0)
		end
	end)
end

return {
	["drawables have Java's sizes, and draw what Java's do"] = function()
		local cases = json.decode(fs.readFile("data/upstream/vectors/scene-style.json"))
		assert.equal(#cases, 120)
		recorded(function()
			for i, case in cases do
				local kind, n = case[1], case[2]
				local where = `case {i}, {kind}`
				local by, set = float(case[3][1]), float(case[3][2])
				Scl.setProduct(float(case[3][3]))
				batch.texture = Texture.new("t", n[1], n[2])
				local region = TextureRegion.newInt(batch.texture, n[3], n[4], n[5], n[6])
				-- What another drawable left there.
				Tmp.tr1:set(Texture.new("other", 8, 8))
				local d = makers[kind](region, NinePatch.new(region, n[7], n[8], n[9], n[10]), by, set)
				assert.equal(sizes(d), case[5], `{where}, made`)
				d:setLeftWidth(set)
				d:setTopHeight(f32(set / 2))
				d:setMinHeight(f32(set * 3))
				if string.find(kind, "[tT]iled") and (i - 1) % 24 > 11 then
					d:setTileSize(f32(18 + f32(by * 5)), f32(16 + set))
				end
				assert.equal(sizes(d), case[6], `{where}, set`)
				assert.equal(bits(d:imageSize()), tostring(case[7]), `{where}, its image's size`)
				assert.equal(TransformDrawable.instanceOf(d), case[8], `{where}, whether it can turn`)
				local a = {}
				for k, v in case[4] do
					a[k] = float(v)
				end
				draws(d, a, case[9], case[10], where)
				if type(case[11]) == "table" then
					local tint = Color.new(float(case[3][4]), float(case[3][5]), 0.25, 0.5)
					local t = d:tint(tint)
					assert.equal(sizes(t), case[11][1], `{where}, tinted`)
					draws(t, a, case[11][2], case[11][3], `{where}, tinted`)
				end
			end
		end)
	end,

	["a drawable's region, patch and name are its caller's to set"] = function()
		recorded(function()
			local region = TextureRegion.newInt(Texture.new("t", 64, 64), 0, 0, 32, 16)
			local d = TextureRegionDrawable.new()
			assert.equal(d:getRegion(), nil)
			assert.truthy(d:set(region) == d and d:getRegion() == region)
			assert.equal(d:getMinWidth(), 32)
			assert.equal(d:getMinHeight(), 16)
			local patch = NinePatch.new(region, 1, 2, 3, 4)
			local n = NinePatchDrawable.new()
			assert.equal(n:getPatch(), nil)
			n:setPatch(patch)
			assert.truthy(n:getPatch() == patch)
			assert.equal(n:getRightWidth(), 2)
			n:setName("frame")
			assert.equal(n:getName(), "frame")
			assert.equal(n:toString(), "frame")
			local tiled = TiledDrawable.new()
			tiled:set(region)
			local tinted = tiled:tint(0.5, 0.25, 1, 1)
			assert.equal(bits(tinted:getColor().r, tinted:getColor().g), bits(0.5, 0.25))
			assert.equal(tiled:getColor().r, 1)
			assert.truthy(not TransformDrawable.instanceOf(BaseDrawable.new()))
			assert.truthy(not TransformDrawable.instanceOf(nil))
		end)
	end,
}
