--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map of the planets tells Roblox in a frame while it stands, is turned and is zoomed (count.luau), and what a frame of it takes in Lune:
--
--   lune run tools/planet [turned,zoomed] [width height]      all three and 1140 520 if they are left out
--
-- "told" is how many properties were set and methods called, "objects" how many objects heard of any, both a frame, and
-- "most" the most told in one frame. They don't depend on the machine. The milliseconds do.
local process = require("@lune/process")

local count = require("@self/count")
local screens = require("../tests/roblox/screens")

local KINDS = string.split(process.args[1] or "standing,turned,zoomed", ",") :: { any }
local WIDTH, HEIGHT = tonumber(process.args[2]) or 1140, tonumber(process.args[3]) or 520
local FRAMES = 60

screens.playing("window", function(it)
	local map = count.open(it, WIDTH, HEIGHT)
	print(`at rest after {map.rest()} frames`)
	for _, kind in KINDS :: { count.Kind } do
		if kind == "standing" then
			-- Until the last of the fades is over.
			for _ = 1, 60 do
				map.draw(kind)
			end
		end
		count.drawing, count.showing = 0, 0
		local told = map.frames(kind, FRAMES)
		print(
			string.format(
				"%-9s told %7.1f  objects %6.1f  most %5d  drawn in %4.1f ms, shown in %4.1f",
				kind,
				told.told,
				told.objects,
				told.most,
				count.drawing / FRAMES * 1000,
				count.showing / FRAMES * 1000
			)
		)
		local names = {}
		for name in told.by do
			table.insert(names, name)
		end
		table.sort(names, function(a, b)
			return if told.by[a] ~= told.by[b] then told.by[a] > told.by[b] else a < b
		end)
		for i, name in names do
			if i <= 14 then
				print(string.format("    %7.1f  %s", told.by[name], name))
			end
		end
	end
end)()
