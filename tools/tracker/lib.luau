--!strict
-- Rodustry: original file (GPL-3.0).
-- The port tracker's logic (docs/PLAN.md, M2), pure so tests/Tracker.spec.luau can run it on made-up inputs.
-- port/status.json lists every upstream source file in scope, each with a status:
--
--   todo      not started
--   ported    translated: `luau` names the Luau file, whose header names this upstream file
--   tested    ported, and `tests` names the specs (or parity scenarios) that prove its behavior
--   replaced  its job is done another way in Rodustry: `by` names the file that does it (UI dialogs go to roblox/)
--   skip      not ported, for one of SKIP_REASONS
--
-- tools/tracker/init.luau is the command line around this (update, check, report).

local lib = {}

export type Entry = {
	upstream: string, -- "Mindustry" or "Arc"
	path: string, -- relative to that upstream's repository root
	status: string,
	luau: string?,
	tests: { string }?,
	by: string?,
	reason: string?,
	note: string?,
}

export type Status = {
	mindustry: string,
	arc: string,
	entries: { Entry },
}

lib.STATUSES = { "todo", "ported", "tested", "replaced", "skip" }

-- Why a file may be left unported. Anything else is ported, or replaced by something that does its job.
lib.SKIP_REASONS = {
	["gl-rendering"] = "OpenGL drawing: shaders, batches, framebuffers. src/view and the Roblox renderer do this.",
	["platform"] = "Launchers, Steam, Discord, the updater, crash reporting, OS services.",
	["net-transport"] = "Sockets and wire packets. Roblox remotes carry Rodustry's intents and snapshots.",
	["mod-scripting"] = "JavaScript and Java mods. Rodustry allows data-only mods.",
	["audio-backend"] = "Audio devices and decoding. Roblox plays sounds.",
	["unused-arc"] = "An Arc class nothing Rodustry ports depends on.",
}

-- The upstream files in scope: everything under these folders, for each upstream.
lib.SCOPE = {
	Mindustry = { "core/src/mindustry" },
	Arc = { "arc-core/src/arc" },
}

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
	-- Every Luau file in the repository that says it is derived from upstream: its path, and the upstream and
	-- upstream path its header names.
	derived: { { luau: string, upstream: string, path: string } },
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
		if s == "ported" or s == "tested" then
			if not entry.luau then
				problem(`{key}: is {s} but names no luau file`)
			elseif not inputs.exists(entry.luau) then
				problem(`{key}: its luau file {entry.luau} doesn't exist`)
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
		if (s == "todo" or s == "skip") and entry.luau then
			problem(`{key}: is {s} but names a luau file`)
		end
	end

	-- Each derived Luau file is the luau of a ported or tested entry for the file its header names.
	for _, d in inputs.derived do
		local key = lib.key(d.upstream, d.path)
		local entry = seen[key]
		if not entry then
			problem(`{d.luau}: its header names {key}, which the tracker doesn't list`)
		elseif entry.status ~= "ported" and entry.status ~= "tested" then
			problem(`{d.luau}: its header names {key}, which the tracker has as {entry.status}`)
		elseif entry.luau ~= d.luau then
			problem(`{d.luau}: its header names {key}, whose luau is {entry.luau or "nothing"}`)
		end
	end
	-- And each ported or tested entry's luau file says it derives from that entry's file.
	local byLuau: { [string]: { [string]: boolean } } = {}
	for _, d in inputs.derived do
		byLuau[d.luau] = byLuau[d.luau] or {}
		byLuau[d.luau][lib.key(d.upstream, d.path)] = true
	end
	for _, entry in status.entries do
		if (entry.status == "ported" or entry.status == "tested") and entry.luau and inputs.exists(entry.luau) then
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

-- The package an entry is counted under in the report: Mindustry's top-level package, or Arc's.
local function package(entry: Entry): string
	local root = lib.SCOPE[entry.upstream] and lib.SCOPE[entry.upstream][1] or ""
	local rest = string.sub(entry.path, #root + 2)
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
	local settled = total - (totals.todo or 0)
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
			.. `skipped {totals.skip or 0}, to do {totals.todo or 0}.`,
		"",
		"| Package | Files | Tested | Ported | Replaced | Skipped | To do |",
		"|---|---:|---:|---:|---:|---:|---:|",
	}
	for _, p in packages do
		local c = byPackage[p]
		local n = 0
		for _, count in c do
			n += count
		end
		table.insert(
			lines,
			`| {p} | {n} | {c.tested or 0} | {c.ported or 0} | {c.replaced or 0} | {c.skip or 0} | {c.todo or 0} |`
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

-- The upstream and path a Luau file's header says it derives from, or nil for an original file.
function lib.derivedFrom(text: string): (string?, string?)
	for line in string.gmatch(text, "[^\n]+") do
		if not string.match(line, "^%-%-") then
			return nil, nil
		end
		local upstream, path = string.match(line, "^%-%- Rodustry: derived from (%a+) (%S+) at ")
		if upstream then
			return upstream, path
		end
	end
	return nil, nil
end

return lib
