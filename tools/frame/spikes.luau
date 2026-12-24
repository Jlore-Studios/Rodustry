--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client's longest frames did, for tools/play/client's spikes(name, run): SPIKES=1 FRAME=1 sh tools/play/run.sh <script>. The
-- scenes are in tools/frame/spikes/, and sh tools/frame/spikes.sh plays them (docs/lanes/spikes.md).
--
-- A frame of the game's can wait for Roblox's next one at some places (Breaks.slice and Breaks.rest), and what lies between two of them is a
-- piece. With slices (Pace) none of Roblox's frames is longer than its share and one piece. So a long piece is what a player feels, and
-- this cuts each frame into its pieces, whether it runs in slices or whole, and prints
--
--   frames    what the game took from one of the server's ticks to the next: mean, 99 in 100 within, the longest
--   pieces    the longest of each frame, the same way, and how many are over so many ms
--   by place  between which two places in the code the long ones lie: how many there were, on average, and the longest
--   parts     how many parts were moved and made in one of Roblox's frames, and by what of the world's picture: Roblox takes its time
--             over those after our script, and a frame with many is long
--   whole     with SPIKES=function: what the longest frames of the game did, of however many pieces they are
--   the longest ones, with the places in the code where each began and ended, and what Roblox was told in its frame more than usual
--
-- SPIKES=function puts a clock around every function too, and says of each of the longest which of them took the time, and how much
-- of it went into functions that had not been called before. Its times are longer, so SPIKES=1 says how long something takes.
--
-- What isn't ours stands still (clock.luau): compiling a module, decoding a page of sprites and writing into an image. How many of
-- those a frame had is said, as Roblox has work with them.
--
-- SAVE=<file> writes the frames and the pieces down for spikes/report.luau, which holds runs against each other.
local fs = require("@lune/fs")
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any

local clock = require("./clock")
local stats = require("../../bench/stats")

local spikes = {}

spikes.on = process.env.SPIKES ~= nil
spikes.byFunction = process.env.SPIKES == "function"
-- The profiler with SPIKES=function, and what Roblox was told: tools/frame/client sets them.
spikes.profiler = nil :: any
spikes.told = nil :: { [string]: number }?

-- How many of the longest to print, the milliseconds from which on a piece is worth a look, and how many functions of each.
local ROWS = tonumber(process.env.ROWS) or 8
local LEAST = (tonumber(process.env.LEAST) or 4) / 1000
local FUNCTIONS = 8
local WHOLE = 3
local PLACES = 8

type Used = { name: string, own: number, total: number, calls: number }
type Piece = {
	tick: number,
	took: number,
	from: string,
	to: string,
	used: { Used }?,
	fresh: number?,
	freshCount: number?,
	told: { [string]: number }?,
	made: number?,
}

local listening = false
local title = ""
local tick = 0
local frames: { [number]: number } = {}
local longest: { [number]: number } = {}
local pieces: { Piece } = {}
-- All of them, by where they began and ended.
local places: { [string]: { place: string, took: { number } } } = {}
-- What every function took in a frame, for the longest frames so far.
local wholes: { { tick: number, took: number, used: { Used } } } = {}
local inFrame: { [any]: Used } = {}
-- The piece that runs: its number, when it began and where.
local epoch, began, from = 0, 0, ""
local touched: { any } = {}
-- What Roblox had been told, and the heap, as this one of its frames began, and what it is told in one on average.
local before: { [string]: number } = {}
local heap = 0
local firstOfFrame = 1
local sum: { [string]: number } = {}
-- What is told of parts, by name, in each of Roblox's frames in which there was any, and how many frames there were.
local parts: { [string]: { number } } = {}
local stops = 0
-- How many levels the world's picture had, each time it was shown.
local heights: { number } = {}
-- The frames that moved the most, and what was told of parts in them.
local fullest: { { tick: number, moved: number, told: { [string]: number } } } = {}
local FULLEST = 5

