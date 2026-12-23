--!strict
-- Rodustry: original file (GPL-3.0).
-- What the campaign blocks (src/core/world/blocks/campaign) draw, against Java: every sprite and quad, in order, of
-- data/upstream/vectors/campaigndraws.json (tools/extract/VectorsPayloads.java's Draws).

local blockdraws = require("../../../../blockdraws")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local Core = require("../../../../../src/core/arc/Core")
local keep = require("../../../../keep")

return keep({ Core }, blockdraws.tests(json.decode(fs.readFile("data/upstream/vectors/campaigndraws.json"))))
