--!strict
-- Rodustry: original file (GPL-3.0).
-- What each frame of a player did, as one budget: BUDGET=1 with FRAME=1 FPS=real PACE=6 sh tools/play/run.sh <script>.
--
-- Pace spreads the game's frames over Roblox's, so a mean by stage says little. This holds the two apart:
--
--   the game's frames   by what they were (one that draws the world, one that lets it rest, each with the interface or without), how many a second,
--                       and what each stage took of one, by a clock that runs in the game's slices alone
--   Roblox's frames     by what was in them (a new picture of the world, or only gliding), what our script took, and what Roblox was told
--
-- Times are the player's computer's (device.luau). LIST=1 prints every frame on a line of its own.
local process = require("@lune/process") :: any

local Profiler = require("../../bench/Profiler")
local clock = require("./clock")

local budget = {}

budget.on = process.env.BUDGET ~= nil
-- How much faster than this machine the player's computer is: tools/frame/client sets it.
budget.speed = function(): number
	return 1
end
budget.told = nil :: { [string]: number }?
budget.profiler = nil :: Profiler.Profiler?

-- The clock of the game's slices.
local ran, since, running = 0, 0, false
function budget.now(): number
	return if running then ran + (clock.now() - since) else ran
end

type Kind = { name: string, count: number, took: number, stages: { [string]: { took: number, calls: number } } }
type Frame = { kind: string, took: number, slices: number, glide: number, told: { [string]: number } }

local listening = false
local kinds: { [string]: Kind } = {}
local frames: { Frame } = {}
local slices, glided, showed, sliced = 0, 0, false, 0
local before: { [string]: number } = {}
local seconds = 0

local function rowsNow(): { [string]: { number } }
	local all = {}
	local profiler = budget.profiler
	if profiler ~= nil then
		for _, row in profiler.rows do
			local known = all[row.name]
			if known == nil then
				known = { 0, 0 }
				all[row.name] = known
			end
			known[1] += row.total
			known[2] += row.calls
		end
	end
	return all
end

local last: { [string]: { number } } = {}
local lastRan = 0

-- One of the game's frames is over.
local function over()
	local rows = rowsNow()
	local function came(name: string): boolean
		return rows[name] ~= nil and rows[name][2] > (if last[name] ~= nil then last[name][2] else 0)
	end
	if listening then
		local name = (if came("WorldView.show") then "draws the world" else "lets it rest")
			.. (if came("Screen.frame") then ", interface" else "")
		local kind = kinds[name]
		if kind == nil then
			kind = { name = name, count = 0, took = 0, stages = {} }
			kinds[name] = kind
		end
		kind.count += 1
		local speed = budget.speed()
		kind.took += (budget.now() - lastRan) / speed
		for key, row in rows do
			local was = last[key] or { 0, 0 }
			if row[2] > was[2] then
				local stage = kind.stages[key]
				if stage == nil then
					stage = { took = 0, calls = 0 }
					kind.stages[key] = stage
				end
				stage.took += (row[1] - was[1]) / speed
				stage.calls += row[2] - was[2]
			end
		end
	end
	last, lastRan = rows, budget.now()
end

-- Sees each module of the client as it is loaded.
function budget.watch(file: string, module: any)
	if not budget.on then
		return
	end
	if file == "roblox/client/Breaks.luau" then
		local resume = module.resume
		function module.resume(...: any)
			running, since = true, clock.now()
			slices += 1
			local ok, fault = pcall(resume, ...)
			ran += clock.now() - since
			sliced += clock.now() - since
			running = false
			if not ok then
				error(fault, 0)
			end
		end
	elseif file == "roblox/client/Pace.luau" then
		local frame = module.frame
		function module.frame(self: any)
			frame(self)
			over()
		end
	elseif file == "roblox/client/render/WorldView.luau" then
		local show = module.show
		function module.show(...: any): any
			showed = true
			return show(...)
		end
	elseif file == "roblox/client/Stage.luau" then
		local between = module.between
		function module.between(...: any)
			local at = clock.now()
			between(...)
			glided += clock.now() - at
		end
	end
end

