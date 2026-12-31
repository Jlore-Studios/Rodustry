--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client's start needs of the server whatever the player does: the files they keep, which the server may have to get from the store,
-- and upstream's that the interface and the content are made of. It is asked for in the client's first lines, so that it is on its way while
-- the modules load. So this needs none of the game's.
--
--   local asking = Asking.begin()     asks, as soon as the server is there. Waits for nothing
--   asking.files()                    waits: the Files that all others are asked of too
--   asking.kept()                     waits: what Kept.get gives
local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breaks = require("./Breaks")
local Files = require("./Files")
local First = require("./audio/First")
local Kept = require("./Kept")

local shared_ = ReplicatedStorage:WaitForChild("RodustryShared")
local GameFiles = require(shared_:WaitForChild("GameFiles")) :: any
local Marks = require(shared_:WaitForChild("Marks")) :: any
local KeptFiles = require(shared_:WaitForChild("KeptFiles")) :: any

local Asking = {}

export type Asking = {
	files: () -> Files.Files,
	kept: () -> ...any,
}

-- What the start reads of the server's files, to be asked for at once (Files.ahead). One after another each would wait for a way to the
-- server and back.
local function first(): { string }
	local parts = string.split(LocalizationService.RobloxLocaleId, "-")
	local out = {
		GameFiles.LIST,
		"locales",
		"sprites/error.png",
		"sprites/block_colors.png",
		"bundles/global.properties",
		"bundles/bundle.properties",
		`bundles/bundle_{parts[1]}.properties`,
	}
	if parts[2] ~= nil then
		table.insert(out, `bundles/bundle_{parts[1]}_{string.upper(parts[2])}.properties`)
	end
	return out
end

-- A value that comes, and a function that waits for it.
local function promised(): ((...any) -> (), () -> ...any)
	local value: any = nil
	local waiting: { thread } = {}
	return function(...: any)
		value = table.pack(...)
		for _, thread in waiting do
			task.spawn(thread)
		end
	end, function(): ...any
		if value == nil then
			table.insert(waiting, coroutine.running())
			Marks.away("server")
			coroutine.yield()
			Marks.back()
			-- A frame has begun since.
			Breaks.begin()
		end
		return table.unpack(value, 1, value.n)
	end
end

function Asking.begin(): Asking
	local hasFiles, files = promised()
	local hasKept, kept = promised()
	task.spawn(function()
		-- What the server makes last. Roblox warns of a wait for it without an end, and a world can take long.
		while ReplicatedStorage:FindFirstChild(KeptFiles.GET) == nil do
			task.wait()
		end
		local made = Files.new()
		made.ahead(first())
		hasFiles(made)
		local got: any = table.pack(Kept.get())
		First.told(got[1])
		hasKept(table.unpack(got, 1, got.n))
	end)
	return { files = files, kept = kept }
end

return Asking
