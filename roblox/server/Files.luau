--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's own files on the server: read here, by the server's own game too, and handed to a client that asks for one it
-- has a use for. All the languages at once would be 8 MB for each player to wait for, and the campaign's maps are as many.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local java = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("java")
local FileSystem = require(java:WaitForChild("FileSystem")) :: any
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

-- What a client may ask for, and the answers that every client gets, made once.
local function answers(): { [string]: any }
	local out: { [string]: any } = {}
	local names = {}
	for _, folder in GameFiles.FOLDERS do
		out[folder] = {}
	end
	for _, path in GameFiles.list(ServerStorage:FindFirstChild("RodustryFiles")) do
		if GameFiles.forClients(path) then
			table.insert(names, path)
			for _, folder in GameFiles.FOLDERS do
				if string.sub(path, 1, #folder) == folder then
					out[folder][path] = Files.read(path)
				end
			end
		end
	end
	out[GameFiles.LIST] = buffer.fromstring(table.concat(names, "\n"))
	return out
end

-- From here on they are the game's files on the server.
function Files.use()
	FileSystem.current.resource = Files.read
end

-- And for clients too. clock gives the time in seconds.
function Files.serve(clock: () -> number)
	Files.use()
	local asks = RateLimit.new(Files.ASKS, 1)
	local made: { [string]: any }? = nil
	local function whole(path: string): any
		local all = made or answers()
		made = all
		return all[path]
	end
	local remote = Instance.new("RemoteFunction")
	remote.Name = GameFiles.REMOTE
	remote.OnServerInvoke = function(player: Player, path: unknown): any
		if type(path) ~= "string" then
			return nil
		end
		local shared_ = path == GameFiles.LIST or table.find(GameFiles.FOLDERS, path) ~= nil
		local locale = string.match(path, `^{GameFiles.START}(%w+_?%w*)$`)
		if not (shared_ or locale ~= nil or GameFiles.forClients(path)) or not asks:take(player, 1, clock()) then
			return nil
		end
		if shared_ then
			return whole(path)
		elseif locale == nil then
			return Files.read(path)
		end
		local out: { [string]: buffer } = {}
		for _, name in GameFiles.atStart(locale) do
			-- The list is made, and the rest are files.
			out[name] = if name == GameFiles.LIST then whole(name) else Files.read(name) :: buffer
		end
		return out
	end
	remote.Parent = ReplicatedStorage
	game:GetService("Players").PlayerRemoving:Connect(function(player: Player)
		asks:forget(player)
	end)
end

return Files
