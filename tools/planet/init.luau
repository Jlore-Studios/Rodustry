--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map of the planets tells Roblox in a frame while it stands, is turned and is zoomed (count.luau), and what a frame of it takes in Lune:
--
--   lune run tools/planet [turned,zoomed] [width height [erekir|all]]  all three, 1140 520 and serpulo if they are left out. all: with everything researched
--   lune run tools/planet opening                                      the slowest of its first frames instead
--
-- "told" is how many properties were set and methods called, "objects" how many objects heard of any, both a frame, and
-- "most" the most told in one frame. "vertices" is how many are in the meshes that were told anything: Roblox takes in all of a mesh again
-- when one color of it is told, so its own part of a frame goes by that. They don't depend on the machine. The milliseconds do.
local process = require("@lune/process")

local count = require("@self/count")
local screens = require("../tests/roblox/screens")

local KINDS = string.split(process.args[1] or "standing,turned,zoomed", ",") :: { any }
local WIDTH, HEIGHT = tonumber(process.args[2]) or 1140, tonumber(process.args[3]) or 520
local FRAMES, OPENING = 60, 150

count.times = true
screens.playing("window", function(it)
	local map = count.open(it, WIDTH, HEIGHT, process.args[4])
	if KINDS[1] == "opening" then
		local first = map.opening(OPENING)
		local order, sum, top = {}, 0, 0
		for n, frame in first do
			order[n] = n
			sum += frame.told
			top = math.max(top, frame.told)
		end
		local function long(n: number): number
			return first[n].made + first[n].drawn + first[n].shown
		end
		table.sort(order, function(a, b)
			return long(a) > long(b)
		end)
		print(`{OPENING} frames, {sum} told, {top} at most in one`)
		for i = 1, 8 do
			local frame = first[order[i]]
			local names = {}
			for name in frame.by do
				table.insert(names, name)
			end
			table.sort(names, function(a, b)
				return if frame.by[a] ~= frame.by[b] then frame.by[a] > frame.by[b] else a < b
			end)
			local most = {}
			for n = 1, math.min(5, #names) do
				most[n] = `{names[n]} {frame.by[names[n]]}`
			end
			print(
				string.format(
					"frame %3d  meshes %5.1f ms, drawn %5.1f, shown %5.1f, told %5d: %s",
					order[i],
					frame.made * 1000,
					frame.drawn * 1000,
					frame.shown * 1000,
					frame.told,
					table.concat(most, ", ")
				)
			)
		end
		return
	end
	print(`at rest after {map.rest()} frames`)
	for _, kind in KINDS :: { count.Kind } do
		if kind == "standing" then
			-- Until the last of the fades is over.
			for _ = 1, 60 do
				map.draw(kind)
			end
		end
		count.drawing, count.showing = 0, 0
		table.clear(count.parts)
		local told = map.frames(kind, FRAMES)
		print(
			string.format(
				"%-9s told %6.1f  objects %5.1f  most %4d  vertices %6.0f, most %6d, many in %3.0f%% of frames, none in %3.0f%%  drawn in %4.1f ms, shown in %4.1f",
				kind,
				told.told,
				told.objects,
				told.most,
				told.vertices,
				told.mostVertices,
				told.heavy,
				told.quiet,
				count.drawing / FRAMES * 1000,
				count.showing / FRAMES * 1000
			)
		)
		local parts = {}
		for name in count.parts do
			table.insert(parts, name)
		end
		table.sort(parts, function(a, b)
			return count.parts[a] > count.parts[b]
		end)
		for _, name in parts do
			print(string.format("    %7.2f ms  %s", count.parts[name] / FRAMES * 1000, name))
		end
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
