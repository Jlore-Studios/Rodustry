--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's own files on the server: read here, and handed to a client that asks for one it has a use for. All the
-- languages at once would be 8 MB for each player to wait for.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local GameFiles = require(shared:WaitForChild("GameFiles")) :: any
local RateLimit = require(shared:WaitForChild("RateLimit")) :: any

local Files = {}

-- What a player may ask for: a burst of so many, and one more each second.
Files.ASKS = 20

-- FileSystem's resource: a file's bytes, or nil.
function Files.read(path: string): buffer?
	return GameFiles.read(ServerStorage:FindFirstChild("RodustryFiles"), path)
end

-- clock gives the time in seconds.
function Files.serve(clock: () -> number)
	local asks = RateLimit.new(Files.ASKS, 1)
	local remote = Instance.new("RemoteFunction")
	remote.Name = GameFiles.REMOTE
	remote.OnServerInvoke = function(player: Player, path: unknown): buffer?
		if type(path) ~= "string" or not GameFiles.forClients(path) or not asks:take(player, 1, clock()) then
			return nil
		end
		return Files.read(path)
	end
	remote.Parent = ReplicatedStorage
	game:GetService("Players").PlayerRemoving:Connect(function(player: Player)
		asks:forget(player)
	end)
end

return Files
