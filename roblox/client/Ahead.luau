--!strict
-- Rodustry: original file (GPL-3.0).
-- Loads the game's modules one after another, so that a frame can go by between two of them. The entry script and the game would load the same
-- ones in the same order: a module's require first loads all that it needs, so the first one of a script loads hundreds within one frame,
-- half a second on a slow computer. What is loaded already is there at once when the script comes to it.
--
--   Ahead.load(Modules, rest)     rest() after each module: Breaks.rest
--
-- The list is what tools/arrive/modules.luau writes (Modules). One that is no longer there is left out, and one that isn't listed is loaded by
-- whoever needs it, so an old list only makes some frames longer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ahead = {}

-- Where the repository's folders are in a place (demo.project.json).
local function roots(): { [string]: any }
	return {
		["src/"] = ReplicatedStorage:WaitForChild("Rodustry"),
		["roblox/shared/"] = ReplicatedStorage:WaitForChild("RodustryShared"),
		["roblox/client/"] = script.Parent,
	}
end

function Ahead.load(list: string, rest: () -> ())
	local from = roots()
	for path in string.gmatch(list, "%S+") do
		for root, folder in from do
			if string.sub(path, 1, #root) ~= root then
				continue
			end
			local at: any = folder
			for name in string.gmatch(string.sub(path, #root + 1), "[^/]+") do
				at = if at ~= nil then at:FindFirstChild(name) else nil
			end
			if at ~= nil then
				(require :: any)(at)
				rest()
			end
		end
	end
end

return Ahead
