--!strict
-- Rodustry: original file (GPL-3.0).
-- What a run of the states (States) came to: its text, its lines for a file, and two of them side by side. Pure, so that the place and
-- `lune run tools/states/compare` read the same.
--
--   Results.text(result, encode)      the tables, and after them the lines that `read` takes: STATES and a JSON text each
--   Results.read(text, decode)        a result again, from such a text with whatever else is around the lines, as a log has it
--   Results.compare(a, b)             what is better, worse, or can't be told from b, by state
--   Results.sides(result)             the two halves of a run that switched a flag, or nil
local Results = {}

-- What each round has of a state, in the order of a row's numbers. `less` is what is better, and `ms` says that it is a time, which is
-- in pulses too.
Results.COLUMNS = {
	{ name = "fps", less = false, ms = false },
	{ name = "frame", less = true, ms = true },
	{ name = "p99", less = true, ms = true },
	{ name = "worst", less = true, ms = true },
	{ name = "script", less = true, ms = true },
	{ name = "script99", less = true, ms = true },
	{ name = "cpu", less = true, ms = true },
	{ name = "gpu", less = true, ms = true },
	{ name = "pulse", less = true, ms = true },
	{ name = "draws", less = true, ms = false },
	{ name = "guis", less = true, ms = false },
	{ name = "instances", less = true, ms = false },
}
local PULSE = 9
-- What two results are held to each other by. The frames a second are the frame's time again, and the worst frame of a few seconds is
-- chance.
Results.COMPARED = { "frame", "p99", "script", "script99", "cpu", "gpu", "cost" }
-- A frame that is longer than that is late, in ms, and so many of a round's are kept, the longest.
Results.LATE, Results.KEPT = 25, 12
-- A difference counts if chance alone would have it in fewer than so many of a hundred pairs of runs, and if it is no smaller than this share.
Results.CHANCE = 0.03
Results.LEAST = 0.03

export type Row = {
	state: string,
	variant: string,
	first: { number }?,
	rounds: { { number } },
	-- What a frame cost beside what was burned in it, and the pulse, both in ms: one of each round that burned. None for what happens once.
	costs: { { number } }?,
	-- The frames that were late, of every round: which round, when in it, in seconds, how long, and the script's part, both in ms.
	slow: { { number } }?,
}
export type Result = {
	-- What was run and where: texts and numbers for a reader.
	about: { [string]: any },
	rows: { Row },
	-- What couldn't be played, and why.
	failed: { string },
}
export type Verdict = {
	state: string,
	column: string,
	verdict: "better" | "worse" | "can't tell",
	-- The middles, in ms, and by how much the second is above the first, as a share, in ms and in pulses.
	before: number,
	after: number,
	more: number,
	morePulses: number,
}

