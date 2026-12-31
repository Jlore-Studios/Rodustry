--!strict
-- Rodustry: original file (GPL-3.0).
-- Counts what a client does in each frame, for tools/states: what doesn't go by the machine. client.luau hands it what the client calls, tells
-- Roblox, draws and hears, and a script says which frames are a state's:
--
--   counter.begin()
--   counter.ends("flying")     prints a line that init.luau reads, "COUNT {...}", of all the frames since
--
-- Each number is a frame's, on average, but for those of one-off states (counter.whole), which are of all their frames together.
local serde = require("@lune/serde") :: any

local Counts = require("./Counts")

local counter = {}

-- What the port's functions were called, all of them and each by its name. A module's local functions count for nobody.
counter.calls = 0
type Row = { name: string, calls: number, before: number }
local rows: { Row } = {}

-- The profiler's place of a clock around each function (bench/Profiler), without the clock.
function counter.wrap(_profiler: any, name: string, fn: (...any) -> ...any): (...any) -> ...any
	local row: Row = { name = name, calls = 0, before = 0 }
	table.insert(rows, row)
	return function(...: any): ...any
		counter.calls += 1
		row.calls += 1
		return fn(...)
	end
end

-- What Roblox was told, by "Part.Size": the stand-ins' own table.
counter.told = {} :: { [string]: number }
counter.bytes = 0

-- The objects of each ScreenGui, whose place Roblox works out anew, all of them, when one is told any of these (docs/lanes/roughscreen.md, seen
-- in Studio), or it is switched on itself.
local parents: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
local sizes: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local laid: { [any]: boolean } = {}
local LAYS = { Position = true, Size = true, Rotation = true, Visible = true, Enabled = true }

local function top(object: any): any
	while parents[object] ~= nil do
		object = parents[object]
	end
	return object
end
local function add(object: any, count: number)
	while object ~= nil do
		sizes[object] = (sizes[object] or 1) + count
		object = parents[object]
	end
end
local function lays(object: any)
	local gui = top(object)
	if type(gui) == "table" and gui.ClassName == "ScreenGui" and gui.Enabled ~= false then
		laid[gui] = true
	end
end
-- standins.hears.
function counter.hears(object: any, name: string, value: any)
	if name == "Parent" or name == "Destroy" then
		lays(object)
		local before = parents[object]
		if before ~= nil then
			parents[object] = nil
			add(before, -(sizes[object] or 1))
		end
		if name == "Parent" and type(value) == "table" and value.ClassName ~= nil then
			add(value, sizes[object] or 1)
			parents[object] = value
			lays(object)
		end
	elseif LAYS[name] then
		lays(object)
	end
end

-- What a SpriteFrame has shown in this frame, by itself: the sprites that stand on the screen, the world's or the interface's.
local shows: { [any]: { sprites: number, world: boolean } } = {}
function counter.shown(frame: any, _list: any)
	local sprites = 0
	local function count(one: any)
		for _, pool in one.order do
			sprites += pool.used
		end
	end
	count(frame)
	for _, kept in frame.kept do
		if not kept.hidden then
			count(kept.frame)
		end
	end
	shows[frame] = { sprites = sprites, world = frame.options.lights ~= nil }
end

-- Whether a layer of the interface (ScreenBackend.layer) is switched on, and those that it lies in. What is off keeps its sprites, and stands nowhere,
-- and so does the world while the camera is turned away (Stage.turnAway).
local function lit(backend: any): boolean
	if backend.whole == nil and backend.seen == false then
		return false
	end
	while backend.whole ~= nil do
		if not backend.seen then
			return false
		end
		backend = backend.whole
	end
	return true
end

local on = false
local frames, sums = 0, {} :: { [string]: number }
local callsBefore, most, told, bytes = 0, 0, {} :: { [string]: number }, 0
-- What the state before has of what is told.
local function sum(name: string, by: number)
	sums[name] = (sums[name] or 0) + by
end

-- A frame of the client's is over.
function counter.frame()
	if on then
		frames += 1
		most = math.max(most, counter.calls - callsBefore)
		for gui in laid do
			sum("guis laid out", 1)
			sum("objects laid out", (sizes[gui] or 1) - 1)
		end
		for frame, one in shows do
			if not lit(frame.backend) then
				continue
			end
			sum(if one.world then "sprites" else "interface", one.sprites)
		end
	end
	callsBefore = counter.calls
	table.clear(laid)
end

function counter.begin()
	on, frames, most = true, 0, 0
	table.clear(sums)
	table.clear(laid)
	told, bytes, callsBefore = table.clone(counter.told), counter.bytes, counter.calls
	counter.since = counter.calls
	for _, row in rows do
		row.before = row.calls
	end
end
counter.since = 0
-- client.luau: has modules that keep a function of another one keep the counted one.
counter.settle = nil :: any

-- What hears of a state that is over: init.luau, which reads what the client prints.
function counter.says(one: any)
	print("COUNT " .. serde.encode("json", one))
end

function counter.ends(name: string, whole: boolean?)
	on = false
	local by = if whole then 1 else math.max(frames, 1)
	sum("calls", counter.calls - counter.since)
	sum("bytes", counter.bytes - bytes)
	for key, count in counter.told do
		local kind = Counts.kindOf(key)
		local more = count - (told[key] or 0)
		if kind ~= nil and more ~= 0 then
			sum(kind, more)
		end
	end
	local out: { [string]: number } = {}
	for _, column in Counts.COLUMNS do
		-- What stands is no sum, whatever the state.
		local over = if column.stands then math.max(frames, 1) else by
		out[column.name] = math.round((sums[column.name] or 0) / over * 100) / 100
	end
	out["calls, most"] = most
	-- The functions that are called the most, for whoever asks what got worse.
	local called: { [string]: number }, names: { string } = {}, {}
	for _, row in rows do
		local more = row.calls - row.before
		if more > 0 then
			if called[row.name] == nil then
				table.insert(names, row.name)
			end
			called[row.name] = (called[row.name] or 0) + more
		end
	end
	table.sort(names, function(a, b): boolean
		return if called[a] ~= called[b] then called[a] > called[b] else a < b
	end)
	local functions = {}
	for i = 1, math.min(40, #names) do
		functions[i] = { names[i], math.round(called[names[i]] / by * 100) / 100 }
	end
	counter.says({ state = name, frames = frames, counts = out, functions = functions })
end

-- A state: so many ticks, each with a frame, and each(i) before it.
function counter.state(play: (count: number) -> (), name: string, count: number, each: ((i: number) -> ())?)
	counter.begin()
	for i = 1, count do
		if each ~= nil then
			each(i)
		end
		play(1)
	end
	counter.ends(name)
end

return counter