local function open(place: string)
	epoch += 1
	table.clear(touched)
	from = place
end

-- Each call that is over (bench/Profiler).
local function heard(row: any, started: number, took: number, own: number)
	if row.epoch ~= epoch then
		row.epoch = epoch
		row.pieceOwn, row.pieceTotal, row.pieceCalls = 0, 0, 0
		row.new = row.ever == nil
		row.ever = true
		table.insert(touched, row)
	end
	row.pieceOwn += own
	row.pieceCalls += 1
	local whole = inFrame[row]
	if whole == nil then
		whole = { name = row.name, own = 0, total = 0, calls = 0 }
		inFrame[row] = whole
	end
	whole.own += own
	whole.calls += 1
	if row.depth == 0 then
		whole.total += took
		if started >= began then
			row.pieceTotal += took
		end
	end
end

-- One of the server's ticks is over: keeps what its frame did, if it is among the longest.
local function keepWhole()
	local took = frames[tick]
	if spikes.byFunction and took ~= nil then
		local used = {}
		for _, one in inFrame do
			table.insert(used, one)
		end
		table.insert(wholes, { tick = tick, took = took, used = used })
		table.sort(wholes, function(a, b): boolean
			return a.took > b.took
		end)
		wholes[WHOLE + 1] = nil
	end
	table.clear(inFrame)
end

local function close(place: string, at: number)
	local took = at - began
	if not listening then
		return
	end
	frames[tick] = (frames[tick] or 0) + took
	longest[tick] = math.max(longest[tick] or 0, took)
	local key = `{from} to {place}`
	local known = places[key]
	if known == nil then
		known = { place = key, took = {} }
		places[key] = known
	end
	table.insert(known.took, took)
	if took < LEAST then
		return
	end
	local piece: Piece = { tick = tick, took = took, from = from, to = place }
	if spikes.byFunction then
		local used: { Used } = {}
		local fresh, count = 0, 0
		for _, row in touched do
			if row.new then
				fresh += row.pieceOwn
				count += 1
			end
			if row.pieceOwn > took * 0.03 or row.pieceTotal > took * 0.12 then
				table.insert(used, {
					name = row.name,
					own = row.pieceOwn,
					total = row.pieceTotal,
					calls = row.pieceCalls,
				})
			end
		end
		piece.used, piece.fresh, piece.freshCount = used, fresh, count
	end
	table.insert(pieces, piece)
end

-- A place where the frame could wait.
function spikes.cut(place: string)
	if spikes.on then
		local at = clock.now()
		clock.outside(function()
			close(place, at)
			open(place)
		end)
		began = clock.now()
	end
end

-- One of Roblox's frames begins, in so many of the server's ticks.
function spikes.start(at: number)
	if not spikes.on then
		return
	end
	clock.outside(function()
		if at ~= tick then
			keepWhole()
		end
		tick = at
		firstOfFrame = #pieces + 1
		if spikes.told ~= nil then
			before = table.clone(spikes.told)
		end
		heap = collectgarbage("count")
		open("the frame's beginning")
	end)
	began = clock.now()
end

-- And is over.
function spikes.stop()
	if not spikes.on then
		return
	end
	local at = clock.now()
	clock.outside(function()
		close("the frame's end", at)
		if not listening then
			return
		end
		local made = collectgarbage("count") - heap
		local more: { [string]: number } = {}
		stops += 1
		if spikes.told ~= nil then
			for name, count in spikes.told do
				local now = count - (before[name] or 0)
				if now > 0 then
					more[name] = now
					sum[name] = (sum[name] or 0) + now
					if string.find(name, "^parts moved") ~= nil or string.find(name, "^new Part") ~= nil then
						local all = parts[name] or {}
						parts[name] = all
						table.insert(all, now)
					end
				end
			end
		end
		table.insert(fullest, { tick = tick, moved = more["parts moved"] or 0, told = more })
		table.sort(fullest, function(a, b): boolean
			return if a.moved ~= b.moved then a.moved > b.moved else a.tick < b.tick
		end)
		fullest[FULLEST + 1] = nil
		for i = firstOfFrame, #pieces do
			pieces[i].told, pieces[i].made = more, made
		end
		firstOfFrame = #pieces + 1
	end)
