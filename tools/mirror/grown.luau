--!strict
-- Rodustry: original file (GPL-3.0).
-- What a side of the game holds, by where it is: all tables that its modules lead to, each counted where it is found first. What only a
-- function's own locals have isn't seen.
--
--   local side = grown.watch("native")       a loader (bench/loader.luau) that is watched
--   local before = grown.count(side)
--   ...
--   grown.print("ana", before, grown.count(side))
local loader = require("../../bench/loader")

local grown = {}

export type Side = { load: (path: string) -> any, files: { [string]: any } }
export type Counts = { [string]: number }

-- How many fields deep a place is named.
local DEEP = 3

function grown.watch(kind: loader.Kind): Side
	local files: { [string]: any } = {}
	return {
		load = loader.new(kind, function(file: string, value: any)
			files[file] = value
		end),
		files = files,
	}
end

-- How many entries the tables at each place have.
function grown.count(side: Side): Counts
	local counts: Counts = {}
	local seen: { [any]: boolean } = {}
	local names = {}
	for file in side.files do
		table.insert(names, file)
	end
	table.sort(names)
	-- Breadth first, so that a thing counts where it is nearest.
	local queue: { any }, places: { string }, depths: { number } = {}, {}, {}
	local function add(value: any, place: string, depth: number)
		if type(value) == "table" and not seen[value] then
			seen[value] = true
			table.insert(queue, value)
			table.insert(places, place)
			table.insert(depths, depth)
		end
	end
	for _, file in names do
		add(side.files[file], (string.gsub(string.gsub(file, "^src/", ""), "%.luau$", "")), 0)
	end
	local at = 1
	while at <= #queue do
		local all, place, depth = queue[at], places[at], depths[at]
		at += 1
		local meta = getmetatable(all)
		if type(meta) == "table" then
			add(meta, place, depth)
		end
		local entries = 1
		local key, value = next(all)
		while key ~= nil do
			entries += 1
			local name = if depth < DEEP
				then `{place}.{if type(key) == "string" then key elseif type(key) == "number" then "#" else "?"}`
				else place
			add(value, name, depth + 1)
			add(key, name, depth + 1)
			if type(value) == "buffer" and not seen[value] then
				seen[value] = true
				counts[name] = (counts[name] or 0) + buffer.len(value) // 16
			end
			key, value = next(all, key)
		end
		counts[place] = (counts[place] or 0) + entries
	end
	return counts
end

-- Prints where there is most more than before.
function grown.print(who: string, before: Counts, now: Counts, most: number?)
	local more, total, was = {}, 0, 0
	for place, count in now do
		total += count
		if count - (before[place] or 0) > 500 then
			table.insert(more, { place = place, count = count, more = count - (before[place] or 0) })
		end
	end
	for _, count in before do
		was += count
	end
	table.sort(more, function(a: any, b: any): boolean
		return a.more > b.more
	end)
	print(`HOLDS {who}: {total // 1000}k entries, {was // 1000}k before`)
	for i = 1, math.min(#more, most or 12) do
		print(`    {more[i].place}: {more[i].count}, {more[i].more} more`)
	end
end

return grown
