--!strict
-- Rodustry: original file (GPL-3.0).
-- The first minutes after something comes into view, second by second, for a script's minute(name, seconds) (tools/play/client), with
-- `FRAME=1 FPS=real PACE=6 SLOW=1`: each frame lasts as long as it would on the player's computer (device.luau), so work that has a little
-- of each frame takes the longer the longer frames are. What measure() plays has settled before; this doesn't wait for that.
--
-- It prints a row for every EACH seconds: frames a second, what our script took of one, how many parts it moved, and how many sheets
-- were made by then.
local process = require("@lune/process") :: any

local minute = {}

-- EACH=1 has a row for every second.
minute.EACH = tonumber(process.env.EACH) or 5

type Row = { frames: number, took: number, longest: number, moved: number }

local rows: { Row } = {}
local listening, time = false, 0
-- When each image of a sheet was made, and how many pixels it has.
local made: { { at: number, pixels: number, name: string } } = {}

function minute.begin()
	rows, made, listening, time = {}, {}, true, 0
end

-- tools/play/client: one of Roblox's frames took so long on the player's computer, of which our script `ours`.
function minute.frame(ours: number, seconds: number, moved: number)
	if not listening then
		return
	end
	local n = time // minute.EACH + 1
	for i = #rows + 1, n do
		rows[i] = { frames = 0, took = 0, longest = 0, moved = 0 }
	end
	local row = rows[n]
	row.frames += 1
	row.took += ours
	row.longest = math.max(row.longest, ours)
	row.moved += moved
	time += seconds
end

-- tools/play/client: the host makes an image for a sheet.
function minute.sheet(width: number, height: number)
	if listening then
		table.insert(made, { at = time, pixels = width * height, name = `{width}x{height}` })
	end
end

function minute.finish(name: string)
	listening = false
	local count, last, all = 0, 0, 0
	for _, one in made do
		last, all = one.at, all + one.pixels
	end
	print(string.format("%s: %d sheets of %.1f million pixels, the last after %.1f s", name, #made, all / 1e6, last))
	print("  from s   frames/s   script ms   longest   parts moved   sheets by then")
	for i, row in rows do
		while made[count + 1] ~= nil and made[count + 1].at < i * minute.EACH do
			count += 1
		end
		local frames = math.max(row.frames, 1)
		print(
			string.format(
				"  %6d   %8.1f   %9.1f   %7.1f   %11.0f   %6d",
				(i - 1) * minute.EACH,
				row.frames / math.min(minute.EACH, math.max(time - (i - 1) * minute.EACH, 0.1)),
				row.took / frames * 1000,
				row.longest * 1000,
				row.moved / frames,
				count
			)
		)
	end
	local list = {}
	for _, one in made do
		table.insert(list, string.format("%.1f", one.at))
	end
	print(`  the sheets came after {table.concat(list, " ")} s`)
end

return minute
