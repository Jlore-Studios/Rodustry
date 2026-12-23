--!strict
-- Rodustry: original file (GPL-3.0).
-- Drawf (src/core/graphics/Drawf.luau) and the lights it adds (LightRenderer), against what upstream's drew: every
-- overload, from random states, by drawf.json (tools/extract/VectorsView.java). LightRenderer.spec has the buffer.
local assert = require("../../assert")
local drawcases = require("../../drawcases")
local drawn = require("../../drawn")
local Drawf = require("../../../src/core/graphics/Drawf")
local json = require("../../../tools/json")
local Lod = require("../../../src/core/graphics/Lod")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/drawf.json"))

return {
	["every call draws what Java's does"] = function()
		local list = drawn.setupRenderer()
		local before = Time.time
		Time.time = 37.5
		local failures = {}
		for i, case in vectors.cases do
			local ok, difference = pcall(drawcases.run, list, case)
			if not ok or difference ~= nil then
				table.insert(failures, `case {i}, Drawf.{case.fn}({case.sig}): {difference}`)
			end
		end
		Time.time = before
		Lod.alpha1 = 1
		Lod.alpha2 = 1
		drawn.teardownRenderer()
		assert.none(failures, "differ from Java")
	end,

	["underwater hands the drawing to the floor renderer"] = function()
		drawn.setupRenderer()
		local got = {}
		Vars.renderer.blocks = {
			floor = {
				drawUnderwater = function(_self: any, run: any)
					table.insert(got, run)
				end,
			},
		}
		local run = function() end
		Drawf.underwater(run)
		assert.equal(got, { run })
		drawn.teardownRenderer()
	end,

	["the vectors cover every method"] = function()
		-- checkBleed draws nothing, construct is in BuildingDraws.spec, and underwater is above.
		local covered: { [string]: boolean } = { checkBleed = true, construct = true, underwater = true }
		for _, case in vectors.cases do
			covered[case.fn] = true
		end
		local missing = {}
		for name, value in Drawf :: any do
			if type(value) == "function" and not covered[name] then
				table.insert(missing, name)
			end
		end
		assert.none(missing, "have no vectors")
	end,
}
