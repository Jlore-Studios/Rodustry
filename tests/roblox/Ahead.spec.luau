--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's modules load one after another with a frame between (roblox/client/Ahead), in the order in which their requires would have
-- them (Modules), and the interface rests between its dialogs.
local fs = require("@lune/fs")

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local host = require("./host")
local keep = require("../keep")
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

local ENTRY = "roblox/client/init.client.luau"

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

local function listed(): { string }
	local out = {}
	for name in string.gmatch(host.new().load("roblox/client/Modules"), "%S+") do
		table.insert(out, name)
	end
	return out
end

return keep({ Core, Vars, FileSystem }, {
	["each module on the list is there once, and comes after what it needs"] = function()
		local list = listed()
		local at: { [string]: number } = {}
		for i, name in list do
			assert.equal(at[name], nil, `{name} is there twice`)
			at[name] = i
		end
		-- An old list only makes frames longer, so a few new modules don't matter. For more: lune run tools/arrive/modules.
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
		for _, needed in needs(ENTRY) do
			missing += if at[needed] == nil then 1 else 0
		end
		-- Ahead and the list itself, and what comes before them.
		assert.truthy(missing <= 6, `{missing} of what the entry script needs aren't on the list`)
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
		assert.truthy(first > #listed(), `{first} rests`)
		assert.truthy(parts >= 40, `{parts} rests`)
	end,
})
