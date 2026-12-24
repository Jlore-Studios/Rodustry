--!strict
-- Rodustry: original file (GPL-3.0).
-- The parity harness's command line (parity/README.md):
--   lune run tools/parity check [name ...]   run the scenarios in the port and compare with parity/expected/
--   lune run tools/parity check awake [name ...]   the same, with no building at rest (Idle.on = false)
--   lune run tools/parity settle [name ...]  the same, and take the "pending" off each one that agrees now
--   lune run tools/parity coverage           the block classes and AI types with a scenario, and those without
--   lune run tools/parity luau <name>        print the port's digest of one scenario
-- A name may end in * ("turret-*"). check fails on a scenario that disagrees, and on one marked pending that doesn't.
-- RODUSTRY_PARITY=build/fuzz takes the scenarios and the digests of that folder (tools/parity/fuzz.luau), not parity's.
-- RODUSTRY_REVERSE=1 takes them in reverse order, which must make no difference.
-- The scenarios on one of Mindustry's own maps need upstream/. tools/parity/run.sh writes parity/expected/ from real Mindustry first.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Idle = require("../src/core/entities/Idle")
local json = require("./json")
local coverage = require("@self/coverage")
local digest = require("@self/digest")
local lib = require("@self/lib")

local folder = process.env.RODUSTRY_PARITY or "parity"
local SCENARIOS = `{folder}/scenarios`
local EXPECTED = `{folder}/expected`

local function read(path: string): any
	return json.decode(fs.readFile(path), { null = digest.NULL })
end

lib.mapFile = function(name: string): buffer
	return buffer.fromstring(fs.readFile(`upstream/mindustry/core/assets/maps/{name}.msav`))
end

lib.asset = function(path: string): buffer?
	if path == "basepartnames" then
		-- Upstream's build writes this one (build.gradle), so a fresh checkout doesn't have it.
		local parts = {}
		for _, name in fs.readDir("upstream/mindustry/core/assets/baseparts") do
			if string.match(name, "%.msch$") then
				table.insert(parts, name)
			end
		end
		table.sort(parts)
		return buffer.fromstring(table.concat(parts, "\n"))
	end
	local file = `upstream/mindustry/core/assets/{path}`
	return if fs.isFile(file) then buffer.fromstring(fs.readFile(file)) else nil
end

local function names(wanted: { string }): { string }
	local out = {}
	for _, file in fs.readDir(SCENARIOS) do
		local name = string.match(file, "^(.+)%.json$")
		if name then
			local chosen = #wanted == 0
			for _, want in wanted do
				local prefix = string.match(want, "^(.*)%*$")
				if want == name or (prefix and string.sub(name, 1, #prefix) == prefix) then
					chosen = true
				end
			end
			if chosen then
				table.insert(out, name)
			end
		end
	end
	if #out == 0 then
		print(`parity: no scenario {table.concat(wanted, ", ")}`)
		process.exit(2)
	end
	table.sort(out)
	return out
end

local command = process.args[1]
if command == "check" or command == "settle" then
	local tolerances = read("parity/tolerances.json").metrics
	local awake = command == "check" and process.args[2] == "awake"
	Idle.on = not awake
	local chosen = names({ table.unpack(process.args, if awake then 3 else 2) })
	if process.env.RODUSTRY_REVERSE == "1" then
		-- None may depend on what ran before it.
		table.sort(chosen, function(a, b)
			return a > b
		end)
	end
	local counts: { [string]: number } = { ok = 0, pending = 0, stale = 0, fail = 0 }
	for _, name in chosen do
		local scenarioPath, expectedPath = `{SCENARIOS}/{name}.json`, `{EXPECTED}/{name}.json`
		local java = if fs.isFile(expectedPath) then read(expectedPath) else nil
		local verdict = lib.judge(name, read(scenarioPath), java, tolerances)
		if verdict.status == "stale" and command == "settle" then
			local text, found = string.gsub(fs.readFile(scenarioPath), '\n%s*"pending": "[^\n]*",', "", 1)
			if found == 1 then
				fs.writeFile(scenarioPath, text)
				verdict = { status = "ok", problems = { "it agrees with Java now: no longer pending" } }
			end
		end
		counts[verdict.status] += 1
		print(`{if verdict.status == "ok" then "ok  " else string.upper(verdict.status)} {name}`)
		if #chosen > 3 and verdict.status == "pending" then
			print(`     {verdict.problems[1]}`)
		else
			for _, p in verdict.problems do
				print(`     {p}`)
			end
		end
	end
	print(
		`parity: {counts.ok} of {#chosen} scenarios agree, {counts.pending} pending, {counts.stale} pending that agree, `
			.. `{counts.fail} failing`
	)
	process.exit(if counts.fail + counts.stale == 0 then 0 else 1)
elseif command == "coverage" then
	local digests = {}
	for _, name in names({}) do
		digests[name] = { scenario = read(`{SCENARIOS}/{name}.json`), java = read(`{EXPECTED}/{name}.json`) }
	end
	local report = coverage.report(digests, coverage.classes())
	for _, part in { { "block classes", report.blocks }, { "AI types", report.ai } } :: { any } do
		local missing, total = coverage.missing(part[2]), 0
		for _ in part[2] do
			total += 1
		end
		print(`{part[1]}: {total - #missing} of {total} covered. Without a scenario: {table.concat(missing, " ")}`)
	end
elseif command == "luau" and process.args[2] then
	local name = process.args[2]
	for _, sample in lib.run(name, read(`{SCENARIOS}/{name}.json`)).samples do
		print(lib.show(sample))
	end
else
	print("usage: lune run tools/parity check [awake]|settle [name ...] | coverage | luau <name>")
	process.exit(2)
end