-- The value that so large a part of a sorted list is within, between two of them if need be.
local function at(sorted: { number }, share: number): number
	local place = 1 + (#sorted - 1) * share
	local low = math.floor(place)
	local below, above = sorted[low], sorted[math.min(low + 1, #sorted)]
	return below + (above - below) * (place - low)
end

-- The middle, and between what the middle half is: the spread.
function Results.spread(values: { number }): (number, number, number)
	local sorted = table.clone(values)
	table.sort(sorted)
	return at(sorted, 0.5), at(sorted, 0.25), at(sorted, 0.75)
end

-- How likely two lists of numbers are that far apart, or farther, if there is no difference: the exact rank test of Mann, Whitney and Wilcoxon,
-- to both sides. It asks nothing of how the numbers are spread, and one wild round counts as one. 1 for a list that is empty.
function Results.chance(a: { number }, b: { number }): number
	local all: { { value: number, first: boolean } } = {}
	for _, value in a do
		table.insert(all, { value = value, first = true })
	end
	for _, value in b do
		table.insert(all, { value = value, first = false })
	end
	table.sort(all, function(one, other): boolean
		return one.value < other.value
	end)
	-- Ranks twice as large, since those that are equal share the middle of theirs. ways[k + 1][s]: how many choices of k have the sum s.
	local ranks: { number }, own = {}, 0
	local from = 1
	while from <= #all do
		local to = from
		while to < #all and all[to + 1].value == all[from].value do
			to += 1
		end
		for i = from, to do
			ranks[i] = from + to
			own += if all[i].first then from + to else 0
		end
		from = to + 1
	end
	local ways: { { [number]: number } } = {}
	for k = 1, #a + 1 do
		ways[k] = {}
	end
	ways[1][0] = 1
	for i, rank in ranks do
		for k = math.min(i, #a), 1, -1 do
			-- Not in the order of anything: they are only added up.
			for sum, count in ways[k] do
				ways[k + 1][sum + rank] = (ways[k + 1][sum + rank] or 0) + count
			end
		end
	end
	local middle = #a * (#all + 1)
	local far, total = 0, 0
	for sum, count in ways[#a + 1] do
		total += count
		far += if math.abs(sum - middle) >= math.abs(own - middle) then count else 0
	end
	return far / total
end

-- Nil for what a frame costs, which has rounds of its own.
local function indexOf(name: string): number?
	if name == "cost" then
		return nil
	end
	for i, column in Results.COLUMNS do
		if column.name == name then
			return i
		end
	end
	error(`no column "{name}"`)
end

-- A column's numbers, one of each round, and those in pulses.
local function numbers(row: Row, column: number?): ({ number }, { number })
	local plain, pulses = {}, {}
	if column == nil then
		for i, one in row.costs or {} :: { { number } } do
			plain[i], pulses[i] = one[1], if one[2] > 0 then one[1] / one[2] else 0
		end
		return plain, pulses
	end
	for i, round in row.rounds do
		plain[i] = round[column]
		pulses[i] = if round[PULSE] > 0 then round[column] / round[PULSE] else 0
	end
	return plain, pulses
end

local function verdict(before: { number }, after: { number }): (number, number)
	local a, b = Results.spread(before), Results.spread(after)
	local more = if a > 0 then b / a - 1 else 0
	local told = math.abs(more) >= Results.LEAST and Results.chance(before, after) <= Results.CHANCE
	return more, if told then math.sign(more) else 0
end

-- b after a. Better or worse only if both the times and the times in pulses say so: a computer that was slower in one of the runs has
-- longer frames in it and longer pulses alike, and a frame that waits for the screen stays as long whatever a pulse takes.
function Results.compare(a: { Row }, b: { Row }): { Verdict }
	local out: { Verdict } = {}
	for _, before in a do
		for _, after in b do
			if after.state ~= before.state or #before.rounds == 0 or #after.rounds == 0 then
				continue
			end
			for _, name in Results.COMPARED do
				local column = indexOf(name)
				local plainA, pulsesA = numbers(before, column)
				local plainB, pulsesB = numbers(after, column)
				if #plainA == 0 or #plainB == 0 then
					continue
				end
				local more, sign = verdict(plainA, plainB)
				local morePulses, signPulses = verdict(pulsesA, pulsesB)
				table.insert(
					out,
					{
						state = before.state,
						column = name,
						verdict = if sign == 0 or sign ~= signPulses
							then "can't tell"
							elseif sign < 0 then "better"
							else "worse",
						before = (Results.spread(plainA)),
						after = (Results.spread(plainB)),
						more = more,
						morePulses = morePulses,
					} :: Verdict
				)
			end
		end
	end
	return out
end

function Results.sides(result: Result): ({ Row }?, { Row }?)
	local a, b = {}, {}
	for _, row in result.rows do
		table.insert(if row.variant == "b" then b else a, row)
	end
	if #b == 0 then
		return nil, nil
	end
	return a, b
end

local function grid(out: { string }, head: { string }, lines: { { string } })
	table.insert(out, `| {table.concat(head, " | ")} |`)
	table.insert(out, "|" .. string.rep("---|", #head))
	for _, line in lines do
		table.insert(out, `| {table.concat(line, " | ")} |`)
	end
	table.insert(out, "")
end

-- What a frame of the place without the game cost, if that was played.
local function emptyOf(rows: { Row }): number?
	for _, row in rows do
		if row.state == "empty" and row.costs ~= nil and #row.costs > 0 then
			return (Results.spread((numbers(row))))
		end
	end
	return nil
end

-- The late frames of a round, the longest of them, in the order they came.
function Results.late(slow: { { number } }, round: number, frames: { number }, scripts: { number })
	local own: { { number } }, when = {}, 0
	for i, ms in frames do
		if ms > Results.LATE then
			table.insert(
				own,
				{ round, math.round(when) / 1000, math.round(ms * 10) / 10, math.round(scripts[i] * 10) / 10 }
			)
		end
		when += ms
	end
	table.sort(own, function(a, b): boolean
		return if a[3] ~= b[3] then a[3] > b[3] else a[2] < b[2]
	end)
	for i = #own, Results.KEPT + 1, -1 do
		own[i] = nil
	end
	table.sort(own, function(a, b): boolean
		return a[2] < b[2]
	end)
	table.move(own, 1, #own, #slow + 1, slow)
end

local function percent(share: number): string
	return string.format("%+.0f%%", share * 100)
end

-- One line for each state, with a word for each number.
function Results.versus(verdicts: { Verdict }): string
	local out, lines = {}, {}
	local head = { "state" }
	for i, name in Results.COMPARED do
		head[i + 1] = name
	end
	for _, one in verdicts do
		if one.column == Results.COMPARED[1] then
			table.insert(lines, { one.state })
		end
		table.insert(
			lines[#lines],
			string.format(
				"%s: %.2f to %.2f (%s, in pulses %s)",
				one.verdict,
				one.before,
				one.after,
				percent(one.more),
				percent(one.morePulses)
			)
		)
	end
	grid(out, head, lines)
	return table.concat(out, "\n")
end

-- "16.7 (16.6 to 17.1)"
local function shown(values: { number }, places: number): string
	local middle, low, high = Results.spread(values)
	local form = `%.{places}f`
	return string.format(`{form} ({form} to {form})`, middle, low, high)
end

function Results.lines(result: Result, encode: (value: any) -> string): { string }
	local out = { "STATES " .. encode({ about = result.about, failed = result.failed }) }
	for _, row in result.rows do
		table.insert(out, "STATES " .. encode(row))
	end
	return out
end

function Results.text(result: Result, encode: (value: any) -> string): string
	local out: { string } = {}
	local names: { string } = {}
	for name in result.about do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		table.insert(out, `{name}: {result.about[name]}`)
	end
	for _, why in result.failed do
		table.insert(out, `FAILED {why}`)
	end
	table.insert(out, "")
	local flagged = Results.sides(result) ~= nil
	local function named(row: Row): string
		return if flagged then `{row.state} [{row.variant}]` else row.state
	end
	local head, lines = { "state" }, {}
	local pulseHead, pulseLines = { "state, in pulses" }, {}
	local empty = emptyOf(result.rows)
	for _, row in result.rows do
		if #row.rounds == 0 then
			continue
		end
		local line, pulseLine = { named(row) }, { named(row) }
		for i, column in Results.COLUMNS do
			local plain, pulses = numbers(row, i)
			table.insert(line, shown(plain, if column.ms then 2 elseif column.name == "fps" then 1 else 0))
			if column.ms and i ~= PULSE then
				table.insert(pulseLine, shown(pulses, 2))
			end
		end
		local costs, costsPulses = numbers(row)
		table.insert(line, if #costs > 0 then shown(costs, 1) else "")
		table.insert(pulseLine, if #costs > 0 then shown(costsPulses, 1) else "")
		table.insert(
			line,
			if #costs > 0
					and empty ~= nil
					and row.state ~= "empty"
				then string.format("%.1f", (Results.spread(costs)) - empty)
				else ""
		)
		-- The first time in this game that it was seen, which has the longest frames and is in no middle.
		table.insert(line, if row.first ~= nil then string.format("%.0f", row.first[4]) else "")
		table.insert(lines, line)
		table.insert(pulseLines, pulseLine)
	end
	for i, column in Results.COLUMNS do
		table.insert(head, column.name)
		if column.ms and i ~= PULSE then
			table.insert(pulseHead, column.name)
		end
	end
	table.insert(head, `cost (burn {result.about.burn or 20})`)
	table.insert(head, "over empty")
	table.insert(pulseHead, "cost")
	table.insert(head, "worst, first time")
	grid(out, head, lines)
	grid(out, pulseHead, pulseLines)
	local lates: { { string } } = {}
	for _, row in result.rows do
		local rounds: { [number]: { string } }, last = {}, 0
		for _, one in row.slow or {} :: { { number } } do
			rounds[one[1]] = rounds[one[1]] or {}
			table.insert(rounds[one[1]], string.format("%.2f s: %.0f (%.0f)", one[2], one[3], one[4]))
			last = math.max(last, one[1])
		end
		for round = 0, last do
			if rounds[round] ~= nil then
				table.insert(lates, { named(row), tostring(round), table.concat(rounds[round], ", ") })
			end
		end
	end
	if #lates > 0 then
		grid(out, { "state", "round", `frames over {Results.LATE} ms: when, how long (our script)` }, lates)
	end
	local a, b = Results.sides(result)
	if a ~= nil and b ~= nil then
		table.insert(out, "b after a:")
		table.insert(out, "")
		table.insert(out, Results.versus(Results.compare(a, b)))
	end
	for _, line in Results.lines(result, encode) do
		table.insert(out, line)
	end
	return table.concat(out, "\n")
end

-- The last result in the text, if there are more.
function Results.read(text: string, decode: (text: string) -> any): Result
	local result: Result? = nil
	for line in string.gmatch(text, "[^\r\n]+") do
		local json = string.match(line, "STATES (%b{})")
		if json == nil then
			continue
		end
		local value = decode(json)
		if value.about ~= nil then
			result = { about = value.about, failed = value.failed or {}, rows = {} }
		elseif result ~= nil then
			table.insert(result.rows, value)
		end
	end
	return assert(result, "no line of a result in it: they begin with STATES")
end

-- A round's numbers, from its frames, all in ms.
function Results.round(
	frames: { number },
	scripts: { number },
	sums: { cpu: number, gpu: number, draws: number, guis: number, instances: number },
	pulses: { number }
): { number }
	local n, all, script = #frames, 0, 0
	for i, ms in frames do
		all += ms
		script += scripts[i]
	end
	local sorted, sortedScripts = table.clone(frames), table.clone(scripts)
	table.sort(sorted)
	table.sort(sortedScripts)
	local ninetyNine = math.ceil(n * 0.99)
	local row = {
		1000 * n / all,
		all / n,
		sorted[ninetyNine],
		sorted[n],
		script / n,
		sortedScripts[ninetyNine],
		sums.cpu / n,
		sums.gpu / n,
		(Results.spread(pulses)),
		sums.draws / n,
		sums.guis / n,
		sums.instances / n,
	}
	for i, value in row do
		-- As exact as anybody reads them, and no longer in a log.
		row[i] = math.round(value * 1000) / 1000
	end
	return row
end

return Results
