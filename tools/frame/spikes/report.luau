--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs of tools/frame/spikes.luau held against each other, from the files that SAVE=<file> wrote:
--
--   lune run tools/frame/spikes/report before.json after.json
--
-- A file can hold several runs of a scene, as each adds to it. For every scene it prints the middle of the runs, with the least and the
-- most, for each file: what a frame takes, and the longest piece of one, on average and for the 1 in 100 longest.
local fs = require("@lune/fs")
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any

local stats = require("../../../bench/stats")

type Run = { name: string, frames: { { took: number, longest: number } } }

local MEASURES: { { any } } = {
	{ "frame, mean", "took", nil },
	{ "frame, 99 in 100", "took", 0.99 },
	{ "frame, longest", "took", 1 },
	{ "piece, mean", "longest", nil },
	{ "piece, 95 in 100", "longest", 0.95 },
	{ "piece, 99 in 100", "longest", 0.99 },
	{ "piece, longest", "longest", 1 },
}

local files: { { [string]: { Run } } } = {}
local names: { string } = {}
for _, path in process.args do
	local runs: { [string]: { Run } } = {}
	for _, run in serde.decode("json", fs.readFile(path)) :: { Run } do
		if runs[run.name] == nil then
			runs[run.name] = {}
			if table.find(names, run.name) == nil then
				table.insert(names, run.name)
			end
		end
		table.insert(runs[run.name], run)
	end
	table.insert(files, runs)
end

for _, name in names do
	print(name)
	for _, measure in MEASURES do
		local columns = {}
		for _, runs in files do
			local values: { number } = {}
			for _, run in runs[name] or {} do
				local all: { number } = {}
				for _, frame in run.frames do
					table.insert(all, (frame :: any)[measure[2]] * 1000)
				end
				table.insert(values, if measure[3] == nil then stats.mean(all) else stats.percentile(all, measure[3]))
			end
			table.sort(values)
			table.insert(
				columns,
				if #values == 0
					then "-"
					else string.format(
						"%6.2f (%.2f to %.2f)",
						values[math.ceil(#values / 2)],
						values[1],
						values[#values]
					)
			)
		end
		print(string.format("  %-18s %s", measure[1], table.concat(columns, "   ")))
	end
end
