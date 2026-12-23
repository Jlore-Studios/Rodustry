--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's own files on a client, for HostFiles: each is asked of the server once, when the game first reads it as it
-- loads. That waits for the answer. A frame can't wait, since the next would begin in the middle of it, so once the game
-- has loaded it has the files it has.
--
--   local files = Files.new()
--   HostFiles.new(kept, files.resource)
--   ... load ...
--   files.close()     gets what is read later, and asks no more
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("GameFiles")) :: any

local Files = {}

export type Files = { resource: (path: string) -> buffer?, close: () -> () }

-- What the game reads long after it has loaded: the credits, what logic calls each thing, and what is in the place of a
-- picture that doesn't load.
local LATER = { "contributors", "logicids.dat", "sprites/block_colors.png", "sprites/error.png" }

function Files.new(): Files
	local remote = ReplicatedStorage:WaitForChild(GameFiles.REMOTE) :: RemoteFunction
	local known: { [string]: buffer } = {}
	local asked: { [string]: boolean } = {}
	local closed = false
	local function resource(path: string): buffer?
		if closed or asked[path] or not GameFiles.forClients(path) then
			return known[path]
		end
		local ok, answer = pcall(remote.InvokeServer, remote, path)
		if not ok then
			warn(`Rodustry: couldn't get {path}: {answer}`)
			return nil
		end
		asked[path] = true
		if type(answer) == "buffer" then
			known[path] = answer
		end
		return known[path]
	end
	return {
		resource = resource,
		close = function()
			for _, path in LATER do
				resource(path)
			end
			closed = true
		end,
	}
end

return Files
