--!strict
-- Rodustry: original file (GPL-3.0).
-- The port tracker's command line (docs/PLAN.md, M2), run from the repository root:
--
--   lune run tools/tracker update   add every in-scope upstream file the tracker doesn't list yet, as todo, and
--                                   rewrite PORT_STATUS.md (needs upstream/: sh tools/fetch-upstream.sh)
--   lune run tools/tracker check    fail on any problem: an unlisted or vanished upstream file, a bad status, a
--                                   ported file whose header doesn't match, a stale PORT_STATUS.md, an asset folder
--                                   LICENSES.md doesn't cover (CI's tracker job; needs upstream/)
--   lune run tools/tracker report   rewrite PORT_STATUS.md only
--   lune run tools/tracker set <Upstream>:<path> <status> [tests=<a,b>] [by=<path>] [reason=<r>] [note=<text>]
--                                   set one entry (its luau is upstream's path, lib.luauPath) and rewrite both files
--
-- port/status.json can also be edited by hand (one entry per line); run report after.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local lib = require("@self/lib")

local STATUS_FILE = "port/status.json"
local REPORT_FILE = "PORT_STATUS.md"
local UPSTREAM_DIRS = { Mindustry = "upstream/mindustry", Arc = "upstream/arc" }

local function readStatus(): lib.Status
	if not fs.isFile(STATUS_FILE) then
		local env: { [string]: string } = {}
		for _, line in string.split(fs.readFile("tools/upstream.env"), "\n") do
			local k, v = string.match(line, "^([%u_]+)=(.+)$")
			if k and v then
				env[k] = v
			end
		end
		return { mindustry = env.MINDUSTRY_TAG, arc = env.ARC_COMMIT, entries = {} }
	end
	return serde.decode("json", fs.readFile(STATUS_FILE)) :: lib.Status
end

-- The files git tracks under `dir` in the clone at `root`, relative to `root`: upstream's own files, never what a
-- build (tools/upstream-test.sh) leaves there.
local function tracked(root: string, dir: string): { string }
	local result = process.exec("git", { "-C", root, "ls-files", "-z", "--", dir })
	if not result.ok then
		print(`tracker: git ls-files failed in {root}: {result.stderr}`)
		process.exit(2)
	end
	local files = {}
	for _, path in string.split(result.stdout, "\0") do
		if path ~= "" then
			table.insert(files, path)
		end
	end
	return files
end

-- Every .java file under `dir`, relative to `root`, outside the folders in `exclude`.
local function javaFiles(root: string, dir: string, exclude: { string }, into: { string })
	for _, path in tracked(root, dir) do
		local excluded = false
		for _, folder in exclude do
			if string.sub(path, 1, #folder + 1) == folder .. "/" then
				excluded = true
			end
		end
		if not excluded and string.match(path, "%.java$") then
			table.insert(into, path)
		end
	end
end

local function upstreamFiles(): { [string]: { string } }
	local files: { [string]: { string } } = {}
	for upstream, root in UPSTREAM_DIRS do
		if not fs.isDir(root) then
			print(`tracker: {root} is missing. Run sh tools/fetch-upstream.sh first.`)
			process.exit(2)
		end
		files[upstream] = {}
		for _, dir in lib.SCOPE[upstream] do
			javaFiles(root, dir, lib.EXCLUDE[upstream], files[upstream])
		end
		table.sort(files[upstream])
	end
	return files
end

-- Every derived Luau file under src/, roblox/ and tests/, with what its header names.
local function derivedFiles(): { lib.Derived }
	local found = {}
	local function scan(dir: string)
		if not fs.isDir(dir) then
			return
		end
		for _, name in fs.readDir(dir) do
			local child = `{dir}/{name}`
			if fs.isDir(child) then
				scan(child)
			elseif string.match(name, "%.luau$") then
				local upstream, path, changes = lib.derivedFrom(fs.readFile(child))
				if upstream and path then
					table.insert(found, { luau = child, upstream = upstream, path = path, changes = changes })
				end
			end
		end
	end
	scan("src")
	scan("roblox")
	scan("tests")
	return found
end

-- Each top-level entry of Mindustry's asset folders that LICENSES.md doesn't mention by path (docs/PLAN.md, M1).
local function uncoveredAssets(): { string }
	local licenses = fs.readFile("LICENSES.md")
	local missing = {}
	for _, dir in { "core/assets", "core/assets-raw" } do
		local entries: { [string]: boolean } = {}
		for _, path in tracked(UPSTREAM_DIRS.Mindustry, dir) do
			entries[string.match(path, "^" .. string.gsub(dir, "%-", "%%-") .. "/[^/]+") :: string] = true
		end
		for path in entries do
			if not string.find(licenses, path, 1, true) then
				table.insert(missing, `LICENSES.md doesn't cover {path}`)
			end
		end
	end
	table.sort(missing)
	return missing
end

local function exists(path: string): boolean
	return fs.isFile(path)
end

local command = process.args[1]
if command == "update" then
	local status, gone = lib.merge(readStatus(), upstreamFiles())
	for _, key in gone do
		print(`tracker: {key} is gone upstream; dropped`)
	end
	fs.writeDir("port")
	fs.writeFile(STATUS_FILE, lib.encode(status))
	fs.writeFile(REPORT_FILE, lib.report(status))
	print(`tracker: {#status.entries} entries`)
elseif command == "report" then
	local status = readStatus()
	fs.writeFile(REPORT_FILE, lib.report(status))
	print(`tracker: wrote {REPORT_FILE}`)
elseif command == "set" then
	local key, newStatus = process.args[2], process.args[3]
	local status = readStatus()
	local entry: lib.Entry? = nil
	for _, e in status.entries do
		if lib.key(e.upstream, e.path) == key then
			entry = e
		end
	end
	if entry == nil or newStatus == nil then
		print(`tracker: usage: set <Upstream>:<path> <status> [field=value ...]; no entry {key or ""}`)
		process.exit(2)
		return
	end
	local e = entry :: lib.Entry
	e.status = newStatus
	e.luau = if newStatus == "partial"
			or newStatus == "ported"
			or newStatus == "tested"
		then lib.luauPath(e.upstream, e.path)
		else nil
	e.tests, e.by, e.reason = nil, nil, nil
	for i = 4, #process.args do
		local field, value = string.match(process.args[i], "^(%a+)=(.*)$")
		if field == "tests" and value then
			e.tests = string.split(value, ",")
		elseif field == "also" and value then
			e.also = string.split(value, ",")
		elseif field == "by" or field == "reason" or field == "note" then
			(e :: any)[field] = value
		else
			print(`tracker: unknown field in {process.args[i]}`)
			process.exit(2)
		end
	end
	fs.writeFile(STATUS_FILE, lib.encode(status))
	fs.writeFile(REPORT_FILE, lib.report(status))
	print(`tracker: {key} is {newStatus}`)
elseif command == "check" then
	local status = readStatus()
	local problems = lib.check(status, {
		upstreamFiles = upstreamFiles(),
		exists = exists,
		derived = derivedFiles(),
	})
	for _, line in uncoveredAssets() do
		table.insert(problems, line)
	end
	local report = if fs.isFile(REPORT_FILE) then fs.readFile(REPORT_FILE) else ""
	if report ~= lib.report(status) then
		table.insert(problems, `{REPORT_FILE} is stale: run lune run tools/tracker report`)
	end
	if fs.readFile(STATUS_FILE) ~= lib.encode(status) then
		table.insert(
			problems,
			`{STATUS_FILE} isn't in its canonical form: run lune run tools/tracker report after `
				.. "re-encoding it (lune run tools/tracker update rewrites it)"
		)
	end
	for _, line in problems do
		print(`tracker: {line}`)
	end
	print(`tracker: {#status.entries} entries, {#problems} problems`)
	process.exit(if #problems == 0 then 0 else 1)
else
	print("usage: lune run tools/tracker (update | check | report | set <key> <status> [field=value ...])")
	process.exit(2)
end
