--!strict
-- Rodustry: original file (GPL-3.0).
-- The content data's command line (docs/PLAN.md, M4), run from the repository root:
--
--   lune run tools/content generate   write src/core/content/data/<type>.luau, and what it has in src/core/content/parts, from
--                                     data/upstream/content/constructed
--   lune run tools/content check      fail if a data module isn't what generate writes (CI's content job)
--   lune run tools/content parity     the content check (parity.luau): the port's content after init against upstream's
--                                     (--suggest: the pending strings that would cover its failures, to judge)

local fs = require("@lune/fs")
local process = require("@lune/process")

local lib = require("@self/lib")

local SOURCE = "data/upstream/content/constructed"
local TARGET = "src/core/content/data"
local PARTS = "src/core/content/parts"

-- Each dump file and the module it makes, by module path.
local function build(): { [string]: string }
	local out = {}
	for _, file in fs.readDir(SOURCE) do
		if string.match(file, "%.json$") then
			local name = string.gsub(file, "%.json$", "")
			local module, parts = lib.modules(file, fs.readFile(`{SOURCE}/{file}`))
			out[`{TARGET}/{name}.luau`] = module
			for part, text in parts do
				out[`{PARTS}/{part}.luau`] = text
			end
		end
	end
	return out
end

local command = process.args[1]
if command == "generate" then
	local built = build()
	for _, folder in { TARGET, PARTS } do
		if not fs.isDir(folder) then
			fs.writeDir(folder)
		end
	end
	for path, text in built do
		fs.writeFile(path, text)
	end
	for _, file in fs.readDir(PARTS) do
		if built[`{PARTS}/{file}`] == nil then
			fs.removeFile(`{PARTS}/{file}`)
		end
	end
	print(`content: wrote {TARGET}`)
elseif command == "check" then
	local stale = {}
	local built = build()
	for path, text in built do
		if not fs.isFile(path) or fs.readFile(path) ~= text then
			table.insert(stale, path)
		end
	end
	for _, folder in { TARGET, PARTS } do
		for _, file in fs.readDir(folder) do
			if built[`{folder}/{file}`] == nil then
				table.insert(stale, `{folder}/{file} (no dump makes it)`)
			end
		end
	end
	table.sort(stale)
	if #stale > 0 then
		print("content: these data modules aren't what `lune run tools/content generate` writes:")
		for _, path in stale do
			print("  " .. path)
		end
		process.exit(1)
	end
	print("content: data modules current")
elseif command == "parity" then
	local parity = require("@self/parity")
	local result = parity.check()
	-- Group the failures by type and field, the way a pending string would name them.
	local groups: { [string]: { string } } = {}
	local order = {}
	for _, m in result.failures do
		local key = if m.field ~= nil then `{m.type}.{m.field}` else m.type
		if groups[key] == nil then
			groups[key] = {}
			table.insert(order, key)
		end
		table.insert(groups[key], `{m.ref}: {m.why}`)
	end
	table.sort(order)
	for _, key in order do
		local list = groups[key]
		print(`{key}: {#list} mismatched`)
		for i = 1, math.min(#list, 3) do
			print("  " .. list[i])
		end
	end
	for _, key in result.stale do
		print(`stale pending: {key}`)
	end
	if process.args[2] == "--suggest" then
		-- The pending strings that would cover the failures: a stand-in's class, a field of a type.
		local suggest: { [string]: boolean } = {}
		for _, m in result.failures do
			suggest[if m.field ~= nil then `{m.type}.{m.field}` else `{m.type}:{m.class}`] = true
		end
		local list = {}
		for key in suggest do
			table.insert(list, key)
		end
		table.sort(list)
		for _, key in list do
			print(`suggest: "{key}",`)
		end
	end
	print(
		`content parity: {result.compared} entries compared, {result.covered} mismatches pending, `
			.. `{#result.failures} failures, {#result.stale} stale`
	)
	if #result.failures > 0 or #result.stale > 0 then
		process.exit(1)
	end
else
	print("usage: lune run tools/content generate|check|parity")
	process.exit(2)
end
