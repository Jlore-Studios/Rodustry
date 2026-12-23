--!strict
-- Rodustry: original file (GPL-3.0).
-- NinePatch (src/core/arc/graphics/g2d/NinePatch.luau) against Java's, by ninepatch.json
-- (tools/extract/VectorsView.java): random cuts, colors, paddings and scales, and what each draws.
local assert = require("../../../../assert")
local Color = require("../../../../../src/core/arc/graphics/Color")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local drawcases = require("../../../../drawcases")
local drawn = require("../../../../drawn")
local JavaEnum = require("../../../../../src/core/java/JavaEnum")
local json = require("../../../../../tools/json")
local NinePatch = require("../../../../../src/core/arc/graphics/g2d/NinePatch")
local Num = require("../../../../../src/core/java/Num")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/ninepatch.json"))
local filters = JavaEnum.values(Texture.TextureFilter)

local SIZES = {
	"getLeftWidth",
	"getRightWidth",
	"getTopHeight",
	"getBottomHeight",
	"getMiddleWidth",
	"getMiddleHeight",
	"getTotalWidth",
	"getTotalHeight",
	"getPadLeft",
	"getPadRight",
	"getPadTop",
	"getPadBottom",
}

local function sizes(patch: any, want: { number }, name: string)
	for i, get in SIZES do
		local got = patch[get](patch)
		-- To the bit: layouts take these.
		assert.truthy(got == f32(want[i]), `{name}: {get} is {got}, and Java's is {want[i]}`)
	end
end

return {
	["random patches are Java's, and draw what Java's do"] = function()
		local list = drawn.setup()
		for i, case in vectors do
			local texture = Texture.new("t", case.texture[1], case.texture[2])
			texture:setFilter(filters[case.texture[3] + 1], filters[case.texture[4] + 1])
			local r, cut = case.region, case.cut
			local region = TextureRegion.newInt(texture, r[1], r[2], r[3], r[4])
			local tint, color = drawcases.color(case.tint), drawcases.color(case.draw)
			local patch = if case.kind == "whole"
				then NinePatch.new(region, tint)
				elseif case.kind == "texture" then NinePatch.new(texture, cut[1], cut[2], cut[3], cut[4])
				else NinePatch.new(region, cut[1], cut[2], cut[3], cut[4])
			if case.kind ~= "whole" then
				patch:setColor(tint)
			end
			assert.truthy(patch:getTexture() == texture)
			sizes(patch, case.first, `patch {i}`)
			if case.pads ~= nil and #case.pads == 4 then
				patch:setPadding(case.pads[1], case.pads[2], case.pads[3], case.pads[4])
			end
			local copy = if i % 2 == 1 then NinePatch.new(patch) else NinePatch.new(patch, color)
			patch:scale(f32(case.scale[1]), f32(case.scale[2]))
			sizes(patch, case["then"], `patch {i}, scaled`)
			sizes(copy, case.copy, `patch {i}'s copy`)

			local a = case.args
			local function drew(what: string, draw: () -> ())
				list:begin()
				draw()
				list:finish()
				assert.equal(drawn.difference(list, case[what]), nil, `patch {i}, {what}`)
			end
			Draw.color(color)
			drew("plain", function()
				patch:draw(a[1], a[2], a[5], a[6])
			end)
			drew("turned", function()
				patch:draw(a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], f32(a[9]))
			end)
			drew("copied", function()
				copy:draw(a[1], a[2], a[5], a[6])
			end)
			Draw.color()
		end
		drawn.teardownRenderer()
	end,

	["from nine regions, which must agree on their sizes"] = function()
		local texture = Texture.new("t", 100, 100)
		local function region(width: number, height: number): any
			return TextureRegion.newInt(texture, 0, 0, width, height)
		end
		local patches = {
			[NinePatch.TOP_LEFT + 1] = region(3, 4),
			[NinePatch.TOP_CENTER + 1] = region(10, 4),
			[NinePatch.MIDDLE_LEFT + 1] = region(3, 20),
			[NinePatch.BOTTOM_RIGHT + 1] = region(6, 7),
		}
		local patch = NinePatch.new(patches)
		assert.equal({ patch:getLeftWidth(), patch:getMiddleWidth(), patch:getRightWidth() }, { 3, 10, 6 })
		assert.equal({ patch:getTopHeight(), patch:getMiddleHeight(), patch:getBottomHeight() }, { 4, 20, 7 })
		assert.equal(patch:getColor():rgba8888(), Color.white:rgba8888())

		for index, bad: any in
			{
				[NinePatch.BOTTOM_LEFT] = { 4, 7, "Left side patches must have the same width" },
				[NinePatch.TOP_RIGHT] = { 5, 4, "Right side patches must have the same width" },
				[NinePatch.BOTTOM_CENTER] = { 10, 6, "Bottom side patches must have the same height" },
			}
		do
			local broken = table.clone(patches)
			broken[index + 1] = region(bad[1], bad[2])
			assert.errors(function()
				NinePatch.new(broken)
			end, bad[3])
		end
		local top = table.clone(patches)
		top[NinePatch.TOP_CENTER + 1] = region(10, 3)
		assert.errors(function()
			NinePatch.new(top)
		end, "Top side patches must have the same height")
		assert.errors(function()
			NinePatch.new({ [10] = region(1, 1) })
		end, "NinePatch needs nine TextureRegions")
		assert.errors(function()
			NinePatch.new(nil)
		end, "region cannot be null.")

		patches[NinePatch.TOP_LEFT + 1] = TextureRegion.newInt(Texture.new("other", 9, 9), 0, 0, 3, 4)
		assert.errors(function()
			NinePatch.new(patches)
		end, "All regions must be from the same texture.")
	end,

	["each padding falls back to its side until it is set"] = function()
		local patch = NinePatch.new(Texture.new("t", 40, 30), 1, 2, 3, 4)
		for i, side in { "Left", "Right", "Top", "Bottom" } do
			local dimension = if i <= 2 then "Width" else "Height"
			assert.equal(patch[`getPad{side}`](patch), i)
			patch[`set{side}{dimension}`](patch, i + 10)
			assert.equal(patch[`get{side}{dimension}`](patch), i + 10)
			assert.equal(patch[`getPad{side}`](patch), i + 10)
			patch[`setPad{side}`](patch, i + 20)
			assert.equal(patch[`getPad{side}`](patch), i + 20)
		end
		patch:setMiddleWidth(50)
		patch:setMiddleHeight(60)
		assert.equal({ patch:getTotalWidth(), patch:getTotalHeight() }, { 11 + 50 + 12, 13 + 60 + 14 })
	end,
}
