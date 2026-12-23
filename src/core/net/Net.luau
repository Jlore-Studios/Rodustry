--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/Net.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whether a game is hosted or joined; no connections.

-- The network module's state: none (a local game), hosting (server) or joined (client). The simulation asks it on every
-- path that differs between them.
--
-- Partial (port/status.json): the connections, packets and streams are transport, which Roblox's remotes replace
-- (docs/PLAN.md, M2 and M16). host() and connect(), which set the state, come with whatever replaces them, so for now
-- it is always inactive, a local game's.
local Net = {}
Net.__index = Net

export type Net = typeof(setmetatable(
	{} :: {
		serverField: boolean,
		activeField: boolean,
	},
	Net
))

function Net.new(): Net
	return setmetatable({ serverField = false, activeField = false }, Net)
end

-- Whether the net is active, e.g. whether this is a multiplayer game.
function Net.active(self: Net): boolean
	return self.activeField
end

-- Whether this is a server or not.
function Net.server(self: Net): boolean
	return self.serverField and self.activeField
end

-- Whether this is a client or not.
function Net.client(self: Net): boolean
	return not self.serverField and self.activeField
end

return Net
