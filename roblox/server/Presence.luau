--!strict
-- Rodustry: original file (GPL-3.0).
-- Whether a player sees the game yet. With an advertisement before it their client can run, and ask to enter, long before: until
-- it has ended, Player.Presence is Loading.
--
--   Presence.ready(player, run)     runs once they see it: at once, if they do
--
-- Roblox says Connected by itself of a device that can't tell, and after a few minutes of one that never does. Where a player has no
-- Presence, as in an older Studio, nobody is held back.
local Presence = {}

local function sees(player: any): boolean
	local ok, presence = pcall(function(): any
		return player.Presence
	end)
	return not ok or presence == nil or presence.Name ~= "Loading"
end

function Presence.ready(player: Player, run: () -> ())
	if sees(player) then
		run()
		return
	end
	local connection: RBXScriptConnection? = nil
	connection = (player :: any):GetPropertyChangedSignal("Presence"):Connect(function()
		if connection ~= nil and sees(player) then
			connection:Disconnect()
			connection = nil
			run()
		end
	end)
end

return table.freeze(Presence)
