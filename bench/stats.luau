--!strict
-- Rodustry: original file (GPL-3.0).
-- The bench's arithmetic: what a run's ticks come to, the run in the middle of several, and a run against the baseline.
local stats = {}

-- What a Roblox server has for a step at 60 a second, in ms.
stats.BUDGET = 1000 / 60
-- The most ticks upstream's server takes at once (Vars.maxDeltaServer).
stats.LONGEST = 4
-- docs/PLAN.md: how many times slower than the baseline is a failure.
stats.LIMIT = 2

export type Run = {
	-- ms per tick, over the ticks that count
	mean: number,
	p95: number,
	worst: number,
	-- the part of those ticks that took longer than the budget, 0 to 1
	over: number,
	-- the slowest tick before those that count
	opening: number,
	-- MB in use by the VM, most at any tick's end
	memory: number,
	-- seconds to make the world
	start: number,
	-- what stands and lives at the end, and the world's hash
	buildings: number,
	units: number,
	hash: string,
	-- ms that the speed test took between the ticks
	speed: number,
}

function stats.mean(values: { number }): number
	local sum = 0
	for _, value in values do
		sum += value
	end
	return sum / #values
end

-- The smallest value that `share` of them (0 to 1) don't pass.
function stats.percentile(values: { number }, share: number): number
	local sorted = table.clone(values)
	table.sort(sorted)
	return sorted[math.max(1, math.ceil(share * #sorted))]
end

function stats.over(values: { number }): number
	local count = 0
	for _, value in values do
		if value > stats.BUDGET then
			count += 1
		end
	end
	return count / #values
end

-- The run whose mean is in the middle, the lower of two. Whole, so that its numbers belong together.
function stats.median(runs: { Run }): Run
	local sorted = table.clone(runs)
	table.sort(sorted, function(a, b)
		return a.mean < b.mean
	end)
	return sorted[(#sorted + 1) // 2]
end

-- What each tick took at least, of two runs of the same ticks.
function stats.least(a: { number }, b: { number }): { number }
	local out = table.create(#a)
	for i, value in a do
		out[i] = math.min(value, b[i])
	end
	return out
end

-- How many times the baseline's time a run took, as if both had been on one machine.
function stats.ratio(run: Run, baseline: Run): number
	return (run.mean / run.speed) / (baseline.mean / baseline.speed)
end

-- What is wrong with a run, or nil.
function stats.problem(run: Run, baseline: Run?): string?
	if baseline == nil then
		return "has no baseline: lune run bench save"
	elseif run.hash ~= baseline.hash then
		return `ended in the world {run.hash}, not the baseline's {baseline.hash}: the game plays another way`
	end
	local ratio = stats.ratio(run, baseline)
	if ratio > stats.LIMIT then
		return string.format("takes %.2f times as long as the baseline", ratio)
	end
	return nil
end

return stats
