--!strict
-- Rodustry: original file (GPL-3.0).
-- Writes a scenario that fuzz.luau or fights.luau made up to its file.
local fs = require("@lune/fs")

type Object = { [string]: any }

local writing = {}

-- A config of null, which clears one.
local NULL = table.freeze({})
writing.NULL = NULL

local function words(text: string): { string }
	return string.split(text, " ")
end

-- Upstream's order, which Java gives a unit its statuses in.
local STATUSES: { [string]: number } = {}
for i, name in
	words(
		"burning freezing unmoving slow fast wet muddy melting sapped electrified spore-slowed tarred overdrive overclock shielded boss shocked blasted corroded disarmed invincible dynamic"
	)
do
	STATUSES[name] = i
end

-- A scenario as people write one: a record to a line.
local function show(v: any): string
	if v == NULL then
		return "null"
	elseif type(v) ~= "table" then
		return if type(v) == "string" then string.format("%q", v):gsub("\\\n", "\\n") else tostring(v)
	elseif #v > 0 then
		local parts = {}
		for i, one in v do
			parts[i] = show(one)
		end
		return "[" .. table.concat(parts, ", ") .. "]"
	end
	if next(v) == nil then
		return "[]"
	end
	local keys, parts = {}, {}
	for key in v do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		local i, j = STATUSES[a], STATUSES[b]
		return if i and j then i < j else a < b
	end)
	for i, key in keys do
		parts[i] = `"{key}": {show(v[key])}`
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

local ORDER = words("about map sector rules seed blocks cores units actions step clock ticks sample metrics probe")
function writing.write(path: string, scenario: Object)
	local lines = {}
	for _, key in ORDER do
		local v = scenario[key]
		if v == nil then
			continue
		elseif key == "blocks" or key == "cores" or key == "units" or key == "actions" then
			local records = {}
			for i, record in v do
				records[i] = "    " .. show(record)
			end
			table.insert(
				lines,
				if #records == 0 then `  "{key}": []` else `  "{key}": [\n{table.concat(records, ",\n")}\n  ]`
			)
		else
			table.insert(lines, `  "{key}": {show(v)}`)
		end
	end
	fs.writeFile(path, "{\n" .. table.concat(lines, ",\n") .. "\n}\n")
end

return writing
