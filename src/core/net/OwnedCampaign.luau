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

-- Whether a launch from this sector can take this item along. The server asks it, and so does the owner's screen, which
-- offers nothing that the server would refuse.
function OwnedCampaign.takesItem(from: any, item: any): boolean
	return item:isUnlocked() and item:isOnPlanet(from.planet)
end

-- Why a sector whose best core is this one can't launch this schematic, or nil if it can. A server's Schematics are its
-- campaign's.
function OwnedCampaign.loadoutProblem(schematics: any, schem: any, core: any, from: any): string?
	local BuildVisibility = (require :: any)("../world/meta/BuildVisibility")
	local CoreBlock = (require :: any)("../world/blocks/storage/CoreBlock")
	local cores = schem.tiles:count(function(tile: any): boolean
		return CoreBlock.instanceOf(tile.block)
	end)
	if cores ~= 1 then
		return "a loadout has one core"
	end
	local block, planet = schem:findCore(), from.planet
	if block.size > core.size then
		return `{from:name()} can launch a {core.name} at most`
	end
	local side = schematics:getMaxLaunchSize(block)
	if schem.width > side or schem.height > side then
		return `a loadout with a {block.name} is up to {side} tiles a side`
	end
	for _, tile in schem.tiles do
		local one = tile.block
		if one.buildVisibility == BuildVisibility.sandboxOnly or not one:isUnlocked() then
			return `{one.name} isn't researched`
		elseif not one:supportsEnv(planet.defaultEnv) or not one:isOnPlanet(planet) then
			return `{one.name} can't be built on {planet.name}`
		end
	end
	return nil
end

return OwnedCampaign
