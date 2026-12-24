--!strict
-- Rodustry: original file (GPL-3.0).
-- NOT TO BE MERGED: what the longest frames of a flight over a base are made of, in a running game. On the client's side, once the player
-- has landed, set workspace's attribute RodustryTrial to "run". The camera then flies by itself round a square of SIDE tiles from where it
-- is, one lap for each of these, in turns and ROUNDS times, and two tables are printed (and put in the attribute RodustryTrials):
--
--   "idle"         the client's game doesn't run, and its script waits for as long as a short one takes: what Roblox does by itself
--   "stand"        the camera stands
--   "as it was"    it flies, over a floor that was painted on an earlier lap, and the sprites are shown as they were before
--                  lane/spikes-03-rows
--   "as it is"     the same with that
--   "sprites"      all that stands and moves on the floor is out of the world, while the script does all it does
--   "interface"    no ScreenGuis
--
-- These had their answer, and are flown only if Trials.WAYS names them:
--
--   "anew"         the floor is forgotten before the lap: each chunk is painted as it comes into view
--   "anew slowly"  the same, SLOWLY sprites at once in place of FloorBaker's 500
--   "bare"         the same, and nothing is painted: black
--   "images"       the lights, the shadows and the fog are worked out, and not written into their images
--
-- The picture is wrong with most of them, and right again after them.
local Trials = {}

Trials.ATTRIBUTE = "RodustryTrial"
Trials.WAYS = { "idle", "stand", "as it was", "as it is", "sprites", "interface" }
Trials.SLOWLY = 150
-- Those that forget the floor before their lap.
local FORGET: { [string]: boolean } = { anew = true, ["anew slowly"] = true, bare = true }
-- A lap: so many tiles to a side, and so many a second.
local SIDE, SPEED, TILE = 60, 24, 8
local LAP = 4 * SIDE / SPEED
-- How long each has before its lap begins, and what the one after "idle" has, whose game has much to hear.
local SETTLE, LATE = 1.5, 4
Trials.ROUNDS = 4
-- What stands for our script while the game doesn't run, in seconds.
local SCRIPT = 0.005
-- The share of the frames that are the long ones, and how many are told one by one.
local LONG, WORST = 0.02, 6

-- The one that is on, or "".
Trials.way = ""
-- Whether the world's sprites are to be shown as they were (WorldView, SpriteFrame).
Trials.old = false
-- What WorldView shows: the folder of its sprites, and its floors (Floors).
Trials.sprites = nil :: any
Trials.floors = nil :: any

-- The game's camera (Core.camera), once it has had a frame.
local eye: any = nil
-- Where the camera started from, and how many seconds of the lap have gone by, or nil if it doesn't fly.
local fromX, fromY = 0, 0
local flown: number? = nil
local undo: { () -> () } = {}

-- What is counted in each frame: the columns of the second table after the times. `sum` is what counts the frame before too, since what a
-- frame's script leaves to Roblox may be done in the next.
local COUNTS =
	{ "sprites painted", "ms of that", "images settled", "images written", "KB of that", "new parts", "parts moved" }
local count: { [string]: number } = {}
for _, name in COUNTS do
	count[name] = 0
end

function Trials.count(name: string, much: number)
	count[name] += much
end

-- An image of so many pixels was written.
function Trials.wrote(size: any)
	count["images written"] += 1
	count["KB of that"] += size.X * size.Y * 4 / 1024
end

-- Whether the world's buffers aren't written into their images.
function Trials.unwritten(): boolean
	return Trials.way == "images"
end

-- Where the camera is, so many seconds into a lap, in tiles from where that began.
function Trials.at(seconds: number): (number, number)
	local far = seconds % LAP * SPEED
	local side, along = far // SIDE, far % SIDE
	if side == 0 then
		return along, 0
	elseif side == 1 then
		return SIDE, along
	elseif side == 2 then
		return SIDE - along, SIDE
	end
	return 0, SIDE - along
end

-- Before each frame of the game's, which stands for so many seconds: the camera flies.
function Trials.fly(camera: any, seconds: number)
	eye = camera
	if Trials.way == "" then
		return
	elseif flown ~= nil then
		flown += seconds
		local x, y = Trials.at(flown)
		camera.position:set(fromX + x * TILE, fromY + y * TILE)
	else
		camera.position:set(fromX, fromY)
	end
