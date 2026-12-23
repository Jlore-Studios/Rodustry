--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemSelection's picker, and the configurations and information panels of the payload, unit and campaign blocks, against
-- Java's: data/upstream/vectors/blockmenus.json (tools/extract/VectorsPayloads.java's MenuScenario), run again by
-- tests/blockmenus.luau.
local blockmenus = require("../../../blockmenus")
local Core = require("../../../../src/core/arc/Core")
local fs = require("@lune/fs")
local Icon = require("../../../../src/core/gen/Icon")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local payloadreplay = require("../../../payloadreplay")
local Styles = require("../../../../src/core/ui/Styles")
local Tex = require("../../../../src/core/gen/Tex")
local UI = require("../../../../src/core/core/UI")

local tests: { [string]: () -> () } = {}
for _, scenario in json.decode(fs.readFile("data/upstream/vectors/blockmenus.json"), { null = "null" }).scenarios do
	tests[scenario.name] = function()
		local ok, err = pcall(payloadreplay.run, scenario, blockmenus.prepare)
		blockmenus.clear()
		if not ok then
			error(err, 0)
		end
	end
end
return keep({ Core, Icon, Styles, Tex, UI }, tests)
