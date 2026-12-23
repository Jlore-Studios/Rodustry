--!strict
-- Rodustry: original file (GPL-3.0).
-- Who may use the game's own admin tools: in the list of players, to kick, ban, trace and switch teams, and the button
-- that skips a wave. An attribute of ServerStorage says it, which is empty until the place's owner fills it in:
--
--   RodustryAdmins   their user ids, with commas between them. Not names: those can change hands.
--
-- A ban lasts as long as the server does. For one that lasts, there is Roblox's own (Players:BanAsync).
local Admins = {}

Admins.ADMINS = "RodustryAdmins"

function Admins.of(ids: unknown): (player: Player) -> boolean
	local known: { [number]: boolean } = {}
	for _, id in string.split(if ids == nil then "" else tostring(ids), ",") do
		local number = tonumber(id)
		if number ~= nil then
			known[number] = true
		elseif string.find(id, "%S") ~= nil then
			error(`Rodustry: {Admins.ADMINS} has user ids, and "{id}" isn't one`, 0)
		end
	end
	return function(player: Player): boolean
		return known[player.UserId] == true
	end
end

return Admins
