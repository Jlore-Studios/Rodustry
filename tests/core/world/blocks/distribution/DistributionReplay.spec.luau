--!strict
-- Rodustry: original file (GPL-3.0).
-- The distribution, storage and sandbox blocks' buildings at work, against Java: every world that
-- tools/extract/VectorsDistribution.java ran, replayed on the port's own Building, Tile and World and held to Java to
-- the bit (tests/distributionreplay.luau). Conveyors, ducts, bridges, sorters, gates, junctions, routers, mass drivers,
-- unloaders, containers, cores and sources: what they accept, pass on, save and read back, and the random numbers they
-- take.

local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local replay = require("../../../../distributionreplay")

-- A world that stops at a piece another lane still ports: the error it must end with until then. Java's answer is
-- already recorded, so once the piece lands this fails, to say that the entry can go.
local WAITS: { [string]: string } = {
	-- MassDriverBuild.fire: BulletType.create (bullets).
	["mass drivers"] = "BulletType: not yet ported",
}

local tests: { [string]: () -> () } = {}
for _, file in { "distributionitems", "distributionbridges", "distributionstorage" } do
	local data: any = json.decode(fs.readFile(`data/upstream/vectors/{file}.json`), { null = "null" } :: any)
	for _, scenario in data.scenarios do
		local waits = WAITS[scenario.name]
		tests[`{scenario.name}, as Java runs it`] = if waits
			then function()
				assert.errors(function()
					replay.run(scenario)
				end, waits)
			end
			else function()
				replay.run(scenario)
			end
	end
end

return tests
