--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client does in each state a player is in, as counts that are the same on every machine (docs/lanes/states.md):
--
--   lune run tools/states                      the table, and what is more than in tools/states/kept.json. Fails if a count is by more than its share
--   lune run tools/states keep                 the same, and writes the file anew. It is reviewed like any change
--   lune run tools/states dialogs world        these scenes alone (SCENES, below), with keep too: the others' lines stay
--   lune run tools/states functions=flying     and which functions a state calls the most, on average a frame
--
-- FOLDER=build/before/ counts the client of another checkout (tools/before.sh) on this one's server. JOBS=1 plays one scene at a time, 2 without it.
-- It takes about four minutes, and needs upstream/ and its packed sprites (sh tools/sprites/run.sh).
local fs = require("@lune/fs")
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any
local task = require("@lune/task")

local Counts = require("@self/Counts")

local KEPT = "tools/states/kept.json"
-- Each a server and a client of its own. What the environment says is tools/play's.
type Scene = { name: string, script: string, env: { [string]: string } }
local function crowd(units: number): Scene
	return { name = `crowd{units}`, script = "crowd", env = { MODE = "crowd", UNITS = tostring(units) } }
end
local SCENES: { Scene } = {
	{ name = "world", script = "world", env = { MODE = "campaign", OWNERS = "Ana", MENU = "1" } },
	{ name = "planets", script = "dialogs", env = { MODE = "campaign", OWNERS = "Ana", ONLY = "planet,research" } },
	{ name = "dialogs", script = "dialogs", env = { MODE = "campaign", OWNERS = "Ana" } },
	{ name = "lists", script = "lists", env = { MODE = "campaign", OWNERS = "Ana", LISTS = process.env.LISTS or "1" } },
	{ name = "opened", script = "opened", env = { MODE = "campaign", OWNERS = "Ana" } },
	{ name = "base", script = "base", env = { MODE = "towerDefense" } },
	{ name = "factory", script = "factory", env = { MODE = "factory" } },
	{ name = "busy", script = "busy", env = { MODE = "factory" } },
	{ name = "license", script = "license", env = { MODE = "campaign", OWNERS = "Ana" } },
	{ name = "launch", script = "launch", env = { MODE = "campaign", OWNERS = "Ana" } },
	{ name = "sectors", script = "sectors", env = { MODE = "campaign", OWNERS = "Ana" } },
	{ name = "watching", script = "watching", env = { MODE = "campaign", OWNERS = "Ana" } },
	-- 500 tiles a side, of which each of four camps has a quarter.
	{ name = "map", script = "map", env = { MODE = "crowd", UNITS = "300", TEAMS = "4", ROOM = "833.3333" } },
	{ name = "show", script = "show", env = { MODE = "show" } },
	crowd(100),
	crowd(300),
	crowd(600),
}

local keep, wanted, functions = false, {} :: { [string]: boolean }, nil :: string?
local names = {}
for i, scene in SCENES do
	names[i] = scene.name
end
for _, arg in process.args do
	local of = string.match(arg, "^functions=(.+)$")
	if arg == "keep" then
		keep = true
	elseif of ~= nil then
		functions = of
	elseif table.find(names, arg) ~= nil then
		wanted[arg] = true
	else
		error(`{arg} is no scene: {table.concat(names, ", ")}`, 0)
	end
end
local scenes: { Scene } = {}
for _, scene in SCENES do
	if next(wanted) == nil or wanted[scene.name] then
		table.insert(scenes, scene)
	end
end

local function run(scene: Scene): { Counts.State }
	local env = table.clone(scene.env)
	-- Chance falls the same way each time.
	env.COUNTS, env.DATE, env.WINDOW = "1", "1000000", "1366x768"
	local result = process.exec("sh", { "tools/play/run.sh", `tools/states/scenes/{scene.script}.txt` }, { env = env })
	local states: { Counts.State } = {}
	for json in string.gmatch(result.stdout, "COUNT (%b{})") do
		table.insert(states, serde.decode("json", json))
	end
	if not result.ok or #states == 0 then
		error(`{scene.name} failed:\n{result.stdout}\n{result.stderr}`, 0)
	end
	for warning in string.gmatch(result.stdout, "warned: ([^\n]+)") do
		print(`{scene.name} warned: {warning}`)
	end
	return states
end

local found: { { Counts.State } } = {}
local at, busy, failed = 0, 0, {} :: { string }
local function work()
	while at < #scenes do
		at += 1
		local i = at
		local ok, states: any = pcall(run, scenes[i])
		if ok then
			found[i] = states
		else
			table.insert(failed, tostring(states))
		end
	end
	busy -= 1
end
for _ = 1, tonumber(process.env.JOBS) or 2 do
	busy += 1
	task.spawn(work)
end
while busy > 0 do
	task.wait(0.1)
end
local states: { Counts.State } = {}
for i in scenes do
	local some = found[i] or {}
	table.move(some, 1, #some, #states + 1, states)
end
print(Counts.text(states))
for _, one in states do
	if one.state == functions then
		print(`\n{one.state} calls, a frame:`)
		for _, row in one.functions or {} do
			print(string.format("%10.1f  %s", row[2], row[1]))
		end
	end
end

local kept: { Counts.State } = if fs.isFile(KEPT) then serde.decode("json", fs.readFile(KEPT)) else {}
local changes, missing = Counts.compare(kept, states)
local worse = 0
print("")
for _, one in changes do
	worse += if one.worse then 1 else 0
	print(
		string.format(
			"%s  %s: %s, %.6g to %.6g (%+.0f%%)",
			if one.worse then "WORSE" else "better",
			one.state,
			one.count,
			one.before,
			one.now,
			if one.before > 0 then (one.now / one.before - 1) * 100 else 100
		)
	)
end
for _, name in missing do
	print(`{name}: not in {KEPT}`)
end
if #failed > 0 then
	print(table.concat(failed, "\n"))
	process.exit(1)
elseif keep then
	fs.writeFile(KEPT, Counts.write(Counts.merge(kept, states, next(wanted) == nil)))
	print(`wrote {KEPT}`)
elseif worse > 0 or #missing > 0 then
	print(
		`{worse} counts are worse than in {KEPT}. If that is meant: lune run tools/states keep, and say why in the pull request`
	)
	process.exit(1)
else
	print("no count is worse")
end
