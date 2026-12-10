--!strict
-- Rodustry: original file (GPL-3.0).
-- The parity harness's command line (parity/README.md):
--   lune run tools/parity check [name ...]   run the scenarios in the port and compare with parity/expected/
--   lune run tools/parity luau <name>        print the port's digest of one scenario
-- tools/parity/run.sh writes parity/expected/ from real Mindustry first.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local json = require("./json")
local lib = require("@self/lib")

local SCENARIOS = "parity/scenarios"
local EXPECTED = "parity/expected"

local function scenario(name: string): lib.Scenario
	return json.decode(fs.readFile(`{SCENARIOS}/{name}.json`))
end

local function names(): { string }
	local out = {}
	for _, file in fs.readDir(SCENARIOS) do
		local name = string.match(file, "^(.+)%.json$")
		if name then
			table.insert(out, name)
		end
	end
	table.sort(out)
	return out
end

local command = process.args[1]
if command == "check" then
	local tolerances = json.decode(fs.readFile("parity/tolerances.json")).metrics
	local chosen = if #process.args > 1 then { table.unpack(process.args, 2) } else names()
	local failed = 0
	for _, name in chosen do
		local path = `{EXPECTED}/{name}.json`
		if not fs.isFile(path) then
			print(`FAIL {name}: no {path}; run sh tools/parity/run.sh`)
			failed += 1
			continue
		end
		local s = scenario(name)
		local ok, result = pcall(lib.run, name, s)
		local problems = if ok
			then lib.compare(s, json.decode(fs.readFile(path)), result, tolerances)
			else { tostring(result) }
		if #problems == 0 then
			print(`ok   {name}`)
		else
			failed += 1
			print(`FAIL {name}`)
			for _, p in problems do
				print(`     {p}`)
			end
		end
	end
	print(`parity: {#chosen - failed} of {#chosen} scenarios agree`)
	process.exit(if failed == 0 then 0 else 1)
elseif command == "luau" and process.args[2] then
	print(serde.encode("json", lib.run(process.args[2], scenario(process.args[2])), true))
else
	print("usage: lune run tools/parity check [name ...] | lune run tools/parity luau <name>")
	process.exit(2)
end
