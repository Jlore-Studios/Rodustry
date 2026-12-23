--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's own files on a client, for HostFiles: each is asked of the server once, when the game first reads it, and
-- the game waits for the answer. Most are read as it loads. A sector's map comes as the player lands there, in a frame,
-- and HostApplication.step begins no other until that one is done.
--
--   local files = Files.new()
--   HostFiles.new(kept, files.resource, files.has)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breaks = require("./Breaks")
local Pictures = require("./Pictures")

local GameFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("GameFiles")) :: any

local Files = {}

export type Files = {
	resource: (path: string) -> buffer?,
	-- Whether the game has it. One of Pictures is there, though it doesn't come: it is shown by its name (Textures).
	has: (path: string) -> boolean,
	-- All of the files of one of GameFiles.FOLDERS, by path.
	folder: (folder: string) -> { [string]: buffer },
}

function Files.new(): Files
	local remote = ReplicatedStorage:WaitForChild(GameFiles.REMOTE) :: RemoteFunction
	local known: { [string]: buffer } = {}
	local asked: { [string]: boolean } = {}
	-- The server's answer, or nil, now and for good. One that doesn't come is asked for again the next time.
	local function ask(path: string): any
		if asked[path] then
			return nil
		end
		local ok, answer = pcall(remote.InvokeServer, remote, path)
		if not ok then
			warn(`Rodustry: couldn't get {path}: {answer}`)
			return nil
		end
		asked[path] = true
		return answer
	end
	local function resource(path: string): buffer?
		if known[path] ~= nil or not GameFiles.forClients(path) then
			-- The parts of the enemy's bases are two hundred, read in one go.
			Breaks.rest()
			return known[path]
		end
		for _, folder in GameFiles.FOLDERS do
			if string.sub(path, 1, #folder) == folder then
				for name, bytes in ask(folder) or {} do
					known[name] = bytes
				end
				return known[path]
			end
		end
		known[path] = ask(path)
		return known[path]
	end
	local there: { [string]: boolean } = {}
	return {
		folder = function(folder: string): { [string]: buffer }
			return ask(folder) or {}
		end,
		resource = resource,
		has = function(path: string): boolean
			if not GameFiles.forClients(path) then
				return Pictures[path] ~= nil
			end
			local list = ask(GameFiles.LIST)
			if list ~= nil then
				for _, name in string.split(buffer.tostring(list), "\n") do
					there[name] = true
				end
			end
			return there[path] == true
		end,
	}
end

return Files
