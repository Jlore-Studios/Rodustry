--!strict
-- Rodustry: original file (GPL-3.0).
-- The test runner, under Lune, from the repository root:
--
--   lune run tests/run                 every spec
--   lune run tests/run Purity Rand     only the specs whose name contains one of these words
--   lune run tests/run --jobs 4        every spec, split over processes of which four run at once
--   lune run tests/run --jobs 4 --machine 1/3   the first of three machines' share of those processes (what CI does)
--   lune run tests/run --part 2/36     one of those parts, to run what a failing process ran
--
-- A spec is any tests/**/<Name>.spec.luau. It returns a table of named test functions, and a test fails by erroring
-- (tests/assert.luau has the helpers). Specs are found by name, so a new one needs no line here. Exits non-zero when
-- any test fails, which is what CI's `test` job reads.
--
-- Specs share the port's globals (Vars, Mathf.rand, ...) with the others in their process, so a spec sets up what it
-- reads. One that passes only beside certain others is a broken spec, whichever way they are split. So a spec that
-- leaves a field of Vars or Core, a listener of Events, an entity or the length of a frame changed fails here, by name,
-- and the change is undone for the specs after it. tests/keep.luau puts such things back; tests/globals.luau has the
-- whole list, and says what may stay.

-- Before any of it, the runner looks for modules of src/ that require each other as they load (tests/requires.luau), for
-- lune would hang on them without a word.

