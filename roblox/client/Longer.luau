--!strict
-- Rodustry: original file (GPL-3.0).
-- How much time one frame of a slow client's game may hold. Upstream's client gives one four ticks at most (Vars.maxDeltaClient), and a late
-- phone's come further apart than that: the rest of the time is lost to it. Its clock falls behind the server's, to a half in a large fight, so all
-- that moves is slow, and jumps where the server puts it right. A frame costs hardly more if more time went by in it. So in a server's game one
-- may hold all that went by, up to LONGEST, as soon as they come so far apart that some of it would be lost.
--
-- What moves glides on between them (Stage.between), and the player's own unit and the belts are worked out in short parts all the same
-- (src/view/LongFrames). The frames come as often as before, so a press is heard as soon.
--
-- A world of one's own, which nobody puts right, has none of it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pace = require("./Pace")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Vars = require(core:WaitForChild("Vars")) :: any

local Longer = {}

-- In seconds.
Longer.LONGEST = 16 / 60

-- How far apart the game's frames have to be for it, in seconds, and how far for it to stay. They aren't all alike: some time is lost well before
-- they are as far apart as Pace.LONGEST on average.
local FROM, STILL = 0.045, 0.035

local longer = false

function Longer.reset()
	longer = false
end

-- apart: how far apart the game's frames are of late (Pace).
function Longer.frame(apart: number)
	longer = Vars.net ~= nil and Vars.net:client() and apart > (if longer then STILL else FROM)
end

-- Pace's longest.
function Longer.longest(): number
	return if longer then Longer.LONGEST else Pace.LONGEST
end

return Longer
