--!strict
-- Rodustry: original file (GPL-3.0).
-- Whether the campaign that the server plays is this player's own (docs/API.md, "The campaign"). In upstream a campaign's
-- owner is always the one who hosts the game, so its screens show a client the campaign of another. Here the server hosts,
-- and its owner is a client too: those screens ask isGuest() where Java's ask net.client(), and what the owner decides in
-- them goes to the server (ask) and isn't done here.
--
-- src/view/OwnerCampaign.luau sets both, for as long as the player is on such a server.
local Vars: any = require("../Vars")

local OwnedCampaign = {}

-- An intent of the API's, but with the game's own objects in it: a Sector, a Building, an ItemSeq, a Schematic.
export type Intent = { type: string, [string]: any }

-- Asks the server for something that is the owner's to decide. Nil for whoever isn't one.
OwnedCampaign.ask = nil :: ((intent: Intent) -> ())?

-- The planets that this campaign has. Nil for all.
OwnedCampaign.planets = nil :: { [any]: boolean }?

-- Whether the player is in the game of someone else, whose campaign it is.
function OwnedCampaign.isGuest(): boolean
	return Vars.net:client() and OwnedCampaign.ask == nil
end

function OwnedCampaign.hasPlanet(planet: any): boolean
	local planets = OwnedCampaign.planets
	return planets == nil or planets[planet] == true
end

return OwnedCampaign
