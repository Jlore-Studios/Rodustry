--!strict
-- Rodustry: original file (GPL-3.0).
-- What the unit blocks (src/core/world/blocks/units) draw, against Java: every sprite and quad, in order, of
-- data/upstream/vectors/unitdraws.json (tools/extract/VectorsPayloads.java's Draws).

local blockdraws = require("../../../../blockdraws")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")

return blockdraws.tests(json.decode(fs.readFile("data/upstream/vectors/unitdraws.json")))
