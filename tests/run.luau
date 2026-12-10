--!strict
-- Rodustry: original file (GPL-3.0).
-- The test runner, under Lune, from the repository root:
--
--   lune run tests/run                 every spec
--   lune run tests/run Purity Rand     only the specs whose name contains one of these words
--
-- A spec is any tests/**/<Name>.spec.luau. It returns a table of named test functions, and a test fails by erroring
-- (tests/assert.luau has the helpers). Specs are found by name, so a new one needs no line here. Exits non-zero when
-- any test fails, which is what CI's `test` job reads.

local fs = require("@lune/fs")
local process = require("@lune/process")

local filters: { string } = {}
for _, arg in process.args do
	table.insert(filters, arg)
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

local passed, failed = 0, 0
for _, spec in specs do
	local ok, tests = pcall(require, `./{spec}`)
	if not ok then
		failed += 1
		print(`FAIL {spec}: could not load\n    {tests}`)
		continue
	end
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
	end
end

print(`{#specs} specs: {passed} passed, {failed} failed`)
process.exit(if failed == 0 and #specs > 0 then 0 else 1)
