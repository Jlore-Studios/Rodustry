--!strict
-- Rodustry: original file (GPL-3.0).
-- Writes roblox/client/Modules.luau, the order in which a client's modules load (roblox/client/Ahead), and roblox/server/Modules.luau, the same
-- for a server that begins while others play (roblox/server/Ahead):
--
--   lune run tools/arrive/modules            writes the client's
--   lune run tools/arrive/modules times      what each module's own code takes, interpreted: all of it, and the longest
--   lune run tools/arrive/modules server [times]   the server's, until it has a world behind a menu
--
-- It starts the client, or the server, under the specs' stand-in for Roblox (tests/roblox/clients, hosted) and notes what each module requires while it loads.
-- From that the order is worked out as the entry script has it: what a module needs, one after another, and then the module. What the specs
-- load for themselves before the client doesn't change it. Run it when a module of the client's is new or gone.
local fs = require("@lune/fs") :: any
local luau = require("@lune/luau") :: any
local process = require("@lune/process") :: any

local loader = require("../../bench/loader") :: any

local serves = process.args[1] == "server"
local side = if serves then "server" else "client"
local ENTRY = if serves then "roblox/server" else "roblox/client/init.client"
local OUT = `roblox/{side}/Modules.luau`

-- By module, without its ".luau" or "/init.luau", what it requires as it loads, in order, and how long its own code takes, in seconds.
local needs: { [string]: { string } } = {}
local own: { [string]: number } = {}
-- What was loaded once the entry script's own requires were, in the order that it began.
local later: { string } = {}
local loadingNow: { string } = {}
local inside = 0

local function short(file: string): string
	return (string.gsub(string.gsub(file, "%.luau$", ""), "/init$", ""))
end

local function tidy(path: string): string
	local parts: { string } = {}
	for _, part in string.split(path, "/") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." and part ~= "" then
			table.insert(parts, part)
		end
	end
	return table.concat(parts, "/")
end

-- The module that a file means by what it requires, a string or the stand-in for an Instance.
local function meant(file: string, what: any): string?
	if type(what) == "table" then
		return if what.path ~= nil then short(what.path) else nil
	end
	local folder, isInit = string.match(file, "^(.*)/") :: string, string.find(file, "/init[%.%a]*$") ~= nil
	if string.sub(what, 1, 6) == "@self/" then
		return short(tidy(`{folder}/{string.sub(what, 7)}`))
	elseif string.sub(what, 1, 1) == "@" then
		return nil
	elseif isInit and string.sub(file, 1, 4) ~= "src/" then
		return short(tidy(`{folder}/{what}`))
	end
	return short(tidy(`{if isInit then string.match(folder, "^(.*)/") else folder}/{what}`))
end

function loader.run(file: string, text: string, _native: boolean, names: { string }, values: { any }): any
	local name, wanted = short(file), {}
	local newValues = table.clone(values)
	for i, given in names do
		if given == "require" then
			local find = values[i]
			newValues[i] = function(what: any): any
				if loadingNow[#loadingNow] == name then
					local module = meant(file, what)
					if module ~= nil then
						table.insert(wanted, module)
					end
				end
				-- Finding a module, reading it and what it takes itself is not this one's own time.
				local began, before = os.clock(), inside
				local value = find(what)
				inside = before + (os.clock() - began)
				return value
			end
		end
	end
	if needs[name] == nil and own[ENTRY] == nil and loadingNow[1] == ENTRY and #loadingNow == 1 then
		-- The entry script goes on to run the game.
		table.insert(later, name)
	end
	needs[name] = wanted
	if `{name}.luau` == OUT then
		-- As if there were no list yet.
		return ""
	end
	local code = luau.compile(
		`--!strict\nlocal {table.concat(names, ", ")} = ...; {text}`,
		{ optimizationLevel = 2, debugLevel = 1 }
	)
	table.insert(loadingNow, name)
	local before, began = inside, os.clock()
	inside = 0
	local value = luau.load(code, { debugName = file, codegenEnabled = false })(table.unpack(newValues, 1, #names))
	local took = os.clock() - began
	own[name] = took - inside
	inside = before
	table.remove(loadingNow)
	return value
end

local load = loader.new("none")
local host = load("tests/roblox/host")
function host.run(path: string, source: string, environment: { [string]: any }): any
	local names, values = {}, {}
	for name in environment do
		table.insert(names, name)
	end
	table.sort(names)
	for i, name in names do
		values[i] = environment[name]
	end
	return loader.run(`{path}.luau`, source, false, names, values)
end
if serves then
	load("tests/roblox/hosted").setup(function(it: any)
		it.start({ backdrop = true })
		it.server:look(it.enter("ana").player, "hex")
		it.beat(10)
	end)
else
	local clients = load("tests/roblox/clients")
	clients.playing(false, function(shown: any)
		shown.load()
	end)()
end

local seen: { [string]: boolean } = {
	[ENTRY] = true,
	-- The entry script needs these first of all, and this is what they load.
	[`roblox/{side}/Ahead`] = true,
	[`roblox/{side}/Modules`] = true,
}
local function gather(name: string, out: { string })
	if seen[name] then
		return
	end
	seen[name] = true
	for _, needed in needs[name] or {} do
		gather(needed, out)
	end
	local root = string.match(name, "^src/")
		or string.match(name, `^roblox/{side}/`)
		or string.match(name, "^roblox/shared/")
	if root ~= nil then
		table.insert(out, name)
	end
end
local list: { string } = {}
for _, name in needs[ENTRY] do
	gather(name, list)
end
for _, name in later do
	gather(name, list)
end

if process.args[if serves then 2 else 1] == "times" then
	local all = 0
	local sorted = table.clone(list)
	for _, name in sorted do
		all += own[name] or 0
	end
	table.sort(sorted, function(a, b): boolean
		return (own[a] or 0) > (own[b] or 0)
	end)
	print(`{#list} modules, {math.round(all * 1000)} ms of their own code`)
	for i = 1, 12 do
		print(string.format("  %6.1f ms  %s", (own[sorted[i]] or 0) * 1000, sorted[i]))
	end
	return
end

local lines = {
	"--!strict",
	"-- Rodustry: original file (GPL-3.0).",
	`-- Which modules a {side} loads until its game is up, in order: tools/arrive/modules.luau writes this, and Ahead reads it.`,
	"return [[",
	table.concat(list, "\n"),
	"]]",
	"",
}
fs.writeFile(OUT, table.concat(lines, "\n"))
print(`{OUT}: {#list} modules`)