end

local function put(object: any, property: string, value: any)
	local before = object[property]
	object[property] = value
	table.insert(undo, function()
		object[property] = before
	end)
end

-- Switches to one of WAYS, or to the game as it is, "", with the camera where it is.
function Trials.set(way: string)
	for n = #undo, 1, -1 do
		undo[n]()
	end
	table.clear(undo)
	Trials.way, flown = way, nil
	Trials.old = way == "as it was"
	if FORGET[way] and Trials.floors ~= nil then
		Trials.floors:forget()
	elseif way == "sprites" and Trials.sprites ~= nil then
		put(Trials.sprites, "Parent", nil)
	elseif way == "interface" then
		local player: any = (game:GetService("Players") :: any).LocalPlayer
		for _, gui in player:WaitForChild("PlayerGui"):GetDescendants() do
			if gui:IsA("ScreenGui") then
				put(gui, "Enabled", false)
			end
		end
	end
	if way == "" and Trials.floors ~= nil then
		-- What wasn't painted.
		Trials.floors:forget()
	end
end

-- The lap begins.
function Trials.start()
	flown = if Trials.way == "stand" then nil else 0
end

-- The parts of a frame, from one PreRender to the next: until our script's frame is over, until PreAnimation (Roblox makes ready what it
-- draws), until Heartbeat (scripts and physics), and until the next PreRender (what waited for a frame, as painting does, and the screen).
type Frame = { ms: number, ours: number, ready: number, world: number, rest: number, counts: { number } }
type Row = { frames: { Frame }, cpu: number, gpu: number }

local row: Row? = nil
local began, ended, animates, beats = 0, 0, 0, 0
-- The last frame's counts.
local before: { number } = {}

local function stat(name: string): number
	local ok, value: any = pcall(function(): any
		return (game:GetService("Stats") :: any)[name]
	end)
	return if ok and type(value) == "number" then value * 1000 else 0
end

