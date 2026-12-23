--!strict
-- Rodustry: original file (GPL-3.0).
-- The events of Rodustry's own modes (Hex PvP, Tower Defense), fired through arc/Events as upstream's are. Each class is
-- a table that is its instances' metatable, and new(...) sets the fields it names, in order, and freezes the event.
local ModeEvents: { [string]: any } = {}

local function event(...: string): any
	local fields = { ... }
	local class: any = {}
	class.__index = class
	function class.new(...: any): any
		local made = {}
		for i, field in fields do
			made[field] = (select(i, ...))
		end
		return table.freeze(setmetatable(made, class))
	end
	return class
end

-- A round began. mode is the mode's name, seed what its map and its draws come from.
ModeEvents.RoundStartEvent = event("mode", "seed")
-- A round is over. reason says why: "timer", "lastPlayer", "empty" (Hex PvP). elapsed is its length in ticks, and
-- placements its players' places, best first (HexPvp.Placement).
ModeEvents.RoundEndEvent = event("mode", "reason", "elapsed", "placements")
-- A hex went from one team to another. hex is its index, from 0. Either team can be the neutral one.
ModeEvents.HexCaptureEvent = event("hex", "from", "to")
-- A player is out of the round, for having lost every hex or for leaving. hexes is how many they held on leaving.
ModeEvents.PlayerEliminatedEvent = event("player", "team", "hexes")

return table.freeze(ModeEvents)
