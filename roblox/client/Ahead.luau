--!strict
-- Rodustry: original file (GPL-3.0).
-- Loads the client's modules one after another, so that a frame can go by between two of them (roblox/shared/Ahead).
--
--   Ahead.load(Modules, rest)     rest() after each module: Breaks.rest
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Ahead")) :: any

local Ahead = {}

function Ahead.load(list: string, rest: () -> ())
	Shared.load(list, { ["roblox/client/"] = script.Parent }, rest)
end

return Ahead