-- Ends the frame that is under way, and begins one.
local function begin(now: number)
	local counts = table.create(#COUNTS, 0)
	for n, name in COUNTS do
		counts[n] = count[name]
		count[name] = 0
	end
	local into = row
	if into ~= nil and began > 0 then
		local both = table.create(#COUNTS, 0)
		for n, much in counts do
			both[n] = much + (before[n] or 0)
		end
		table.insert(into.frames, {
			ms = (now - began) * 1000,
			ours = (ended - began) * 1000,
			ready = (animates - ended) * 1000,
			world = (beats - animates) * 1000,
			rest = (now - beats) * 1000,
			counts = both,
		})
		into.cpu += stat("RenderCPUFrameTime")
		into.gpu += stat("RenderGPUFrameTime")
	end
	before = counts
	began = if into ~= nil then now else 0
	ended, animates, beats = now, now, now
end

-- A frame of the screen's: runs the client's, unless its game is not to.
function Trials.frame(run: () -> ())
	if Trials.way == "" then
		run()
		return
	end
	local now = os.clock()
	begin(now)
	if Trials.way == "idle" then
		local waited = 0
		while waited < SCRIPT do
			waited = os.clock() - now
		end
	else
		run()
	end
	ended = os.clock()
	animates, beats = ended, ended
end

local function told(...: any): string
	return "| " .. table.concat({ ... }, " | ") .. " |"
end

-- What is at a share of a sorted list.
local function at(sorted: { number }, share: number): number
	return sorted[math.max(1, math.ceil(#sorted * share))] or 0
end

-- One line of the second table: the mean of some frames.
local function mean(name: string, frames: { Frame }): string
	local n, cells = math.max(1, #frames), { name, tostring(#frames) }
	for _, part in { "ms", "ours", "ready", "world", "rest" } do
		local sum = 0
		for _, frame in frames do
			sum += (frame :: any)[part]
		end
		table.insert(cells, string.format("%.1f", sum / n))
	end
	for i in COUNTS do
		local sum = 0
		for _, frame in frames do
			sum += frame.counts[i]
		end
		table.insert(cells, string.format("%.2f", sum / n))
	end
	return told(table.unpack(cells))
end

-- The two tables of what was measured, by its way.
function Trials.tables(rows: { [string]: Row }): string
	local first = {
		told(
			"way",
			"frames a second",
			"50",
			"95",
			"99 in 100 within",
			"longest",
			"script 95",
			"99",
			"longest",
			"render cpu",
			"gpu"
		),
		"|---|---|---|---|---|---|---|---|---|---|---|",
	}
	local second = {
		told(
			"way",
			"frames",
			"ms",
			"our script",
			"to PreAnimation",
			"to Heartbeat",
			"to the next",
			table.unpack(COUNTS)
		),
		"|---|---" .. string.rep("|---", 5 + #COUNTS) .. "|",
	}
	for _, way in Trials.WAYS do
		local of = rows[way]
		if of == nil or #of.frames == 0 then
			continue
		end
		local all, ours, sum = {}, {}, 0
		for n, frame in of.frames do
			all[n], ours[n] = frame.ms, frame.ours
			sum += frame.ms
		end
		table.sort(all)
		table.sort(ours)
		local n = #all
		local cells = { way, string.format("%.1f", 1000 * n / sum) }
		for _, value in
			{
				at(all, 0.5),
				at(all, 0.95),
				at(all, 0.99),
				all[n],
				at(ours, 0.95),
				at(ours, 0.99),
				ours[n],
				of.cpu / n,
				of.gpu / n,
			}
		do
			table.insert(cells, string.format("%.1f", value))
		end
		table.insert(first, told(table.unpack(cells)))
		local sorted = table.clone(of.frames)
		table.sort(sorted, function(a, b)
			return a.ms > b.ms
		end)
		local long = math.max(1, math.floor(n * LONG))
		table.insert(
			second,
			mean(`{way}: the longest {math.round(LONG * 100)} in 100`, table.move(sorted, 1, long, 1, {}))
		)
		table.insert(second, mean(`{way}: the others`, table.move(sorted, long + 1, n, 1, {})))
		if way == "as it is" or way == "as it was" or way == "anew" then
			for i = 1, math.min(WORST, n) do
				table.insert(second, mean(`{way}: number {i}`, { sorted[i] }))
			end
		end
	end
	return table.concat(first, "\n") .. "\n\n" .. table.concat(second, "\n")
end

local function run(): string
	local rows: { [string]: Row } = {}
	fromX, fromY = eye.position.x, eye.position.y
	local runs: any = game:GetService("RunService")
	local signals = {
		runs.PreAnimation:Connect(function()
			animates = os.clock()
			beats = animates
		end),
		runs.Heartbeat:Connect(function()
			beats = os.clock()
		end),
	}
	local ok, why: any = pcall(function()
		for round = 1, Trials.ROUNDS do
			-- Every other round goes backwards, so that a computer that slows down is as unkind to all.
			for n = 1, #Trials.WAYS do
				local after = Trials.way
				local way = Trials.WAYS[if round % 2 == 1 then n else #Trials.WAYS + 1 - n]
				local of = rows[way] or { frames = {}, cpu = 0, gpu = 0 }
				rows[way] = of
				Trials.set(way)
				if (after == "" or after == "bare") and not FORGET[way] then
					-- A lap that isn't measured paints the floor.
					Trials.set("as it is")
					Trials.start()
					task.wait(LAP)
					Trials.set(way)
				end
				task.wait(if after == "idle" then LATE else SETTLE)
				Trials.start()
				row = of
				task.wait(LAP)
				row = nil
			end
		end
	end)
	row = nil
	for _, signal in signals do
		signal:Disconnect()
	end
	Trials.set("")
	if not ok then
		error(why, 0)
	end
	return Trials.tables(rows)
end

local running = false
function Trials.follow()
	if (workspace :: any).GetAttributeChangedSignal == nil then
		-- Not Roblox's.
		return
	end
	workspace:GetAttributeChangedSignal(Trials.ATTRIBUTE):Connect(function()
		if running or workspace:GetAttribute(Trials.ATTRIBUTE) ~= "run" then
			return
		end
		running = true
		task.spawn(function()
			local ok, said: any = pcall(run :: any)
			running = false
			workspace:SetAttribute(Trials.ATTRIBUTE, nil)
			if ok then
				print(said)
				workspace:SetAttribute("RodustryTrials", said)
			else
				warn(`Trials: {said}`)
			end
		end)
	end)
end

return Trials
