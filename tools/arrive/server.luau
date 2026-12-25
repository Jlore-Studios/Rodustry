--!strict
-- Rodustry: original file (GPL-3.0).
-- What stops a server while others play already (docs/lanes/arrive.md): a world is made, saved and loaded, a player comes into it, and the
-- first client asks for the files that all get. Rounds of Hex PvP are tools/hexserver/moments'.
--
--   lune run tools/arrive/server [serpulo-27|serpulo-170|towerDefense|hexPvp|files] [--from build/before]
--
-- A server's code, native where a file says so, and none of it with AS=none. The world's hash says whether two checkouts still make the same.
local fs = require("@lune/fs")
local process = require("@lune/process")
local loader = require("../../bench/loader")
local Profiler = require("../../bench/Profiler")

local name, from = "serpulo-27", ""
do
	local i = 1
	while i <= #process.args do
		if process.args[i] == "--from" then
			i += 1
			from = `{assert(process.args[i], "--from takes a folder")}/`
		else
			name = process.args[i]
		end
		i += 1
	end
end
-- BY=function says where a player's coming goes.
local profiler = if process.env.BY == "function" then Profiler.new() else nil
local own = loader.new(
	(process.env.AS or "server") :: any,
	if profiler ~= nil
		then function(file, value)
			profiler:watch(file, value, nil)
		end
		else nil
)
local function load(path: string): any
	return own(from .. path)
end

local function timed(what: string, run: () -> any): any
	local started = os.clock()
	local out = run()
	print(string.format("%8.1f ms  %s", (os.clock() - started) * 1000, what))
	return out
end

if name == "files" then
	-- What roblox/server/Files does for the first who asks: all of the folders' files, from Base64.
	local Base64Coder = load("src/core/arc/util/serialization/Base64Coder")
	for _, folder in { "previews", "maps/default", "baseparts" } do
		local all, bytes = {}, 0
		for _, file in fs.readDir(`build/files/{folder}`) do
			local pieces = fs.isDir(`build/files/{folder}/{file}`) and fs.readDir(`build/files/{folder}/{file}`) or {}
			local text = {}
			for piece = 1, #pieces do
				if fs.isFile(`build/files/{folder}/{file}/b{piece}.txt`) then
					table.insert(text, fs.readFile(`build/files/{folder}/{file}/b{piece}.txt`))
				end
			end
			table.insert(all, table.concat(text))
			bytes += #all[#all]
		end
		timed(`{folder}: {#all} files, {bytes // 1000} kB of text`, function()
			for _, text in all do
				Base64Coder.decode(text)
			end
			return nil
		end)
	end
	return
end

local host = load("tests/hostcampaign")
host.closing(function()
	local Api = load("src/api")
	local options: any = { mode = name, seed = 5 }
	if string.match(name, "^%l+%-%d+$") ~= nil then
		local landing = require("../bases/landing")
		landing.open(load("src/core/ui/dialogs/PlanetDialog"))
		options = { campaign = { sector = landing.sector(name) } }
	end
	local create = if options.campaign ~= nil then host.create else Api.createWorld
	local world = timed("the first world is made, with the content", function()
		return create(options)
	end)
	Api.settleClasses()
	world:step(60)
	local names = Api.packetReader().names
	for i = 1, 3 do
		local id = `late {i}`
		if profiler ~= nil and i == 3 then
			profiler:start()
		end
		timed("a player comes", function()
			return assert(
				world:join({ id = id, name = id, client = true, deltas = true, names = if i > 1 then names else nil })
			)
		end)
		if profiler ~= nil and i == 3 then
			profiler:stop()
			for _, by in { "total", "own" } do
				print(`  by {by}: own ms, total ms, calls`)
				for _, row in profiler:top(by :: any, 40) do
					print(string.format("%10.1f %8.1f %8d  %s", row.own * 1000, row.total * 1000, row.calls, row.name))
				end
			end
		end
		-- A host spreads this over several updates (`enough`). Here it is all at once.
		local bytes = timed("and their world is packed", function()
			local sum = 0
			for _, packet in world:packets(id) do
				sum += buffer.len(packet.data)
			end
			return sum
		end)
		print(string.format("%8.1f kB  that they are sent", bytes / 1000))
		timed("and their client is ready", function()
			return world:apply(id, { type = "connectConfirm" })
		end)
		world:step(10)
	end
	local save = timed("the world is saved", function()
		return world:save()
	end)
	print(`             {world:hash()}`)
	world:close()
	local again = timed("and loaded", function()
		return Api.loadWorld(save, {})
	end)
	again:close()
	local other = timed("another world is made", function()
		return create(options)
	end)
	other:close()
end)()
