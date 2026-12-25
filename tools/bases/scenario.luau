--!strict
-- Rodustry: original file (GPL-3.0).
-- Sector 27 as a scene like the bench's, for what takes one by its path: `bench/pair . tools/bases/scenario`, `bench/native-choose`.
-- A campaign lands there with a core alone. `length` is how many ticks a server that can't keep up has in each update.
local Api = require("../../src/api")
local PlanetDialog: any = require("../../src/core/ui/dialogs/PlanetDialog")
local hostcampaign = require("../../tests/hostcampaign")
local landing = require("./landing")
local Vars: any = require("../../src/core/Vars")

return table.freeze({
	about = "Sector 27 of Serpulo, just landed",
	seed = 3,
	length = 3,
	-- Most buildings that can rest do so after some hundred ticks.
	warm = 60,
	ticks = 100,

	start = function(seed: number): any
		landing.open(PlanetDialog)
		Api.useFiles(hostcampaign.read)
		return hostcampaign.create({ seed = seed, campaign = { sector = landing.sector("serpulo-27") } })
	end,

	stop = function(world: any)
		world:close()
	end,

	standing = function(): number
		return Vars.state.rules.waveTeam:data().buildings.size
	end,

	act = function(_world: any, _tick: number) end,
})
