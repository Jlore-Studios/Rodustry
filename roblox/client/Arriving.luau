--!strict
-- Rodustry: original file (GPL-3.0).
-- Takes away what the player saw as they came (roblox/first), once there is something else to see.
local Arriving = {}

-- What the script marks its screen with.
Arriving.ATTRIBUTE = "RodustryArriving"

function Arriving.done(playerGui: Instance)
	for _, gui in playerGui:GetChildren() do
		if gui:GetAttribute(Arriving.ATTRIBUTE) ~= nil then
			gui:Destroy()
		end
	end
end

return Arriving
