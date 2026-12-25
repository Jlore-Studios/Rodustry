--!strict
-- Rodustry: original file (GPL-3.0).
-- The port tracker's logic (docs/PLAN.md, M2), pure so tests/Tracker.spec.luau can run it on made-up inputs.
-- port/status.json lists every upstream source file in scope, each with a status:
--
--   todo      not started
--   partial   being translated: `luau` names the Luau file, whose header names this upstream file and says what it
--             has so far; counted as not done, like todo
--   ported    translated: `luau` names the Luau file, whose header names this upstream file
--   tested    ported, and `tests` names the specs (or parity scenarios) that prove its behavior
--   replaced  its job is done another way in Rodustry: `by` names the file that does it (UI dialogs go to roblox/)
--   skip      not ported, for one of SKIP_REASONS
--
-- A translated file lives where upstream's does (lib.luauPath): core/src/mindustry/world/Tile.java is
-- src/core/world/Tile.luau, arc-core/src/arc/util/Time.java is src/core/arc/util/Time.luau, and an upstream test,
-- tests/src/test/java/ApplicationTests.java, is the spec tests/upstream/mindustry/ApplicationTests.spec.luau.
--
-- tools/tracker/init.luau is the command line around this (update, check, report).

local lib = {}

export type Entry = {
	upstream: string, -- "Mindustry" or "Arc"
	path: string, -- relative to that upstream's repository root
	status: string,
	luau: string?,
	also: { string }?, -- other Luau files this port covers (an entity assembly for a comp entry)
	tests: { string }?,
	by: string?,
	reason: string?,
	note: string?,
}

export type Derived = { luau: string, upstream: string, path: string, changes: string? }

export type Status = {
	mindustry: string,
	arc: string,
	entries: { Entry },
}

lib.STATUSES = { "todo", "partial", "ported", "tested", "replaced", "skip" }

-- The statuses whose entry names its Luau translation.
local TRANSLATED: { [string]: boolean } = { partial = true, ported = true, tested = true }

-- Why a file may be left unported. Anything else is ported, or replaced by something that does its job.
lib.SKIP_REASONS = {
	["gl-rendering"] = "OpenGL drawing: shaders, batches, framebuffers. src/view and the Roblox renderer do this.",
	["platform"] = "Launchers, Steam, Discord, the updater, crash reporting, OS services.",
	["net-transport"] = "Sockets and wire packets. Roblox remotes carry Rodustry's intents and snapshots.",
	["mod-scripting"] = "JavaScript and Java mods. Rodustry allows data-only mods.",
	["audio-backend"] = "Audio devices and decoding. Roblox plays sounds.",
	["unused-arc"] = "An Arc class nothing Rodustry ports depends on.",
	["annotation"] = "A Java annotation with no behavior. Luau's types say what it says (`T?` for @Nullable).",
}

-- The upstream files in scope: everything under these folders, for each upstream. The first is the code; the second
-- is upstream's own tests, which the port translates into specs (docs/PLAN.md, M2).
lib.SCOPE = {
	-- The dedicated server is what a host runs (src/api/Host.luau), on Arc's headless backend.
	Mindustry = { "core/src/mindustry", "tests/src/test/java", "server/src/mindustry/server" },
	-- Arc's g3d extension is a core dependency of Mindustry (its build.gradle's `api arcModule("extensions:g3d")`):
	-- Sector's Plane lives there, so its files are in scope beside arc-core's. So is flabel, whose labels
	-- GameOverDialog has.
	Arc = {
		"arc-core/src/arc",
		"arc-core/test",
		"extensions/g3d/src/arc",
		"extensions/flabel/src/arc",
		"backends/backend-headless/src/arc/backend/headless",
	},
}

-- Folders under the scope that aren't upstream's: Rodustry's own Java classes, which tools/upstream-test.sh copies
-- into upstream's tests module to run.
lib.EXCLUDE = {
	Mindustry = { "tests/src/test/java/rodustry" },
	Arc = {},
}

