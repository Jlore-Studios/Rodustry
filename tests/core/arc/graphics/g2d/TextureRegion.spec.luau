--!strict
-- Rodustry: original file (GPL-3.0).
-- TextureRegion and AtlasRegion (src/core/arc/graphics/g2d) against Java's: random setters on random regions, by
-- textureregion.json (tools/extract/VectorsView.java), to the bit.
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local Core = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local json = require("../../../../../tools/json")
local Num = require("../../../../../src/core/java/Num")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/textureregion.json"))

local function state(r: any): { number }
	return { r.u, r.v, r.u2, r.v2, r.width, r.height, r.scale }
end

local function floats(values: { any }): { any }
	local out = {}
	for i, value in values do
		out[i] = if type(value) == "number" then f32(value) else (if value == "NaN" then 0 / 0 else value)
	end
	return out
end

return keep({ Core }, {
	["every setter leaves what Java's does"] = function()
		for i, case in vectors do
			local texture = Texture.new("t", case.texture[1], case.texture[2])
			local x, y, w, h = table.unpack(case.region)
			local r = TextureAtlas.AtlasRegion.new(texture, x, y, w, h)
			r.offsetX, r.offsetY = case.offset[1], case.offset[2]
			r.rotate = case.rotate
			assert.equal(state(r), floats(case.start), `region {i}`)
			for s, step in case.steps do
				local name = step[1]
				local n = #step
				local args = {}
				for k = 2, n - 6 do
					args[k - 1] = if type(step[k]) == "number" then f32(step[k]) else step[k]
				end
				r[name](r, table.unpack(args))
				local label = `region {i}, step {s} ({name})`
				assert.equal(state(r), floats(step[n - 5]), label)
				local ratio = r:ratio()
				assert.equal(
					{ r:getX(), r:getY(), r.offsetX, r.offsetY },
					{ step[n - 4], step[n - 3], step[n - 2], step[n - 1] },
					label
				)
				local want = step[n]
				if type(want) == "number" then
					assert.equal(ratio, f32(want), label)
				else
					assert.truthy(if want == "NaN" then ratio ~= ratio else ratio == math.huge, label)
				end
			end

			if case.split ~= nil then
				local got = {}
				for _, column in TextureRegion.splitTexture(texture, 7, 9) do
					for _, tile in column do
						table.insert(got, state(tile))
					end
				end
				assert.equal(#got, #case.split, `region {i}'s tiles`)
				for k, tile in case.split do
					assert.equal(got[k], floats(tile), `region {i}'s tile {k}`)
				end
			end
			local inner = TextureRegion.new(TextureRegion.newInt(texture, x, y, math.abs(w), math.abs(h)), 1, 2, 3, 4)
			assert.equal(state(inner), floats(case.inner), `region {i}'s part`)
		end
	end,

	["the constructors"] = function()
		local texture = Texture.new("t", 20, 10)
		assert.equal(state(TextureRegion.new()), { 0, 0, 0, 0, 0, 0, 1 })
		assert.equal(TextureRegion.new():split(1, 1), nil)
		assert.equal(state(TextureRegion.new(texture)), { 0, 0, 1, 1, 20, 10, 1 })
		assert.equal(state(TextureRegion.new(texture, 10, 5)), { 0, 0, 0.5, 0.5, 10, 5, 1 })
		assert.equal(state(TextureRegion.new(texture, 0.5, 0, 1, 0.5)), { 0.5, 0, 1, 0.5, 10, 5, 1 })
		local region = TextureRegion.newInt(texture, 5, 5, 10, 5)
		region.scale = 2
		assert.equal(state(region), { 0.25, 0.5, 0.75, 1, 10, 5, 2 })
		assert.equal(state(TextureRegion.new(region)), state(region))
		local other = TextureRegion.new()
		other:set(texture, 5, 5, 10, 5)
		other.scale = 2
		assert.equal(state(other), state(region))
		assert.equal(region:toString(), "TextureRegion{texture=t, width=10, height=5}")
		assert.equal(TextureRegion.new():toString(), "TextureRegion{texture=null, width=0, height=0}")
	end,

	["a 1x1 region reads the middle of its pixel, and an empty one grows on from its corner"] = function()
		local texture = Texture.new("t", 4, 2)
		assert.equal(state(TextureRegion.newInt(texture, 1, 1, 1, 1)), { 0.3125, 0.625, 0.4375, 0.875, 1, 1, 1 })
		local region = TextureRegion.newInt(texture, 1, 1, 0, 0)
		region:setWidth(2)
		region:setHeight(1)
		assert.equal(state(region), { 0.25, 0.5, 0.75, 1, 2, 1, 1 })
		region:scroll(0, 0)
		assert.equal(state(region), { 0.25, 0.5, 0.75, 1, 2, 1, 1 })
	end,

	["scl, found and asAtlas"] = function()
		local atlas = TextureAtlas.new()
		local error_ = atlas:addRegion("error", Texture.new("error", 2, 2), 0, 0, 2, 2)
		atlas:setErrorRegion("error")
		local region = TextureRegion.new(Texture.new("t", 4, 4))
		region.scale = 0.5
		Core.atlas = nil
		assert.equal(region:found(), false)
		Core.atlas = atlas
		assert.equal(region:found(), true)
		assert.equal(error_:found(), false)
		assert.truthy(error_:asAtlas() == error_)
		assert.errors(function()
			region:asAtlas()
		end, "ClassCastException")
		Draw.sclField = 0.25
		assert.equal(region:scl(), 0.125)
		Draw.sclField = 1
		assert.equal(region:scl(), 0.5)
	end,
})
