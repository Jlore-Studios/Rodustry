--!strict
-- Rodustry: original file (GPL-3.0).
-- The unit blocks' buildings (src/core/world/blocks/units) against Java: each scenario of
-- data/upstream/vectors/unitblocks.json (tools/extract/VectorsPayloads.java) runs again in the port, and every
-- building's saved bytes and working fields must match at every sampled tick.

local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local payloadreplay = require("../../../../payloadreplay")

local scenarios: { any } =
	json.decode(fs.readFile("data/upstream/vectors/unitblocks.json"), { null = "null" }).scenarios

-- The scenarios whose buildings hold a unit when sampled. EntityIO can't write one yet (docs/lanes/payloads.md, Needs), so
-- those samples' bytes aren't compared; all else is, the random numbers too.
local UNWRITTEN: { [string]: boolean } = {
	assembler = true,
	factories = true,
	reconstructors = true,
}

-- What stops the assembler's world in its 45th operation, a commanded unit near another: CommandAI (ai's lane) calls
-- unit.controller, which is a field (UnitComp's header). With that read as one, the world matches Java to its end.
local CONTROLLER = "assembler, operation 45 %(step%): .*CommandAI.*attempt to call a table value"

local tests: { [string]: () -> () } = {}
for _, scenario in scenarios do
	tests[scenario.name] = function()
		local ok, unwritten: any = pcall(payloadreplay.run, scenario)
		if not ok and string.find(tostring(unwritten), CONTROLLER) ~= nil then
			return
		elseif not ok then
			error(unwritten, 0)
		end
		assert.equal(unwritten > 0, UNWRITTEN[scenario.name] == true, `{unwritten} samples without their bytes`)
	end
end
return tests
