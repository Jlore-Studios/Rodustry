--!strict
-- Rodustry: original file (GPL-3.0).
-- What the bars of the power blocks show, held to Java's bit for bit: worlds tools/extract/VectorsPower.java (bars) ran in
-- Mindustry, replayed by tests/powerreplay.luau.
local fs = require("@lune/fs")
local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local powerreplay = require("../../../../powerreplay")

local Core = require("../../../../../src/core/arc/Core")
local I18NBundle = require("../../../../../src/core/arc/util/I18NBundle")
local Locale = require("../../../../../src/core/java/Locale")
local TextFormatter = require("../../../../../src/core/arc/util/TextFormatter")
local UI = require("../../../../../src/core/core/UI")

local tests: { [string]: () -> () } = {}

powerreplay.launch()
local java: any = json.decode(fs.readFile("data/upstream/vectors/powerbars.json"), { null = powerreplay.NULL })

-- Block's own bars, which are the world lane's. They are compared as soon as they are there.
local BLOCK = { "^health$", "^power$", "^items$", "^liquid" }

local function waits(name: string, err: any)
	for _, pattern in BLOCK do
		if string.find(name, pattern) ~= nil and string.find(err, "Block: not yet ported (UI)", 1, true) ~= nil then
			return
		end
	end
	error(`bar {name}: {err}`, 0)
end

for i, scenario in java.scenarios do
	tests[scenario.name] = function()
		local core = Core :: any
		core.bundle = I18NBundle.createEmptyBundle()
		core.bundle.formatter = TextFormatter.new(Locale.ROOT, true)
		for key, text in java.texts do
			core.bundle:getProperties():put(key, text)
		end
		local units, was = { UI.billions, UI.millions, UI.thousands }, powerreplay.barWaits
		UI.billions, UI.millions, UI.thousands = "B", "M", "K"
		powerreplay.barWaits, powerreplay.barsCompared = waits, 0
		local ok, err = pcall(powerreplay.run, scenario)
		powerreplay.barWaits = was
		UI.billions, UI.millions, UI.thousands = units[1], units[2], units[3]
		assert.truthy(ok, tostring(err))
		assert.truthy(powerreplay.barsCompared >= ({ 100, 24, 150 })[i], `{powerreplay.barsCompared} bars compared`)
	end
end

tests["every world Java ran is here"] = function()
	assert.equal(#java.scenarios, 3)
end

return keep({ Core }, tests)