-- What a spec makes (above all the game's content) stays in memory until its process ends, so --jobs starts more
-- processes than it runs at once, each with a part small enough. With as many parts as jobs, the four that CI runs
-- grew to 14.5 GB together. With four parts for each job they did so again once there were 880 specs: single ones had
-- 5.5 GB, and of CI's machines, with 16 GB, one kept going away in the middle.

local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

-- How many parts --jobs makes for each process it runs at once.
local PARTS_PER_JOB = 9

-- The specs that take 30 seconds or more in CI, the longest first (from its logs of 2026-12-26). The parts take turns with
-- these, so that no machine has most of them, and start with the longest. CI's log has the times ("slow: ..."). A new long
-- one works without its name here, and only makes one part longer.
local LONG = {
	"Parity",
	"ParityAwake",
	"core/world/blocks/defense/turrets/AimRest",
	"roblox/ScreensEditorPhone",
	"roblox/PanesEased",
	"MadeSounds",
	"roblox/ScreensFull",
	"roblox/PanesBeyond",
	"upstream/mindustry/ApplicationTests",
	"core/logic/LogicEditor",
	"roblox/ScreensGame",
	"roblox/Place",
	"roblox/ScreensHints",
	"core/io/BundledMaps2",
	"roblox/ScreensEditorDesktop",
	"roblox/WaitsInLine",
	"api/CampaignHost",
	"core/io/MapIO",
	"roblox/ScreensMenuLarge",
	"roblox/Social",
	"roblox/Builder",
	"view/UnitSteps",
	"roblox/WayOut",
	"api/CampaignOwner",
	"roblox/ServerCampaignGiven",
	"upstream/mindustry/SectorValidity5",
	"core/entities/Idle",
	"roblox/ScreensHud",
	"roblox/Playtest",
	"roblox/Beginning",
	"core/entities/Zones",
	"core/io/BundledMaps5",
	"roblox/ServerCampaign",
	"core/graphics/FloorAhead",
	"upstream/mindustry/SectorValidity8",
	"core/io/BundledMaps3",
	"Agree",
	"upstream/mindustry/SectorValidity2",
	"roblox/ScreensMenuDesktop",
	"roblox/ScreensMenuPhone",
	"api/CampaignStart",
	"roblox/Scene",
	"upstream/mindustry/SectorValidity7",
	"core/io/BundledMaps7",
	"core/io/BundledMaps8",
	"roblox/MusicAlways",
}

local filters: { string } = {}
local jobs, part, parts = 1, 1, 1
local machine, machines = 1, 1
do
	local args = process.args
	local i = 1
	while i <= #args do
		local arg = args[i]
		if arg == "--jobs" then
			i += 1
			jobs = assert(tonumber(args[i]), "--jobs takes a number of processes")
			assert(jobs >= 1 and jobs % 1 == 0, "--jobs takes a whole number from 1")
		elseif arg == "--part" then
			i += 1
			local a, b = string.match(args[i] or "", "^(%d+)/(%d+)$")
			part, parts = assert(tonumber(a), "--part takes one part of how many, like 2/4"), tonumber(b) :: number
			assert(part >= 1 and part <= parts, "--part takes one part of how many, like 2/4")
		elseif arg == "--machine" then
			i += 1
			local a, b = string.match(args[i] or "", "^(%d+)/(%d+)$")
			machine, machines = assert(tonumber(a), "--machine takes one of how many, like 1/3"), tonumber(b) :: number
			assert(machine >= 1 and machine <= machines, "--machine takes one of how many, like 1/3")
		else
			table.insert(filters, arg)
		end
		i += 1
	end
end

local function wanted(name: string): boolean
	if #filters == 0 then
		return true
	end
	for _, filter in filters do
		if string.find(name, filter, 1, true) then
			return true
		end
	end
	return false
end

-- Every spec path under tests/, relative to tests/, without its extension, sorted.
local specs: { string } = {}
local function scan(dir: string, prefix: string)
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			scan(path, `{prefix}{entry}/`)
		else
			local name = string.match(entry, "^(.+)%.spec%.luau$")
			if name and wanted(`{prefix}{name}`) then
				table.insert(specs, `{prefix}{name}.spec`)
			end
		end
	end
end
scan("tests", "")
table.sort(specs)
if #specs == 0 then
	print("0 specs: no spec has such a name")
	process.exit(1)
end

-- A part leaves this to the process that started it.
if parts == 1 then
	local requires = require("./requires")
	local cycle = requires.cycle(requires.read("src"))
	if cycle ~= nil then
		print(
			`FAIL these modules require each other as they load, and lune would hang:\n    {table.concat(
				cycle,
				"\n -> "
			)}`
		)
		print("One of them has to require the next inside the function that needs it (CLAUDE.md, rule 3).")
		print("0 specs: 0 passed, 1 failed")
		process.exit(1)
	end
end

-- The part that a spec is in: by a hash of its name, so that a new spec joins one part and leaves the others as they
-- were. Specs that share a part can break each other, and a spec that does should fail in the change that brings it.
local function partOf(spec: string, count: number): number
	local long = table.find(LONG, (string.gsub(spec, "%.spec$", "")))
	if long ~= nil then
		return (long - 1) % count + 1
	end
	local hash = 5381
	for i = 1, #spec do
		hash = (hash * 33 + string.byte(spec, i)) % 2 ^ 32
	end
	return hash // 37 % count + 1
end

-- Runs this machine's of `count` parts, each in a process of its own and `jobs` of them at once, prints what they print
-- and adds up their last lines. A part that ends without one, or parts that don't add up to every spec in them, is a
-- failure.
local function runParts(count: number)
	local ran, passed, failed, started, done = 0, 0, 0, 0, 0
	for _, name in if #filters == 0 then LONG else {} do
		assert(table.find(specs, `{name}.spec`), `LONG has "{name}", and there is no such spec`)
	end
	local mine: { number } = {}
	for k = machine, count, machines do
		table.insert(mine, k)
	end
	local expected = 0
	for _, spec in specs do
		if table.find(mine, partOf(spec, count)) then
			expected += 1
		end
	end
	local function runNext()
		while started < #mine do
			started += 1
			local k = mine[started]
			local args = { "run", "tests/run", "--part", `{k}/{count}` }
			table.move(filters, 1, #filters, #args + 1, args)
			local result = process.exec("lune", args)
			local n, p, f = string.match(result.stdout, "(%d+) specs: (%d+) passed, (%d+) failed%s*$")
			print(`-- part {k}/{count}\n{result.stdout}{result.stderr}`)
			if n then
				ran += tonumber(n) :: number
				passed += tonumber(p) :: number
				failed += tonumber(f) :: number
			end
			if not n or (not result.ok and f == "0") then
				failed += 1
				print(`FAIL part {k}/{count}: ended with code {result.code}`)
			end
			done += 1
		end
	end
	for _ = 1, math.min(jobs, #mine) do
		task.spawn(runNext)
	end
	while done < #mine do
		task.wait(0.1)
	end
	if ran ~= expected then
		failed += 1
		print(`FAIL {ran} of {expected} specs ran`)
	end
	print(`{ran} specs: {passed} passed, {failed} failed`)
	process.exit(if failed == 0 then 0 else 1)
end

if jobs > 1 then
	assert(parts == 1, "--jobs and --part don't go together")
	runParts(jobs * PARTS_PER_JOB)
end
assert(machines == 1, "--machine goes with --jobs")

if parts > 1 then
	local mine: { string } = {}
	for _, spec in specs do
		if partOf(spec, parts) == part then
			table.insert(mine, spec)
		end
	end
	specs = mine
end

local globals = require("./globals")

local passed, failed = 0, 0
local times: { { spec: string, seconds: number } } = {}

-- The most memory that this process had so far, in GB, where the system says so (Linux, so CI). Four of them run at once on a machine with 16.
local function memory(): number
	local known, status = pcall(fs.readFile, "/proc/self/status")
	return if known then (tonumber(string.match(status, "VmHWM:%s*(%d+) kB")) or 0) / 1048576 else 0
end
-- The spec that it grew with the most, and by how much.
local most, grown, grew = memory(), 0, nil :: string?

for _, spec in specs do
	local started = os.clock()
	globals.fresh()
	local before = globals.snapshot()
	-- What the spec has changed so far, and the test that did.
	local since: { [string]: string } = {}
	local function check(what: string): { string }
		local changes = globals.changes(before)
		for _, change in changes do
			since[change] = since[change] or what
		end
		return changes
	end
	local ok, tests = pcall(require, `./{spec}`)
	if not ok then
		failed += 1
		print(`FAIL {spec}: could not load\n    {tests}`)
		globals.restore(before)
		continue
	end
	check("loading the spec")
	local names: { string } = {}
	for testName in tests :: { [string]: () -> () } do
		table.insert(names, testName)
	end
	table.sort(names)
	for _, testName in names do
		local good, err = pcall((tests :: any)[testName])
		if good then
			passed += 1
		else
			failed += 1
			print(`FAIL {spec}: {testName}\n    {err}`)
		end
		check(`"{testName}"`)
	end
	local left = check("the end")
	if #left > 0 then
		failed += 1
		print(`FAIL {spec}: leaves the globals changed for the specs after it (see tests/keep.luau)`)
		for _, change in left do
			print(`    {change} (since {since[change]})`)
		end
		globals.restore(before)
	end
	table.insert(times, { spec = spec, seconds = os.clock() - started })
	local now = memory()
	if now - most > grown then
		grown, grew = now - most, spec
	end
	most = now
end

-- Where the time went, so that a slow spec is seen before it holds everyone up.
table.sort(times, function(a, b)
	return a.seconds > b.seconds
end)
for i = 1, math.min(5, #times) do
	if times[i].seconds >= 5 then
		print(string.format("slow: %s took %.0f s", times[i].spec, times[i].seconds))
	end
end
if grew ~= nil then
	print(string.format("memory: %.1f GB at most, %.1f of them came with %s", most, grown, grew))
end
print(`{#specs} specs: {passed} passed, {failed} failed`)
process.exit(if failed == 0 then 0 else 1)