end

-- Says of what a module's functions tell Roblox of parts that it was them: `what` is by the function's name.
function spikes.watch(module: any, what: { [string]: string })
	local told = spikes.told
	if not spikes.on or told == nil then
		return
	end
	for name, cause in what do
		local own = module[name]
		module[name] = function(...: any): ...any
			local moved, made = told["parts moved"] or 0, told["new Part"] or 0
			local results = table.pack(own(...))
			moved, made = (told["parts moved"] or 0) - moved, (told["new Part"] or 0) - made
			if moved > 0 then
				told[`parts moved by {cause}`] = (told[`parts moved by {cause}`] or 0) + moved
			end
			if made > 0 then
				told[`new Part by {cause}`] = (told[`new Part by {cause}`] or 0) + made
			end
			return table.unpack(results, 1, results.n)
		end
	end
end

-- How many levels a picture of the world has. Each lies 0.03 studs over the one before, so many of them show at the picture's edge.
function spikes.height(levels: number)
	if listening then
		table.insert(heights, levels)
	end
end

function spikes.begin(name: string)
	title = name
	table.clear(frames)
	table.clear(longest)
	table.clear(pieces)
	table.clear(places)
	table.clear(sum)
	table.clear(parts)
	table.clear(fullest)
	table.clear(heights)
	stops = 0
	table.clear(wholes)
	table.clear(inFrame)
	listening = true
	if spikes.profiler ~= nil then
		spikes.profiler.heard = heard
	end
end

local function line(name: string, values: { number })
	local over = {}
	for _, limit in { 4, 8, 16 } do
		local count = 0
		for _, value in values do
			if value * 1000 > limit then
				count += 1
			end
		end
		table.insert(over, `{count} over {limit}`)
	end
	print(
		string.format(
			"  %-7s %6.2f ms on average, 95 in 100 within %6.2f, 99 within %6.2f, the longest %6.2f; %s",
			name,
			stats.mean(values) * 1000,
			stats.percentile(values, 0.95) * 1000,
			stats.percentile(values, 0.99) * 1000,
			stats.percentile(values, 1) * 1000,
			table.concat(over, ", ")
		)
	)
end

