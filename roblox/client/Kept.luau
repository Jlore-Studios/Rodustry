--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of the files that a player keeps (roblox/server/Kept).
--
--   local kept, saving, none, most = Kept.get()   yields: the files of the last visit, for HostFiles.new(kept, resource)
--   app.keep = Kept.keep                          what the player changed since
--   Kept.more(1)                                  yields: how many schematics they may keep now, who want one more
--
-- saving is false when the server couldn't load them: the player has none this time, and what they change is lost when
-- they leave, so they should be told. none is true when this place keeps nobody's files, which is no fault to tell of.
-- most is how many schematics they may keep: nil if the place sets no limit, false if it has yet to say.
-- A fifth, where the place has the schematics in a store of its own, is whether they were loaded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KeptFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("KeptFiles")) :: any

local Kept = {}

function Kept.get(): ({ [string]: buffer }, boolean, boolean, number | false | nil, ...boolean)
	local remote = ReplicatedStorage:WaitForChild(KeptFiles.GET) :: RemoteFunction
	local chunks: { buffer } = {}
	local count, saving, none, most = 1, false, false, nil :: any
	local own: boolean? = nil
	while #chunks < count do
		local ok, chunk, all, held, nobodys, may, listed = pcall(function(): ...any
			return remote:InvokeServer(#chunks + 1)
		end)
		if not ok or chunk == nil then
			return {}, false, false, nil
		end
		table.insert(chunks, chunk :: any)
		count, saving, none = all :: any, held :: any, nobodys == true
		most, own = may :: any, listed :: any
	end
	if own ~= nil then
		return KeptFiles.unpack(chunks), saving, none, most, own
	end
	return KeptFiles.unpack(chunks), saving, none, most
end

function Kept.more(adds: number): number | false | nil
	local remote = ReplicatedStorage:WaitForChild(KeptFiles.GET) :: RemoteFunction
	return remote:InvokeServer(KeptFiles.MORE, adds)
end

function Kept.keep(changes: { { name: string, bytes: buffer? } })
	local remote = ReplicatedStorage:WaitForChild(KeptFiles.KEEP) :: RemoteEvent
	for _, chunk in KeptFiles.packChanges(changes) do
		remote:FireServer(chunk)
	end
end

return Kept