-- Upstream's shaders, by which some files of the client say how they color: they credit them in their header as any other upstream file. The
-- tracker lists none of them, since what stands for one is no module at a path of its own.
local SHADERS = "core/assets/shaders"

-- Where each scope folder's files are translated to, and the suffix they take there.
local TARGETS: { [string]: { dir: string, suffix: string, name: string } } = {
	["Mindustry:core/src/mindustry"] = { dir = "src/core", suffix = ".luau", name = "" },
	["Mindustry:tests/src/test/java"] = { dir = "tests/upstream/mindustry", suffix = ".spec.luau", name = "tests" },
	["Mindustry:server/src/mindustry/server"] = { dir = "src/api", suffix = ".luau", name = "server" },
	["Arc:arc-core/src/arc"] = { dir = "src/core/arc", suffix = ".luau", name = "" },
	["Arc:arc-core/test"] = { dir = "tests/upstream/arc", suffix = ".spec.luau", name = "tests" },
	["Arc:extensions/g3d/src/arc"] = { dir = "src/core/arc", suffix = ".luau", name = "" },
	["Arc:extensions/flabel/src/arc"] = { dir = "src/core/arc", suffix = ".luau", name = "" },
	["Arc:backends/backend-headless/src/arc/backend/headless"] = {
		dir = "src/api",
		suffix = ".luau",
		name = "headless backend",
	},
}

