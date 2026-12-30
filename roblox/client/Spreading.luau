--!strict
-- Rodustry: original file (GPL-3.0).
-- How much of one of the game's frames goes to what the renderer can do by and by (src/core/graphics/Spread): the darkness of a map whose
-- area grew, and the fog over a map that somebody comes to see. All who have something share it, and each does at least one step, which is
-- a small part of a millisecond.
--
--   Spreading.install(frame)   frame() is a number that is another one in each of the game's frames
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spread = require(
	ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("graphics"):WaitForChild("Spread")
) :: any

local Spreading = {}

-- In seconds. math.huge does all of it in the frame that asks for it, to compare.
Spreading.SECONDS = 0.002

function Spreading.install(frame: () -> number)
	local last, spent = -1, 0
	Spread.run = function(step: () -> boolean): boolean
		local now = frame()
		if now ~= last then
			last, spent = now, 0
		end
		while true do
			local began = os.clock()
			local more = step()
			spent += os.clock() - began
			if not more or spent >= Spreading.SECONDS then
				return more
			end
		end
	end
end

return Spreading
