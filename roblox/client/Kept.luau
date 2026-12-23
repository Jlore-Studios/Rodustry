--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of the files that a player keeps (roblox/server/Kept).
--
--   local kept, saving, none = Kept.get()       yields: the files of the last visit, for HostFiles.new(kept, resource)
--   app.keep = Kept.keep                        what the player changed since
--
-- saving is false when the server couldn't load them: the player has none this time, and what they change is lost when
-- they leave, so they should be told. none is true when this place keeps nobody's files, which is no fault to tell of.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KeptFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("KeptFiles")) :: any

local Kept = {}

function Kept.get(): ({ [string]: buffer }, boolean, boolean)
	local remote = ReplicatedStorage:WaitForChild(KeptFiles.GET) :: RemoteFunction
	local chunks: { buffer } = {}
	local count, saving, none = 1, false, false
	while #chunks < count do
		local ok, chunk, all, held, nobodys = pcall(function(): ...any
			return remote:InvokeServer(#chunks + 1)
		end)
		if not ok or chunk == nil then
			return {}, false, false
		end
		table.insert(chunks, chunk :: any)
		count, saving, none = all :: any, held :: any, nobodys == true
	end
	return KeptFiles.unpack(chunks), saving, none
end

function Kept.keep(changes: { { name: string, bytes: buffer? } })
	local remote = ReplicatedStorage:WaitForChild(KeptFiles.KEEP) :: RemoteEvent
	for _, chunk in KeptFiles.packChanges(changes) do
		remote:FireServer(chunk)
	end
end

return Kept
