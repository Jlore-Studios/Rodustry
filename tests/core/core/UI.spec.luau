--!strict
-- Rodustry: original file (GPL-3.0).
-- UI (src/core/core/UI.luau) against UI.java's roundAmount, the rounding step at each boundary, and formatAmount.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Class = require("../../../src/core/java/Class")
local Control = require("../../../src/core/core/Control")
local UI = require("../../../src/core/core/UI") :: any

return {
	["roundAmount rounds down to the step Java's uses"] = function()
		local cases = {
			{ 0, 0 },
			{ 9, 9 },
			{ 10, 10 },
			{ 19, 10 },
			{ 99, 90 },
			{ 100, 100 },
			{ 199, 100 },
			{ 999, 900 },
			{ 1000, 1000 },
			{ 5555, 5500 },
			{ 9999, 9900 },
			{ 10000, 10000 },
			{ 12345, 12000 },
			{ 999999, 999000 },
			{ 1000000, 1000000 },
			{ 1234567, 1200000 },
			{ 999999999, 999900000 },
			{ 1000000000, 1000000000 },
			{ 1234567890, 1200000000 },
		}
		for _, case in cases do
			assert.equal(UI.roundAmount(case[1]), case[2], tostring(case[1]))
		end
	end,

	["formatAmount shortens a long as Java does"] = function()
		-- Of statelements.json, from tools/extract/VectorsPower.java.
		local java: any = json.decode(fs.readFile("data/upstream/vectors/statelements.json"))
		local names = { UI.billions, UI.millions, UI.thousands }
		UI.billions, UI.millions, UI.thousands = "B", "M", "K"
		local wrong = {}
		for _, case in java.amounts do
			local got = UI.formatAmount(tonumber(case[1]) :: number)
			if got ~= case[2] then
				table.insert(wrong, `{case[1]} is {got}, not {case[2]}`)
			end
		end
		UI.billions, UI.millions, UI.thousands = names[1], names[2], names[3]
		assert.none(wrong, "amounts that aren't Java's")
		assert.truthy(#java.amounts > 70)
	end,

	["it is loaded after the control, its fonts and the mods"] = function()
		-- As the client's Launcher does: Class has its own names only for what content is made of.
		if Class.ofModule(Control) == nil then
			Class.define(Control, { name = "mindustry.core.Control", kind = "class", opaque = true })
		end
		local wanted = {}
		for _, descriptor in UI:getDependencies() do
			table.insert(wanted, descriptor:toString())
		end
		assert.equal(wanted, {
			"Control, mindustry.core.Control",
			"outline, arc.graphics.g2d.Font",
			"default, arc.graphics.g2d.Font",
			"Mods, mindustry.mod.Mods",
		})
	end,
}