-- What it did, by function: those that hold most of it, from the outermost in, and those whose own time is the longest.
local function printUsed(piece: { took: number, used: { Used }?, fresh: number?, freshCount: number? })
	local used = piece.used :: { Used }
	table.sort(used, function(a: Used, b: Used): boolean
		return if a.total ~= b.total then a.total > b.total else a.name < b.name
	end)
	local chain = {}
	for _, one in used do
		if one.total > piece.took * 0.12 and #chain < FUNCTIONS * 2 then
			table.insert(chain, string.format("%s %.1f", one.name, one.total * 1000))
		end
	end
	print(`      in {table.concat(chain, ", ")}`)
	table.sort(used, function(a: Used, b: Used): boolean
		return if a.own ~= b.own then a.own > b.own else a.name < b.name
	end)
	local own = {}
	for i = 1, math.min(FUNCTIONS, #used) do
		local one = used[i]
		if one.own > piece.took * 0.03 then
			table.insert(own, string.format("%s %.1f (%d)", one.name, one.own * 1000, one.calls))
		end
	end
	print(`      by {table.concat(own, ", ")}`)
	if (piece.freshCount or 0) > 3 then
		print(
			string.format(
				"      %d functions for the first time, %.1f ms of their own",
				piece.freshCount :: number,
				(piece.fresh :: number) * 1000
			)
		)
	end
end

function spikes.finish()
	listening = false
	local whole, most = {}, {}
	for at, took in frames do
		table.insert(whole, took)
		table.insert(most, longest[at])
	end
	print(`{title}: {#whole} frames`)
	line("frames", whole)
	line("pieces", most)
	if #heights > 0 then
		print(
			string.format(
				"  levels  the world's picture has %d at first, %d at the end, %d in the middle one, %d at most",
				heights[1],
				heights[#heights],
				stats.percentile(heights, 0.5),
				stats.percentile(heights, 1)
			)
		)
	end
	local names = {}
	for name in parts do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local all = parts[name]
		for _ = #all + 1, stops do
			table.insert(all, 0)
		end
		print(
			string.format(
				"  parts   %-34s %6.1f a frame, 95 in 100 within %4d, 99 within %4d, the most %4d",
				name,
				stats.mean(all),
				stats.percentile(all, 0.95),
				stats.percentile(all, 0.99),
				stats.percentile(all, 1)
			)
		)
	end
	for _, one in fullest do
		local all = {}
		for name, count in one.told do
			if name ~= "parts moved" and parts[name] ~= nil then
				table.insert(all, `{name} {count}`)
			end
		end
		table.sort(all)
		print(`    {one.moved} parts moved at {one.tick}: {table.concat(all, ", ")}`)
	end
	local long = {}
	for _, one in places do
		table.sort(one.took)
		if one.took[#one.took] >= LEAST then
			table.insert(long, one)
		end
	end
	table.sort(long, function(a, b): boolean
		local x, y = a.took[#a.took], b.took[#b.took]
		return if x ~= y then x > y else a.place < b.place
	end)
	for i = 1, math.min(PLACES, #long) do
		local one = long[i]
		print(
			string.format(
				"    %4d times %6.2f ms, 95 in 100 within %6.2f, the longest %6.2f, from %s",
				#one.took,
				stats.mean(one.took) * 1000,
				stats.percentile(one.took, 0.95) * 1000,
				one.took[#one.took] * 1000,
				one.place
			)
		)
	end
	keepWhole()
	for _, one in wholes do
		print(string.format("  %6.2f ms in all at %d", one.took * 1000, one.tick))
		printUsed(one)
	end
	table.sort(pieces, function(a: Piece, b: Piece): boolean
		return if a.took ~= b.took then a.took > b.took else a.tick < b.tick
	end)
	for i = 1, math.min(ROWS, #pieces) do
		local piece = pieces[i]
		print(
			string.format(
				"  %6.2f ms at %d, from %s to %s, %+.0f KB",
				piece.took * 1000,
				piece.tick,
				piece.from,
				piece.to,
				piece.made or 0
			)
		)
		if piece.used ~= nil then
			printUsed(piece)
		end
		local more = {}
		for name, count in piece.told or {} do
			local usual = (sum[name] - count) / math.max(1, #whole - 1)
			if
				count > usual * 3 + 2
				and (string.find(name, "^new ") ~= nil or string.find(name, "Image:", 1, true) ~= nil or count > 60)
			then
				table.insert(more, `{name} {count}`)
			end
		end
		if #more > 0 then
			table.sort(more)
			print(`      Roblox was told: {table.concat(more, ", ")}`)
		end
	end
	local save = process.env.SAVE
	if save ~= nil then
		local rows = {}
		for at, took in frames do
			table.insert(rows, { tick = at, took = took, longest = longest[at] })
		end
		table.sort(rows, function(a, b)
			return a.tick < b.tick
		end)
		local kept = {}
		for i = 1, #pieces do
			local piece = pieces[i]
			table.insert(kept, { tick = piece.tick, took = piece.took, from = piece.from, to = piece.to })
		end
		local all = if fs.isFile(save) then serde.decode("json", fs.readFile(save)) else {}
		table.insert(all, { name = title, frames = rows, pieces = kept })
		fs.writeFile(save, serde.encode("json", all))
	end
end

return spikes
