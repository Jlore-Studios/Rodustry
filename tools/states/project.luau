--!strict
-- Rodustry: original file (GPL-3.0).
-- The Rojo project of the place that plays the states, from the demo's (demo.project.json), so that it has whatever that has. It is written into
-- build/. folder: of the checkout whose src and roblox it has, from this one's root, or nil for its own.
type Node = { [string]: any }

return function(demo: any, folder: string?, label: string): any
	local function moved(path: string): string
		local code = string.match(path, "^src") ~= nil or string.match(path, "^roblox/") ~= nil
		return if code and folder ~= nil then `../{folder}/{path}` else `../{path}`
	end
	local function copy(node: Node): Node
		local out: Node = {}
		for key, value in node do
			if key == "$path" then
				out[key] = if type(value) == "table" then { optional = moved(value.optional) } else moved(value)
			elseif type(value) == "table" and string.sub(key, 1, 1) ~= "$" then
				out[key] = copy(value)
			else
				out[key] = value
			end
		end
		return out
	end
	local tree = copy(demo.tree)
	tree.ReplicatedStorage.RodustryStates = {
		["$className"] = "Folder",
		States = { ["$path"] = "../tools/states/States.luau" },
		Results = { ["$path"] = "../tools/states/Results.luau" },
		pulse = { ["$path"] = "../bench/pulse.luau" },
		Scene = { ["$className"] = "RemoteFunction" },
	}
	-- They begin when Run.client says so: the place without them is a state too. A place's file has Disabled, and Rojo leaves out Enabled without a word.
	for _, script in { tree.ReplicatedFirst.RodustryFirst, tree.StarterPlayer.StarterPlayerScripts.RodustryClient } do
		script["$properties"] = { Disabled = true }
	end
	tree.ServerScriptService.RodustryScenes = { ["$path"] = "../tools/states/Scenes.luau" }
	tree.ServerScriptService.RodustryDemo = { ["$path"] = "../tools/states/Place.server.luau" }
	tree.StarterPlayer.StarterPlayerScripts.RodustryStatesRun = { ["$path"] = "../tools/states/Run.client.luau" }
	tree.Workspace["$attributes"] = {
		StatesRun = 1,
		StatesOnly = "",
		StatesRounds = 5,
		StatesSeconds = 4,
		StatesCosts = 4,
		StatesBurn = 20,
		StatesFlag = "",
		StatesLabel = label,
	}
	return { name = "RodustryStates", globIgnorePaths = demo.globIgnorePaths, tree = tree }
end
