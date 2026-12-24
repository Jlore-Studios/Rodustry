--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's files on Roblox, which gives a game no disk: they are in memory, and what the player should find again on
-- their next visit (settings, saves, maps, schematics) is handed out to be kept, and back in when they return.
--
--   local files = HostFiles.new(kept, resource)    kept: what the last visit left, bytes by name
--   files:use()                                    FileSystem.current and Core.files are these from now on
--   for _, change in files:changes() do ... end    what to keep since the last call: { name, bytes }, or no bytes for a
--                                                  file that is gone. Those are first.
--   files:count("schematics/")                     how many of the kept files are in a folder
--   files:restore(name, bytes)                     a file is as whoever keeps it has it, which is no change to hand out
--
-- A name is a path in the game's data directory, "settings.bin" or "saves/1.msav".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any
local FileSystem = require(core:WaitForChild("java"):WaitForChild("FileSystem")) :: any
local MockFiles = require(arc:WaitForChild("mock"):WaitForChild("MockFiles")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any

local HostFiles = {}
HostFiles.__index = HostFiles

-- Settings:setDataDirectory's.
HostFiles.DIRECTORY = "/data"

export type Change = { name: string, bytes: buffer? }

export type HostFiles = typeof(setmetatable(
	{} :: {
		system: any,
		-- Each kept file's bytes now, and as they were last handed out.
		now: { [string]: buffer },
		kept: { [string]: buffer },
		touched: { [string]: boolean },
	},
	HostFiles
))

-- What is made again when it's missing, or is about this visit alone.
local PASSING: { [string]: boolean } = {
	assetCache = true,
	cache = true,
	["last_log.txt"] = true,
	["launchid.dat"] = true,
	previews = true,
	screenshots = true,
	["settings_backup.bin"] = true,
	settings_backups = true,
	tmp = true,
}

-- The name a path is kept by, or nil.
local function nameOf(path: string): string?
	local prefix = HostFiles.DIRECTORY .. "/"
	if string.sub(path, 1, #prefix) ~= prefix then
		return nil
	end
	local name = string.sub(path, #prefix + 1)
	return if PASSING[string.match(name, "^[^/]+") :: string] then nil else name
end

local function mkdirs(system: any, path: string)
	local parent = string.match(path, "^(.*)/[^/]*$")
	if parent ~= nil and parent ~= "" and system.stat(parent) == nil then
		mkdirs(system, parent)
		system.mkdir(parent)
	end
end

-- resource gives the game's own files, "bundles/bundle.properties", or nil, and has says whether there is one.
function HostFiles.new(
	kept: { [string]: buffer }?,
	resource: ((path: string) -> buffer?)?,
	has: ((path: string) -> boolean)?
): HostFiles
	local memory = FileSystem.memory(Time.millis)
	local now: { [string]: buffer } = {}
	local touched: { [string]: boolean } = {}
	local function set(path: string, bytes: buffer?)
		local name = nameOf(path)
		if name ~= nil and now[name] ~= bytes then
			now[name] = bytes :: any
			touched[name] = true
		end
	end
	local system = table.clone(memory)
	system.resource = resource or memory.resource
	system.hasResource = has
	function system.write(path: string, bytes: buffer)
		memory.write(path, bytes)
		set(path, bytes)
	end
	function system.delete(path: string)
		memory.delete(path)
		set(path, nil)
	end
	function system.rename(from: string, to: string)
		-- What is moved, a file or all that is in a directory, goes from one name to another.
		local moved: { string } = {}
		local function find(path: string)
			if memory.stat(path) == "file" then
				table.insert(moved, string.sub(path, #from + 1))
				return
			end
			for _, name in memory.list(path) do
				find(`{path}/{name}`)
			end
		end
		find(from)
		memory.rename(from, to)
		for _, rest in moved do
			set(from .. rest, nil)
			set(to .. rest, memory.read(to .. rest))
		end
	end
	memory.mkdir(HostFiles.DIRECTORY)
	for name, bytes in kept or {} :: { [string]: buffer } do
		local path = `{HostFiles.DIRECTORY}/{name}`
		mkdirs(memory, path)
		memory.write(path, bytes)
		now[name] = bytes
	end
	return setmetatable({ system = system, now = now, kept = table.clone(now), touched = touched }, HostFiles)
end

-- Puts a file in the player's folder that the game would make itself, "previews/maze_v2.png": it isn't handed out.
function HostFiles.put(self: HostFiles, name: string, bytes: buffer)
	local path = `{HostFiles.DIRECTORY}/{name}`
	mkdirs(self.system, path)
	self.system.write(path, bytes)
end

function HostFiles.use(self: HostFiles)
	FileSystem.current = self.system
	Core.files = MockFiles.new()
end

local function equal(a: buffer?, b: buffer?): boolean
	if a == nil or b == nil then
		return a == b
	end
	return buffer.len(a) == buffer.len(b) and buffer.tostring(a) == buffer.tostring(b)
end

function HostFiles.changes(self: HostFiles): { Change }
	local out: { Change } = {}
	for name in self.touched do
		local bytes = self.now[name]
		if not equal(bytes, self.kept[name]) then
			table.insert(out, { name = name, bytes = bytes })
		end
		self.kept[name] = bytes
	end
	table.clear(self.touched)
	-- What is gone makes room for the rest.
	table.sort(out, function(a, b)
		if (a.bytes == nil) ~= (b.bytes == nil) then
			return a.bytes == nil
		end
		return a.name < b.name
	end)
	return out
end

-- Returns whether it is: one that has changed since the last changes() stays, for that is still on its way.
function HostFiles.restore(self: HostFiles, name: string, bytes: buffer?): boolean
	if self.touched[name] then
		return false
	end
	local path = `{HostFiles.DIRECTORY}/{name}`
	if bytes ~= nil then
		mkdirs(self.system, path)
		self.system.write(path, bytes)
	elseif self.system.stat(path) ~= nil then
		self.system.delete(path)
	end
	self.kept[name], self.touched[name] = bytes :: any, nil
	return true
end

function HostFiles.count(self: HostFiles, folder: string): number
	local count = 0
	for name in self.now do
		count += if string.sub(name, 1, #folder) == folder then 1 else 0
	end
	return count
end

return HostFiles
