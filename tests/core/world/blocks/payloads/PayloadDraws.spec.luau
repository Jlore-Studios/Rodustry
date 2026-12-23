--!strict
-- Rodustry: original file (GPL-3.0).
-- What the payload blocks (src/core/world/blocks/payloads) draw, against Java: every sprite and quad, in order, of
-- data/upstream/vectors/payloaddraws.json (tools/extract/VectorsPayloads.java's Draws).

local blockdraws = require("../../../../blockdraws")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")

return blockdraws.tests(json.decode(fs.readFile("data/upstream/vectors/payloaddraws.json")))
