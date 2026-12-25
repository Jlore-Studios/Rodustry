--!strict
-- Rodustry: original file (GPL-3.0).
-- The campaign's world that tools/bases measures: one that has just landed in a sector, or one that goes on with what `lune run tools/bases/long --keep
-- <file>` wrote after some minutes there. A save holds neither who rests nor the random state, so what goes on is another game than the one that
-- was saved, but the same each time, and it takes some seconds until its buildings have come to rest.
local fs = require("@lune/fs")
local landing = require("./landing")

-- Inside of hostcampaign.closing. `load` is a require by path from the root.
return function(load: (path: string) -> any, host: any, sector: string, from: string?): any
	landing.open(load("src/core/ui/dialogs/PlanetDialog"))
	local world = host.create({
		campaign = if from ~= nil and from ~= ""
			then { state = buffer.fromstring(fs.readFile(from)) }
			else { sector = landing.sector(sector) },
	})
	load("src/api").settleClasses()
	return world
end
