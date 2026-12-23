--!strict
-- Rodustry: original file (GPL-3.0).
-- AttackIndicators (src/core/game/AttackIndicators.luau) against a run of 400 random operations on Java's
-- (data/upstream/vectors/game-indicators.json, by tools/extract/VectorsGame.java): the packed longs after each, and the
-- index the map gives each position.
local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local AttackIndicators = require("../../../src/core/game/AttackIndicators")
local Long = require("../../../src/core/java/Long")
local Num = require("../../../src/core/java/Num")
local Time = require("../../../src/core/arc/util/Time")

return {
	["the indicators and their index follow Java's"] = function()
		local indicators = AttackIndicators.new()
		local delta = Time.delta
		local steps = json.decode(fs.readFile("data/upstream/vectors/game-indicators.json"))
		local ok, err = pcall(function()
			for i, step in steps do
				if step.op == "clear" then
					indicators:clear()
				elseif type(step.op) == "table" then
					indicators:add(step.op[1], step.op[2])
				else
					Time.delta = calls.float(step.op)
					indicators:update()
				end
				local list, index = {}, {}
				for k = 0, indicators:list().size - 1 do
					local hi, lo = indicators:list():get(k)
					list[k + 1] = Long.toHex(hi, lo)
					index[k + 1] = indicators.posToIndex:get(Num.int32(lo), -1)
				end
				assert.equal(list, step.list, `step {i}: the list`)
				assert.equal(index, step.index, `step {i}: the index`)
			end
		end)
		Time.delta = delta
		if not ok then
			error(err, 0)
		end
		assert.equal(#steps, 400)
	end,

	["an indicator goes once its time reaches the duration, not before"] = function()
		local delta = Time.delta
		local indicators = AttackIndicators.new()
		indicators:add(3, 4)
		Time.delta = 899.5
		indicators:update()
		local before = indicators:list().size
		Time.delta = 0.5
		indicators:update()
		Time.delta = delta
		assert.equal(before, 1)
		assert.equal(indicators:list().size, 0)
	end,
}
