--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's own files on a client, for HostFiles: each is asked of the server once, when the game first reads it, and
-- the game waits for the answer. A sector's map comes as the player lands there, in a frame, and HostApplication.step begins no
-- other until that one is done. What every start reads comes in one answer (GameFiles.START), and the game doesn't wait for a
-- way there and back for each.
--
--   local files = Files.new()
--   files.start("en_US")                             asks for the start's, and goes on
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
	-- Asks for what the start of a game in a language reads, and doesn't wait for it: resource and has do.
	start: (locale: string) -> (),
	-- Waits for a file, or for all of one of GameFiles.FOLDERS. Returns whether the server answered.
	fetch: (path: string) -> boolean,
	-- Whether resource gives it, or what is in that folder, without waiting.
	here: (path: string) -> boolean,
	-- All of the files of one of GameFiles.FOLDERS, by path.
	folder: (folder: string) -> { [string]: buffer },
}

function Files.new(): Files
	local remote = ReplicatedStorage:WaitForChild(GameFiles.REMOTE) :: RemoteFunction
	local known: { [string]: buffer } = {}
	-- What the server has answered, and what it is asked just now.
	local answered: { [string]: boolean } = {}
	local asking: { [string]: boolean } = {}
	-- What the start's answer has, until it is there.
	local coming: { [string]: boolean } = {}
	-- The names that there are, once the server has said them.
	local there: { [string]: boolean }? = nil

	local function keep(path: string, bytes: buffer)
		known[path] = bytes
		if path == GameFiles.LIST then
			local names = {}
			for _, name in string.split(buffer.tostring(bytes), "\n") do
				names[name] = true
			end
			there = names
		end
	end
	-- The server's answer is for good. One that doesn't come is asked for again the next time.
	local function fetch(path: string): boolean
		-- Two that want the same wait for one answer.
		while asking[path] or coming[path] do
			task.wait()
		end
		if answered[path] then
			return true
		end
		asking[path] = true
		local ok, answer = pcall(remote.InvokeServer, remote, path)
		asking[path] = nil
		if ok and answer == nil and string.sub(path, -1) == "/" then
			-- A folder has an answer, if only an empty one.
			ok, answer = false, "it isn't given now"
		end
		if not ok then
			warn(`Rodustry: couldn't get {path}: {answer}`)
			return false
		end
		answered[path] = true
		if type(answer) == "table" then
			for name, bytes in answer do
				keep(name, bytes)
			end
		elseif answer ~= nil then
			keep(path, answer)
		end
		return true
	end
	local function folderOf(path: string): string?
		for _, folder in GameFiles.FOLDERS do
			if string.sub(path, 1, #folder) == folder then
				return folder
			end
		end
		return nil
	end
	-- Whether the server needn't be asked for it.
	local function settled(path: string): boolean
		return known[path] ~= nil or answered[path] or (there ~= nil and not there[path] and path ~= GameFiles.LIST)
	end

	local function start(locale: string)
		local paths = GameFiles.atStart(locale)
		for _, path in paths do
			coming[path] = true
		end
		task.spawn(function()
			local path = GameFiles.START .. locale
			local ok, answer = pcall(remote.InvokeServer, remote, path)
			if ok and type(answer) == "table" then
				for name, bytes in answer do
					keep(name, bytes)
				end
				for _, name in paths do
					answered[name] = true
				end
			else
				-- Each is asked for as it is read.
				warn(`Rodustry: couldn't get {path}: {answer}`)
			end
			table.clear(coming)
		end)
	end
	local function resource(path: string): buffer?
		if not GameFiles.forClients(path) then
			return nil
		end
		while coming[path] do
			task.wait()
		end
		if settled(path) then
			-- The parts of the enemy's bases are two hundred, read in one go.
			Breaks.rest()
			return known[path]
		end
		fetch(folderOf(path) or path)
		return known[path]
	end
	return {
		start = start,
		fetch = fetch,
		here = function(path: string): boolean
			return if string.sub(path, -1) == "/" then answered[path] == true else settled(path)
		end,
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
			fetch(GameFiles.LIST)
			return there ~= nil and there[path] == true
		end,
	}
end

return Files
