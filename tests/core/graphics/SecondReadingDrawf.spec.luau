--!strict
-- Rodustry: original file (GPL-3.0).
-- What a float's rounding decides in Drawf (src/core/graphics/Drawf.luau), as Java decides it: how many dashes a line
-- has (one less can be as many draws, each longer, so their length is checked too), whether limitLine draws one, and the opacity of a turning sprite and of a shadow. The cases are
-- world-reading.json's (tools/extract/VectorsWorldReading.java), half of them ones that sums in doubles get wrong.
local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local Drawf = require("../../../src/core/graphics/Drawf")
local json = require("../../../tools/json")
local Num = require("../../../src/core/java/Num")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/world-reading.json"))

local f32 = Num.f32
local white = Color.white

local kinds: { [string]: (...number) -> () } = {
	dashLine = function(x, y, x2, y2)
		Drawf.dashLine(white, x, y, x2, y2)
	end,
	dashLineBasic = Drawf.dashLineBasic,
	dashLineDst = function(x, y, x2, y2)
		Drawf.dashLineDst(white, x, y, x2, y2)
	end,
	dashSquare = function(x, y, size)
		Drawf.dashSquare(white, x, y, size)
	end,
	dashSquareBasic = Drawf.dashSquareBasic,
	limitLine = function(x, y, x2, len1, len2)
		Drawf.limitLine(Vec2.new(x, y), Vec2.new(x2, y), len1, len2, white)
	end,
	spinSprite = function(rotation, alpha)
		Draw.alpha(alpha)
		Drawf.spinSprite(Core.atlas:find("white"), 0, 0, rotation)
	end,
	squareShadow = function(alpha)
		Drawf.squareShadow(0, 0, 8, alpha)
	end,
	shadow = function(alpha)
		Drawf.shadow(0, 0, 8, alpha)
	end,
}
-- Those whose result is the last sprite's color, and not how many were drawn.
local colors = { spinSprite = true, squareShadow = true, shadow = true }

-- How long the lines in the list are together: each from its second corner to its third, which are NaN for a line
-- between two places that are the same.
local function length(list: any): number
	local sum = 0
	for i = 0, list.count - 1 do
		local x, y = list:corner(i, 1)
		local x2, y2 = list:corner(i, 2)
		local long = math.sqrt((x2 - x) ^ 2 + (y2 - y) ^ 2)
		if long == long then
			sum += long
		end
	end
	return sum
end

local tests = {}
for name, run in kinds do
	tests[`{name} rounds as Java does`] = function()
		local list = drawn.setupRenderer()
		local failures = {}
		for i, case in vectors[name] do
			local args = {}
			local results = if colors[name] then 1 else 2
			for k = 1, #case - results do
				args[k] = f32(case[k])
			end
			list:begin()
			Draw.reset()
			run(table.unpack(args))
			list:finish()
			local where = `case {i} ({table.concat(args, ", ")})`
			if colors[name] then
				local got = list:color(list.count - 1)
				if got ~= case[#case] then
					table.insert(failures, `{where}: color {got}, Java {case[#case]}`)
				end
			else
				local count, long = case[#case - 1], case[#case]
				-- limitLine's is whether there is a line at all: the one between its circles can be a rounding long.
				local off = if name == "limitLine" then 0 else math.abs(length(list) - long)
				if list.count ~= count or off > 0.001 + long * 0.0001 then
					table.insert(failures, `{where}: {list.count} draws, {length(list)} long, Java {count}, {long}`)
				end
			end
		end
		drawn.teardownRenderer()
		assert.none(failures, "differ from Java")
	end
end

tests["the vectors cover every kind"] = function()
	for name in vectors do
		assert.equal(kinds[name] ~= nil or name == "floorRange", true, name)
	end
	for name in kinds do
		assert.equal(#vectors[name] >= 24, true, name)
	end
end

return tests
