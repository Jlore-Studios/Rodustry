--!strict
-- Rodustry: original file (GPL-3.0).
-- When a server's long work lets everything else have its turn. Roblox stops for good a script that runs for ten seconds or so, and nothing
-- else on the server runs meanwhile, not even what the players send.
--
--   local rest = Pauses.new(Pauses.SECONDS)     begins a piece of work, in this thread
--   rest()        where it can wait: does so for one of Roblox's frames, if it has gone on for so many seconds
--   rest(true)    the same before something long that has no place to rest: once a quarter of that time is over
--   Pauses.new(seconds, waits)     waits() is called before it does
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any

local Pauses = {}

-- While others may play in a world of this server.
Pauses.SECONDS = 0.1
-- While a world begins that is only looked at (start's `backdrop`): the place's own scripts have players to answer meanwhile. With the longest
-- piece between two places to rest it is a frame of some 25 ms. The client's is Breaks.LOADING.
Pauses.BESIDE = 0.015

function Pauses.new(seconds: number, waits: (() -> ())?): (long: boolean?) -> ()
	local since, thread = os.clock(), coroutine.running()
	return function(long: boolean?)
		local most = if long then seconds / 4 else seconds
		-- The core has threads of its own (ControlPathfinder), which it goes on with itself.
		if os.clock() - since >= most and coroutine.running() == thread and coroutine.isyieldable() then
			if waits ~= nil then
				waits()
			end
			Marks.away("frames")
			task.wait()
			Marks.back()
			since = os.clock()
		end
	end
end

return Pauses