function budget.begin()
	listening = true
	kinds, frames, seconds = {}, {}, 0
	last, lastRan = rowsNow(), budget.now()
	slices, glided, showed, sliced = 0, 0, false, 0
	before = if budget.told ~= nil then table.clone(budget.told) else {}
end

-- One of Roblox's frames is over, which took our script so many seconds and all of it so many, both of the player's computer.
function budget.frame(script: number, whole: number)
	if not listening then
		return
	end
	local told: { [string]: number } = {}
	for key, n in budget.told or {} do
		local more = n - (before[key] or 0)
		if more > 0 then
			told[key] = more
		end
	end
	before = if budget.told ~= nil then table.clone(budget.told) else {}
	seconds += whole
	table.insert(frames, {
		kind = if showed then "a new picture" elseif slices == 0 then "no slice" else "glides",
		took = script,
		slices = sliced / budget.speed(),
		glide = glided / budget.speed(),
		told = told,
	})
	slices, glided, showed, sliced = 0, 0, false, 0
end

local function sortedKeys(of: { [string]: any }, by: (any) -> number): { string }
	local keys = {}
	for key in of do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		local x, y = by(of[a]), by(of[b])
		return if x ~= y then x > y else a < b
	end)
	return keys
end

function budget.finish()
	if not listening then
		return
	end
	listening = false
	local script = 0
	for _, frame in frames do
		script += frame.took
	end
	print(
		string.format(
			"  the budget: %d frames in %.2f s, %.1f a second, %.2f ms of our script in each",
			#frames,
			seconds,
			#frames / seconds,
			script / #frames * 1000
		)
	)
	for _, name in
		sortedKeys(kinds, function(kind)
			return kind.took
		end)
	do
		local kind = kinds[name]
		print(
			string.format(
				"  the game %s: %.1f a second, %.2f ms each, %.2f ms of each of Roblox's frames",
				name,
				kind.count / seconds,
				kind.took / kind.count * 1000,
				kind.took / #frames * 1000
			)
		)
		for _, key in
			sortedKeys(kind.stages, function(stage)
				return stage.took
			end)
		do
			local stage = kind.stages[key]
			if stage.took / kind.count >= 0.00002 then
				print(
					string.format(
						"      %-32s %7.2f ms %8.1f calls",
						key,
						stage.took / kind.count * 1000,
						stage.calls / kind.count
					)
				)
			end
		end
	end
	local by: { [string]: { count: number, took: number, slices: number, glide: number, told: { [string]: number } } } =
		{}
	for i, frame in frames do
		if process.env.LIST ~= nil then
			print(
				string.format(
					"    %4d %-14s script %5.2f, slices %5.2f, glide %4.2f, moved %4d, sizes %3d, cells %3d, colors %3d",
					i,
					frame.kind,
					frame.took * 1000,
					frame.slices * 1000,
					frame.glide * 1000,
					frame.told["parts moved"] or 0,
					frame.told["Part.Size"] or 0,
					frame.told["Decal.UVOffset"] or 0,
					(frame.told["Decal.Color3"] or 0) + (frame.told["Decal.Transparency"] or 0)
				)
			)
		end
		local row = by[frame.kind]
		if row == nil then
			row = { count = 0, took = 0, slices = 0, glide = 0, told = {} }
			by[frame.kind] = row
		end
		row.count += 1
		row.took += frame.took
		row.slices += frame.slices
		row.glide += frame.glide
		for key, n in frame.told do
			row.told[key] = (row.told[key] or 0) + n
		end
	end
	for _, name in
		sortedKeys(by, function(row)
			return row.count
		end)
	do
		local row = by[name]
		print(
			string.format(
				"  Roblox's, %s: %d frames, script %.2f ms, of it the game's slices %.2f and the glide %.2f. Told, a frame:",
				name,
				row.count,
				row.took / row.count * 1000,
				row.slices / row.count * 1000,
				row.glide / row.count * 1000
			)
		)
		for i, key in
			sortedKeys(row.told, function(n)
				return n
			end)
		do
			if i <= 14 then
				print(string.format("      %8.1f  %s", row.told[key] / row.count, key))
			end
		end
	end
end

return budget
