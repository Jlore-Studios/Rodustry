--!strict
-- Rodustry: original file (GPL-3.0).
-- The pickers, the teams of a core, the bars and what a client sees as a core lands and launches, against Java's:
-- data/upstream/vectors/distributionmenus.json (tools/extract/VectorsDistribution.java's Menus), run again by
-- tests/coremenus.luau, tests/blockmenus.luau and tests/blockbars.luau.
local coremenus = require("../../../../coremenus")
local Core = require("../../../../../src/core/arc/Core")
local Fonts = require("../../../../../src/core/ui/Fonts")
local fs = require("@lune/fs")
local Icon = require("../../../../../src/core/gen/Icon")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local payloadreplay = require("../../../../payloadreplay")
local Styles = require("../../../../../src/core/ui/Styles")
local Tex = require("../../../../../src/core/gen/Tex")
local UI = require("../../../../../src/core/core/UI")

local tests: { [string]: () -> () } = {}
for _, scenario in json.decode(fs.readFile("data/upstream/vectors/distributionmenus.json"), { null = "null" }).scenarios do
	tests[scenario.name] = function()
		local ok, err = pcall(payloadreplay.run, scenario, coremenus.prepare)
		coremenus.clear()
		if not ok then
			error(err, 0)
		end
	end
end
return keep({ Core, Fonts, Icon, Styles, Tex, UI }, tests)