-- The scope folder `path` is under, and the rest of the path after it; nil when it is under none.
local function scopeOf(upstream: string, path: string): (string?, string?)
	for _, root in lib.SCOPE[upstream] or {} do
		if string.sub(path, 1, #root + 1) == root .. "/" then
			return root, string.sub(path, #root + 2)
		end
	end
	return nil, nil
end

-- The path the Luau translation of an upstream file must have, or nil when the file is outside the scope.
function lib.luauPath(upstream: string, path: string): string?
	local root, rest = scopeOf(upstream, path)
	if root == nil or rest == nil then
		return nil
	end
	local target = TARGETS[`{upstream}:{root}`]
	return `{target.dir}/{string.gsub(rest, "%.java$", "")}{target.suffix}`
end

-- The key an entry is known by.
function lib.key(upstream: string, path: string): string
	return `{upstream}:{path}`
end

local function sortEntries(entries: { Entry })
	table.sort(entries, function(a, b)
		if a.upstream ~= b.upstream then
			return a.upstream == "Mindustry"
		end
		return a.path < b.path
	end)
end

-- `status` with an entry added, as todo, for each upstream file it doesn't list yet. Returns the new status and the
-- keys of entries that name a file upstream no longer has (the caller decides: after a pin change they go).
function lib.merge(status: Status, upstreamFiles: { [string]: { string } }): (Status, { string })
	local known: { [string]: Entry } = {}
	for _, entry in status.entries do
		known[lib.key(entry.upstream, entry.path)] = entry
	end
	local present: { [string]: boolean } = {}
	local entries: { Entry } = {}
	for upstream, files in upstreamFiles do
		for _, path in files do
			local key = lib.key(upstream, path)
			present[key] = true
			table.insert(entries, known[key] or { upstream = upstream, path = path, status = "todo" })
		end
	end
	local gone: { string } = {}
	for key in known do
		if not present[key] then
			table.insert(gone, key)
		end
	end
	table.sort(gone)
	sortEntries(entries)
	return { mindustry = status.mindustry, arc = status.arc, entries = entries }, gone
end

export type Inputs = {
	-- Every in-scope upstream file, by upstream, or nil when upstream isn't fetched (then completeness isn't checked).
	upstreamFiles: { [string]: { string } }?,
	-- Whether a repository file exists.
	exists: (path: string) -> boolean,
	-- Every Luau file in the repository that says it is derived from upstream: its path, the upstream and upstream
	-- path its header names, and its header's "Changes:" text.
	derived: { Derived },
}

-- Every problem with `status`, as readable lines. Empty means the tracker is consistent.
function lib.check(status: Status, inputs: Inputs): { string }
	local problems: { string } = {}
	local function problem(text: string)
		table.insert(problems, text)
	end

	local seen: { [string]: Entry } = {}
	local statusSet: { [string]: boolean } = {}
	for _, s in lib.STATUSES do
		statusSet[s] = true
	end

	for _, entry in status.entries do
		local key = lib.key(entry.upstream, entry.path)
		if seen[key] then
			problem(`{key}: listed twice`)
		end
		seen[key] = entry
		if lib.SCOPE[entry.upstream] == nil then
			problem(`{key}: unknown upstream "{entry.upstream}"`)
		end
		if not statusSet[entry.status] then
			problem(`{key}: unknown status "{entry.status}"`)
			continue
		end
		local s = entry.status
		if TRANSLATED[s] then
			local expected = lib.luauPath(entry.upstream, entry.path)
			if not entry.luau then
				problem(`{key}: is {s} but names no luau file`)
			elseif not inputs.exists(entry.luau) then
				problem(`{key}: its luau file {entry.luau} doesn't exist`)
			elseif expected and entry.luau ~= expected then
				problem(`{key}: its luau file is {entry.luau}, but upstream's path puts it at {expected}`)
			end
			if entry.also then
				for _, extra in entry.also do
					if not inputs.exists(extra) then
						problem(`{key}: its also file {extra} doesn't exist`)
					end
				end
			end
		end
		if s == "tested" then
			if not entry.tests or #entry.tests == 0 then
				problem(`{key}: is tested but names no tests`)
			else
				for _, test in entry.tests do
					if not inputs.exists(test) then
						problem(`{key}: its test {test} doesn't exist`)
					end
				end
			end
		end
		if s == "replaced" then
			if not entry.by then
				problem(`{key}: is replaced but doesn't say by what`)
			elseif not inputs.exists(entry.by) then
				problem(`{key}: the file replacing it, {entry.by}, doesn't exist`)
			end
		end
		if s == "skip" then
			if not entry.reason then
				problem(`{key}: is skipped without a reason`)
			elseif lib.SKIP_REASONS[entry.reason] == nil then
				problem(`{key}: "{entry.reason}" isn't an allowed skip reason`)
			elseif entry.reason == "unused-arc" and entry.upstream ~= "Arc" then
				problem(`{key}: only an Arc file can be skipped as unused-arc`)
			end
		end
		if (s == "todo" or s == "skip") and (entry.luau or entry.also) then
			problem(`{key}: is {s} but names a luau file`)
		end
	end

	-- Each derived Luau file is the luau (or one of the also files) of a partial, ported or tested entry for
	-- the file its header names.
	for _, d in inputs.derived do
		if d.upstream == "Mindustry" and (d.path == SHADERS or string.sub(d.path, 1, #SHADERS + 1) == `{SHADERS}/`) then
			continue
		end
		local key = lib.key(d.upstream, d.path)
		local entry = seen[key]
		local covered = entry ~= nil and entry.luau == d.luau
		if not covered and entry ~= nil and entry.also ~= nil then
			for _, extra in entry.also do
				if extra == d.luau then
					covered = true
					break
				end
			end
		end
		if not entry then
			problem(`{d.luau}: its header names {key}, which the tracker doesn't list`)
		elseif not TRANSLATED[entry.status] then
			problem(`{d.luau}: its header names {key}, which the tracker has as {entry.status}`)
		elseif not covered then
			problem(`{d.luau}: its header names {key}, whose luau is {entry.luau or "nothing"}`)
		elseif d.changes ~= nil then
			local saysPartial = string.match(d.changes, "^partial:") ~= nil
			if entry.status == "partial" and not saysPartial then
				problem(`{d.luau}: is partial, but its header's Changes doesn't start with "partial:"`)
			elseif entry.status ~= "partial" and saysPartial then
				problem(`{d.luau}: its header says partial, but the tracker has it as {entry.status}`)
			end
		end
	end
	-- And each translated entry's luau file says it derives from that entry's file.
	local byLuau: { [string]: { [string]: boolean } } = {}
	for _, d in inputs.derived do
		byLuau[d.luau] = byLuau[d.luau] or {}
		byLuau[d.luau][lib.key(d.upstream, d.path)] = true
	end
	for _, entry in status.entries do
		if TRANSLATED[entry.status] and entry.luau and inputs.exists(entry.luau) then
			local key = lib.key(entry.upstream, entry.path)
			if not (byLuau[entry.luau] and byLuau[entry.luau][key]) then
				problem(`{key}: its luau file {entry.luau} has no header naming it`)
			end
		end
	end

	-- Completeness, when upstream is fetched: every in-scope file listed, nothing listed that upstream lacks.
	if inputs.upstreamFiles then
		local _, gone = lib.merge(status, inputs.upstreamFiles)
		for _, key in gone do
			problem(`{key}: listed, but upstream has no such file`)
		end
		for upstream, files in inputs.upstreamFiles do
			for _, path in files do
				if not seen[lib.key(upstream, path)] then
					problem(`{lib.key(upstream, path)}: in scope upstream but not listed (run tools/tracker update)`)
				end
			end
		end
	end

	table.sort(problems)
	return problems
end

-- The package an entry is counted under in the report: Mindustry's top-level package, or Arc's; upstream's tests are
-- counted together.
local function package(entry: Entry): string
	local root, rest = scopeOf(entry.upstream, entry.path)
	if root == nil or rest == nil then
		return `{entry.upstream} (outside the scope)`
	end
	local name = TARGETS[`{entry.upstream}:{root}`].name
	if name ~= "" then
		return `{entry.upstream} {name}`
	end
	local top = string.match(rest, "^([^/]+)/") or "(root)"
	return `{entry.upstream} {top}`
end

-- PORT_STATUS.md, generated from `status`.
function lib.report(status: Status): string
	local totals: { [string]: number } = {}
	local byPackage: { [string]: { [string]: number } } = {}
	local packages: { string } = {}
	for _, entry in status.entries do
		totals[entry.status] = (totals[entry.status] or 0) + 1
		local p = package(entry)
		if not byPackage[p] then
			byPackage[p] = {}
			table.insert(packages, p)
		end
		byPackage[p][entry.status] = (byPackage[p][entry.status] or 0) + 1
	end
	table.sort(packages)

	local total = #status.entries
	local settled = total - (totals.todo or 0) - (totals.partial or 0)
	local percent = if total == 0 then 0 else math.floor(settled * 1000 / total) / 10

	local lines = {
		"# Port status",
		"",
		"Generated from `port/status.json` by `lune run tools/tracker report`. Don't edit it by hand.",
		"",
		`Upstream: Mindustry {status.mindustry}, Arc {string.sub(status.arc, 1, 10)}.`,
		"",
		`**{settled} of {total} upstream files settled ({percent}%).** `
			.. `tested {totals.tested or 0}, ported {totals.ported or 0}, replaced {totals.replaced or 0}, `
			.. `skipped {totals.skip or 0}, partial {totals.partial or 0}, to do {totals.todo or 0}.`,
		"",
		"| Package | Files | Tested | Ported | Replaced | Skipped | Partial | To do |",
		"|---|---:|---:|---:|---:|---:|---:|---:|",
	}
	for _, p in packages do
		local c = byPackage[p]
		local n = 0
		for _, count in c do
			n += count
		end
		table.insert(
			lines,
			`| {p} | {n} | {c.tested or 0} | {c.ported or 0} | {c.replaced or 0} | {c.skip or 0} | {c.partial or 0} | `
				.. `{c.todo or 0} |`
		)
	end
	table.insert(lines, "")
	return table.concat(lines, "\n")
end

local function quote(s: string): string
	return '"' .. string.gsub(string.gsub(s, "\\", "\\\\"), '"', '\\"') .. '"'
end

-- port/status.json's text: one entry per line, keys in a fixed order, so a diff shows exactly what changed.
function lib.encode(status: Status): string
	sortEntries(status.entries)
	local out = {
		"{",
		`  "mindustry": {quote(status.mindustry)},`,
		`  "arc": {quote(status.arc)},`,
		'  "entries": [',
	}
	for i, e in status.entries do
		local fields = { `"upstream": {quote(e.upstream)}`, `"path": {quote(e.path)}`, `"status": {quote(e.status)}` }
		if e.luau then
			table.insert(fields, `"luau": {quote(e.luau)}`)
		end
		if e.tests then
			local tests = {}
			for _, t in e.tests do
				table.insert(tests, quote(t))
			end
			table.insert(fields, `"tests": [{table.concat(tests, ", ")}]`)
		end
		if e.also then
			local also = {}
			for _, a in e.also do
				table.insert(also, quote(a))
			end
			table.insert(fields, `"also": [{table.concat(also, ", ")}]`)
		end
		if e.by then
			table.insert(fields, `"by": {quote(e.by)}`)
		end
		if e.reason then
			table.insert(fields, `"reason": {quote(e.reason)}`)
		end
		if e.note then
			table.insert(fields, `"note": {quote(e.note)}`)
		end
		table.insert(out, `    \{{table.concat(fields, ", ")}\}` .. (if i < #status.entries then "," else ""))
	end
	table.insert(out, "  ]")
	table.insert(out, "}")
	table.insert(out, "")
	return table.concat(out, "\n")
end

-- Merges two branches' trackers entry by entry, from the version they both started from, so branches that change
-- different files never conflict (tools/tracker/merge.luau). Returns the merged status and the keys both sides
-- changed differently, which keep `ours`.
function lib.merge3(base: Status, ours: Status, theirs: Status): (Status, { string })
	local function byKey(status: Status): { [string]: Entry }
		local map: { [string]: Entry } = {}
		for _, entry in status.entries do
			map[lib.key(entry.upstream, entry.path)] = entry
		end
		return map
	end
	local function text(entry: Entry?): string
		return if entry then lib.encode({ mindustry = "", arc = "", entries = { entry } }) else ""
	end
	local baseEntries, ourEntries, theirEntries = byKey(base), byKey(ours), byKey(theirs)
	local entries: { Entry } = {}
	local conflicts: { string } = {}
	for key, entry in ourEntries do
		local was, now, other = text(baseEntries[key]), text(entry), text(theirEntries[key])
		if now == was and other ~= was then
			local theirEntry = theirEntries[key]
			if theirEntry then
				table.insert(entries, theirEntry)
			end
		else
			table.insert(entries, entry)
			if other ~= was and other ~= now then
				table.insert(conflicts, key)
			end
		end
	end
	for key, entry in theirEntries do
		if not ourEntries[key] then
			if not baseEntries[key] then
				table.insert(entries, entry)
			elseif text(entry) ~= text(baseEntries[key]) then
				table.insert(conflicts, key)
			end
		end
	end
	table.sort(conflicts)
	sortEntries(entries)
	return { mindustry = ours.mindustry, arc = ours.arc, entries = entries }, conflicts
end

-- The upstream and path a Luau file's header says it derives from, and its "Changes:" text; nil for an original file.
function lib.derivedFrom(text: string): (string?, string?, string?)
	local upstream, path
	for line in string.gmatch(text, "[^\n]+") do
		if not string.match(line, "^%-%-") then
			break
		end
		if upstream then
			return upstream, path, string.match(line, "^%-%- Translated to Luau by .-%. Changes: (.*)$")
		end
		upstream, path = string.match(line, "^%-%- Rodustry: derived from (%a+) (%S+) at ")
	end
	return upstream, path, nil
end

return lib
