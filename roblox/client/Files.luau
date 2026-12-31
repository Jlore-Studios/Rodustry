--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's own files on a client, for HostFiles: each is asked of the server once, when the game first reads it, and
-- the game waits for the answer. Most are read as it loads. A sector's map comes as the player lands there, in a frame,
-- and HostApplication.step begins no other until that one is done.
--
--   local files = Files.new()
--   HostFiles.new(kept, files.resource, files.has)
--   files.fetch(path)      waits for one, or for all of a folder's
--   files.ahead(paths)     asks for them all at once, without a wait: whoever reads one later has it, or waits for what is left of its way
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breaks = require("./Breaks")
local Pictures = require("./Pictures")

local GameFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("GameFiles")) :: any
local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any

local Files = {}

export type Files = {
	resource: (path: string) -> buffer?,
	-- Whether the game has it. One of Pictures is there, though it doesn't come: it is shown by its name (Textures).
	has: (path: string) -> boolean,
	-- Waits for a file, or for all of one of GameFiles.FOLDERS. Returns whether the server answered.
	fetch: (path: string) -> boolean,
	-- All of the files of one of GameFiles.FOLDERS, by path.
	folder: (folder: string) -> { [string]: buffer },
	ahead: (paths: { string }) -> (),
}

-- One that is on its way, or came and wasn't read yet.
type Ask = { done: boolean, ok: boolean, answer: any, waiting: { thread } }

function Files.new(): Files
	local remote = ReplicatedStorage:WaitForChild(GameFiles.REMOTE) :: RemoteFunction
	local known: { [string]: buffer } = {}
	local asked: { [string]: boolean } = {}
	local asks: { [string]: Ask } = {}
	local function begin(path: string): Ask
		local one: Ask = { done = false, ok = false, answer = nil, waiting = {} }
		asks[path] = one
		task.spawn(function()
			one.ok, one.answer = pcall(remote.InvokeServer, remote, path)
			one.done = true
			for _, thread in one.waiting do
				task.spawn(thread)
			end
		end)
		return one
	end
	-- The server's answer, or nil, now and for good. One that doesn't come is asked for again the next time.
	local function ask(path: string): any
		if asked[path] then
			return nil
		end
		local one = asks[path] or begin(path)
		while not one.done do
			table.insert(one.waiting, coroutine.running())
			Marks.away("server")
			coroutine.yield()
			Marks.back()
		end
		if asks[path] ~= one then
			-- Somebody else who waited for it had it first, and has put it where the others look.
			return nil
		end
		asks[path] = nil
		-- A folder has an answer, if only an empty one: without any, the player has asked for too much at once (Files.ASKS).
		if not one.ok or (one.answer == nil and string.sub(path, -1) == "/") then
			warn(`Rodustry: couldn't get {path}: {one.answer}`)
			return nil
		end
		asked[path] = true
		return one.answer
	end
	local function fetch(path: string): boolean
		local answer = ask(path)
		if type(answer) == "table" then
			for name, bytes in answer do
				known[name] = bytes
			end
		elseif answer ~= nil then
			known[path] = answer
		end
		return asked[path] == true
	end
	local function resource(path: string): buffer?
		if known[path] ~= nil or not GameFiles.forClients(path) then
			-- The parts of the enemy's bases are two hundred, read in one go.
			Breaks.rest()
			return known[path]
		end
		for _, folder in GameFiles.FOLDERS do
			if string.sub(path, 1, #folder) == folder then
				fetch(folder)
				return known[path]
			end
		end
		fetch(path)
		return known[path]
	end
	local there: { [string]: boolean } = {}
	return {
		ahead = function(paths: { string })
			for _, path in paths do
				if not asked[path] and asks[path] == nil then
					begin(path)
				end
			end
		end,
		fetch = fetch,
		folder = function(folder: string): { [string]: buffer }
			fetch(folder)
			local out = {}
			for path, bytes in known do
				if string.sub(path, 1, #folder) == folder then
					out[path] = bytes
				end
			end
			return out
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
