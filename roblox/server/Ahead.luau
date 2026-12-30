--!strict
-- Rodustry: original file (GPL-3.0).
-- Loads the server's modules piece by piece, for a place whose own scripts have players to answer meanwhile, a lobby say: requiring
-- roblox/server loads all of them within one frame, which is a second (docs/API.md, "A world behind a menu").
--
--   Ahead.load()     yields until they are loaded: some fifty frames. Then require roblox/server
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = require("./Modules")
local Pauses = require("./Pauses")
local Shared = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Ahead")) :: any

local Ahead = {}

function Ahead.load()
	local rest = Pauses.new(Pauses.BESIDE)
	Shared.load(Modules, { ["roblox/server/"] = script.Parent }, rest)
	-- What comes next, roblox/server itself and its start, counts its own time from its beginning.
	rest(true)
end

return Ahead
