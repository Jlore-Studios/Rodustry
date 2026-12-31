--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's modules load one after another with a frame between (roblox/client/Ahead), in the order in which their requires would have
-- them (Modules), and the interface rests between its dialogs. A server's that begins while others play do so too (roblox/server/Ahead).
local fs = require("@lune/fs")

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local host = require("./host")
local hosted = require("./hosted")
local keep = require("../keep")
local messaging = require("./messaging")
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

local ROUNDS = { mode = "survival", maps = "ridges", seed = 3 }
-- By side, the file whose requires begin it.
local ENTRY = { client = "roblox/client/init.client.luau", server = "roblox/server/init.luau" }

local function fileOf(name: string): string?
	for _, file in { `{name}.luau`, `{name}/init.luau` } do
		if fs.isFile(file) then
			return file
		end
	end
	return nil
end

-- What a file requires by a string as it loads: those lines aren't indented.
local function needs(file: string): { string }
	local out = {}
	local folder = string.match(file, "^(.*)/") :: string
	local above = if string.find(file, "/init[%.%a]*$") ~= nil then string.match(folder, "^(.*)/") :: string else folder
	for line in string.gmatch(fs.readFile(file), "[^\n]+") do
		local path = string.match(line, '^local [%w_]+[^=]*= %(?require[^"%(]*%("([^"]+)"%)')
		if path == nil then
			continue
		end
		local parts = string.split(
			if string.sub(path, 1, 6) == "@self/" then `{folder}/{string.sub(path, 7)}` else `{above}/{path}`,
			"/"
		)
		local tidy = {}
		for _, part in parts do
			if part == ".." then
				table.remove(tidy)
			elseif part ~= "." then
				table.insert(tidy, part)
			end
		end
		table.insert(out, table.concat(tidy, "/"))
	end
	return out
end

local function listed(side: string): { string }
	local out = {}
	for name in string.gmatch(host.new().load(`roblox/{side}/Modules`), "%S+") do
		table.insert(out, name)
	end
	return out
end

return keep({ Core, Vars, FileSystem }, {
	["each module on the list is there once, and comes after what it needs"] = function()
		for side, entry in ENTRY do
			local list = listed(side)
			local at: { [string]: number } = {}
			for i, name in list do
				assert.equal(at[name], nil, `{name} is there twice`)
				at[name] = i
			end
			-- An old list only makes frames longer, so a few new modules don't matter. For more: lune run tools/arrive/modules, with `server` for the server's.
			local wrong, gone = {}, {}
			for i, name in list do
				local file = fileOf(name)
				if file == nil then
					table.insert(gone, name)
					continue
				end
				for _, needed in needs(file) do
					if (at[needed] or math.huge) > i then
						table.insert(wrong, `{name} needs {needed}`)
					end
				end
			end
			local few = #list // 50
			assert.truthy(#gone <= few, `{#gone} of the list are gone: {table.concat(gone, ", ")}`)
			assert.truthy(#wrong <= few, `{#wrong} load more than themselves: {table.concat(wrong, ", ")}`)
			local missing = 0
			for _, needed in needs(entry) do
				missing += if at[needed] == nil then 1 else 0
			end
			-- Ahead and the list itself, and what comes before them.
			assert.truthy(missing <= 6, `{missing} of what the entry script needs aren't on the list`)
		end
	end,

	["there is a rest after each module, and one that is gone is left out"] = function()
		local world = host.new()
		local said = {}
		for _, name in { "Backdrop", "Band" } do
			world.modules[`roblox/client/{name}`] = name
		end
		local Ahead = world.load("roblox/client/Ahead")
		-- What a script requires goes through the world's own load.
		local load = world.load
		world.load = function(path: string): any
			table.insert(said, path)
			return load(path)
		end
		Ahead.load("roblox/client/Backdrop\nroblox/client/Nowhere/Gone\nroblox/client/Band", function()
			table.insert(said, "rest")
		end)
		assert.equal(said, { "roblox/client/Backdrop", "rest", "roblox/client/Band", "rest" })
	end,

	["a server's modules can be loaded in pieces, before what needs them"] = function()
		hosted.setup(function(it)
			local waits = 0
			local world = it.place.server
			world.task.wait = function()
				waits += 1
			end
			-- Each look at the clock takes a tenth of what a piece may.
			it.look = 0.0015
			world.load("roblox/server/Ahead").load()
			local count = #listed("server")
			assert.truthy(waits >= count // 11 and waits <= count // 9 + 1, `{waits} waits for {count} modules`)
		end)
	end,

	["a program that loads the game for a menu's backdrop does it in pieces, and for another at once"] = function()
		for _, backdrop in { true, false } do
			hosted.setup(function(it)
				local world = it.place.server
				local said = {}
				world.modules["roblox/server/Ahead"] = {
					load = function()
						table.insert(said, "ahead")
					end,
				}
				local server = world.load("roblox/server")
				world.modules["roblox/server"] = setmetatable({
					start = function(options: any): any
						table.insert(said, "start")
						return server.start(options)
					end,
				}, { __index = server })
				world.script("roblox/messages/server.server"):SetAttribute("RodustryLater", true)
				local self = messaging.begin(it)
				self.ask("start", { backdrop = backdrop or nil, playlist = if backdrop then nil else ROUNDS })
				assert.equal(said, if backdrop then { "ahead", "start" } else { "start" })
			end)
		end
	end,

	["a world behind a menu is made in pieces of some 15 ms, and one that is played in of 100"] = function()
		local waits: { [string]: number } = {}
		for name, backdrop in { menu = true, rounds = false } do
			hosted.setup(function(it)
				waits[name] = 0
				local world, starts = it.place.server, coroutine.running()
				local others = world.task.wait
				world.task.wait = function(seconds: number?)
					if coroutine.running() == starts then
						waits[name] += 1
					else
						-- One of the server's own, that goes on by the heartbeats.
						others(seconds)
					end
				end
				it.look = 0.001
				it.start(if backdrop
					then { backdrop = true }
					else {
						rounds = function()
							return { mode = "show" }
						end,
					})
			end)
		end
		-- The same world, by the same clock.
		assert.truthy(waits.menu > 4 * waits.rounds, `{waits.menu} and {waits.rounds} waits`)
		assert.truthy(waits.rounds > 0, "a world that is played in rests too")
	end,

	["the client loads its modules before all else, and rests between the parts of its interface"] = function()
		local rests, first, parts = 0, 0, 0
		local ok, why = pcall(clients.playing(false, function(shown)
			-- Once for each module, and for each of Class's.
			first = rests
			shown.load()
		end, function(player)
			local Breaks = player.world.load("roblox/client/Breaks")
			local rest = Breaks.rest
			Breaks.rest = function()
				rests += 1
				-- UI.init's own, by way of Threads.rest.
				if debug.info(3, "f") == UI.init then
					parts += 1
				end
				rest()
			end
		end))
		assert.truthy(ok, why)
		assert.truthy(first > #listed("client"), `{first} rests`)
		assert.truthy(parts >= 40, `{parts} rests`)
	end,
})
