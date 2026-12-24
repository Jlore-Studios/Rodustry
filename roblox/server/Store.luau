--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the files that players keep are, between their visits. A Store is any table with these two functions; this one,
-- the default, is a Roblox data store.
--
-- One key holds all of a player's files, so that what is saved together is loaded together, and so that a player who asks
-- Roblox to be forgotten is by one key ("player_" and their user id).
--
-- A player who goes from one server to the next can be in the second before the first has saved. So a server that loads
-- a player's files holds them until it lets go: the next one waits for that, for a while, and then takes them. From
-- then on what the first one saves is refused, since the player's files are the second one's.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local Base64Coder = require(arc:WaitForChild("util"):WaitForChild("serialization"):WaitForChild("Base64Coder")) :: any

local Store = {}
Store.__index = Store

export type Files = { [string]: buffer }

-- Both yield, and error when it can't be done now.
export type Interface = {
	-- A player's files, none for one who has none. This server holds them from now on.
	load: (self: any, userId: number) -> Files,
	-- Saves all of a player's files, and lets go of them if they leave. Returns false if another server holds them.
	save: (self: any, userId: number, files: Files, leaving: boolean) -> boolean,
}

-- What is kept under a player's key.
type Saved = {
	version: number,
	-- The server that holds the files, or nil.
	holder: string?,
	-- Each file's bytes in base 64: a data store keeps text.
	files: { [string]: string },
}

Store.NAME = "RodustryFiles"
-- How often a server looks whether another has let go, and how many seconds apart.
Store.TRIES, Store.WAIT = 6, 2
-- How often Roblox may fail to answer before the files can't be loaded. A request fails now and then.
Store.FAILS = 3

export type Store = typeof(setmetatable(
	{} :: {
		data: any,
		server: string,
		wait: (seconds: number) -> (),
		-- The text of each buffer that was saved, while someone still has it: most files are the same the next time.
		texts: { [buffer]: string },
	},
	Store
))

-- server is this server's own name, one that no other has: game.JobId.
function Store.new(server: string, wait: (seconds: number) -> (), name: string?): Store
	-- A place that was never published has no data stores, and says so here already. It plays all the same: each load and
	-- save fails with what Roblox said, and players are told that nothing is kept.
	local ok, data: any = pcall(function(): any
		return DataStoreService:GetDataStore(name or Store.NAME)
	end)
	if not ok then
		local problem = tostring(data)
		data = {
			UpdateAsync = function(): never
				error(problem, 0)
			end,
		}
	end
	return setmetatable({
		data = data,
		server = server,
		wait = wait,
		texts = setmetatable({}, { __mode = "k" }) :: any,
	}, Store)
end

local function keyOf(userId: number): string
	return `player_{userId}`
end

-- How many characters a file takes there, its name and JSON's marks included.
function Store.sizeOf(name: string, bytes: buffer): number
	-- A character of a name can take six ("\\u0001").
	return 6 * #name + 4 * math.ceil(buffer.len(bytes) / 3) + 6
end

-- Whose data this is, for Roblox's own tools. Studio's test players have ids below 0.
local function ownersOf(userId: number): { number }
	return if userId > 0 then { userId } else {}
end

local function check(saved: Saved?): Saved
	local found = saved or { version = 1, files = {} }
	if found.version ~= 1 then
		-- A newer place's. To write over it would lose it.
		error(`Store: files of version {found.version}`, 0)
	end
	return found
end

-- Whether what failed with this may go well the next time: not in a place that was never published, nor in Studio without
-- access to the data stores.
function Store.mayPass(problem: string): boolean
	return string.find(problem, "publish", 1, true) == nil and string.find(problem, "[Ss]tudio") == nil
end

function Store.load(self: Store, userId: number): Files
	local fails = 0
	for try = 1, Store.TRIES do
		local problem: string? = nil
		local answered, saved: any = pcall(function(): Saved?
			return self.data:UpdateAsync(keyOf(userId), function(old: Saved?): (Saved?, { number }?)
				problem = nil
				local ok, found: any = pcall(check, old)
				if not ok then
					problem = found
					return nil
				elseif found.holder ~= nil and found.holder ~= self.server and try < Store.TRIES then
					-- Unchanged, and tried again.
					return nil
				end
				return { version = 1, holder = self.server, files = found.files }, ownersOf(userId)
			end)
		end)
		if not answered then
			fails += 1
			if fails == Store.FAILS or try == Store.TRIES or not Store.mayPass(tostring(saved)) then
				error(saved, 0)
			end
		elseif problem ~= nil then
			error(problem, 0)
		elseif saved ~= nil and saved.holder == self.server then
			local files: Files = {}
			for name, text in saved.files do
				files[name] = Base64Coder.decode(text)
			end
			return files
		end
		self.wait(Store.WAIT)
	end
	return error("Store: another server holds the files", 0)
end

function Store.save(self: Store, userId: number, files: Files, leaving: boolean): boolean
	local texts: { [string]: string } = {}
	for name, bytes in files do
		local text = self.texts[bytes] or Base64Coder.encode(bytes)
		self.texts[bytes] = text
		texts[name] = text
	end
	local ours = false
	self.data:UpdateAsync(keyOf(userId), function(old: Saved?): (Saved?, { number }?)
		ours = old ~= nil and old.version == 1 and old.holder == self.server
		if not ours then
			return nil
		end
		return { version = 1, holder = if leaving then nil else self.server, files = texts }, ownersOf(userId)
	end)
	return ours
end

return Store
