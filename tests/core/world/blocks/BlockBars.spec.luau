--!strict
-- Rodustry: original file (GPL-3.0).
-- The bars of the payload, unit and campaign blocks and the cursors over them, against Java's:
-- data/upstream/vectors/blockbars.json (tools/extract/VectorsPayloads.java's blockBars), run again by
-- tests/blockbars.luau.
local blockbars = require("../../../blockbars")
local Core = require("../../../../src/core/arc/Core")
local Fonts = require("../../../../src/core/ui/Fonts")
local fs = require("@lune/fs")
local Icon = require("../../../../src/core/gen/Icon")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local payloadreplay = require("../../../payloadreplay")
local Styles = require("../../../../src/core/ui/Styles")
local Tex = require("../../../../src/core/gen/Tex")
local UI = require("../../../../src/core/core/UI")

local tests: { [string]: () -> () } = {}
for _, scenario in json.decode(fs.readFile("data/upstream/vectors/blockbars.json"), { null = "null" }).scenarios do
	tests[scenario.name] = function()
		local ok, err = pcall(payloadreplay.run, scenario, blockbars.prepare)
		blockbars.clear()
		if not ok then
			error(err, 0)
		end
	end
end
return keep({ Core, Fonts, Icon, Styles, Tex, UI }, tests)
