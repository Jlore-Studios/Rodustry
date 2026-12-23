--!strict
-- Rodustry: original file (GPL-3.0).
-- Trail (src/core/graphics/Trail.luau) against upstream's: trails that move, shorten, copy and draw, step by step, by
-- trail.json (tools/extract/VectorsView.java).
local assert = require("../../assert")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local drawcases = require("../../drawcases")
local drawn = require("../../drawn")
local json = require("../../../tools/json")
local Num = require("../../../src/core/java/Num")
local Time = require("../../../src/core/arc/util/Time")
local Trail = require("../../../src/core/graphics/Trail")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/trail.json"))

return {
	["moves, shortens and draws as Java's does"] = function()
		local list = drawn.setupRenderer()
		local before = Time.delta
		local failures = {}
		for i, case in vectors do
			local trail = Trail.new(case.length)
			for n, step in case.steps do
				Time.delta = f32(step.delta)
				local kind, a, b, c = table.unpack(step.step)
				list:begin()
				if kind == "update" then
					trail:update(f32(a), f32(b), if c ~= nil then f32(c) else nil)
				elseif kind == "copy" then
					trail = trail:copy()
				elseif kind == "draw" then
					Draw.z(0)
					trail:drawCap(drawcases.color(a), f32(b))
					trail:draw(drawcases.color(a), f32(b))
				else
					(trail :: any)[kind](trail)
				end
				list:finish()
				local difference = drawn.difference(list, step.drawn)
				if trail:size() ~= step.size then
					difference = `size {trail:size()}, Java {step.size}`
				elseif not drawn.near(trail:width(), step.width) then
					difference = `width {trail:width()}, Java {step.width}`
				end
				if difference ~= nil then
					table.insert(failures, `trail {i}, step {n} ({kind}): {difference}`)
					break
				end
			end
		end
		Time.delta = before
		drawn.teardownRenderer()
		assert.none(failures, "differ from Java")
	end,
}
