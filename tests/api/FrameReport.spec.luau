--!strict
-- Rodustry: original file (GPL-3.0).
-- How a client's frames are counted, and what of it goes to the server and is believed there (src/api/FrameReport).
local fs = require("@lune/fs")

local assert = require("../assert")
local FrameReport = require("../../src/api/FrameReport")

local WORLD, FIGHT, MENU, LOADING = FrameReport.WORLD, FrameReport.FIGHT, FrameReport.MENU, FrameReport.LOADING
local RESEARCH = table.find(FrameReport.DIALOGS, "research") :: number
local MACHINE = { input = 1, display = 2, screen = 4, quality = 0, memory = 3 }

-- Lengths as frames have them: most near one, some twice as long, a few much longer. The same each time.
local function lengths(count: number): { number }
	local out, seed = {}, 7
	for i = 1, count do
		seed = (seed * 48271) % 2147483647
		local by = seed / 2147483647
		out[i] = if i % 97 == 0 then 120 + by * 500 elseif i % 9 == 0 then 30 + by * 8 else 14 + by * 5
	end
	return out
end

local function counted(): FrameReport.FrameReport
	local counter = FrameReport.new()
	for _, ms in lengths(3000) do
		counter:frame(counter:slot(WORLD, 0, 30), ms, 4, 6, 0, 30, 260)
	end
	for _ = 1, 100 do
		counter:frame(counter:slot(WORLD, RESEARCH, 5), 20, 2, 0, 3, 5, 0)
	end
	return counter
end

local tests = {}

tests["a state's middle frame and its slowest ones are within 2 in 100 of what all its frames say"] = function()
	local counter, all = counted(), lengths(3000)
	local report = FrameReport.read(counter:write(MACHINE) :: buffer, 120) :: FrameReport.Report
	table.sort(all)
	local world = report.states[1]
	for name, share in { middle = 0.5, p95 = 0.95, p99 = 0.99 } do
		local exact, said = all[math.ceil(share * #all)], (world :: any)[name]
		assert.near(said / exact, 1, 0.022, name)
	end
	assert.near(world.worst, all[#all], 0.051)
	local over33, over100, over500, sum = 0, 0, 0, 0
	for _, ms in all do
		over33 += if ms > 33 then 1 else 0
		over100 += if ms > 100 then 1 else 0
		over500 += if ms > 500 then 1 else 0
		sum += ms
	end
	assert.truthy(over500 > 0 and over100 > over500 and over33 > over100)
	assert.equal({ world.over33, world.over100, world.over500, world.frames }, { over33, over100, over500, 3000 })
	assert.near(world.seconds, sum / 1000, 0.051)
end

tests["a report has the machine and each state, the longest first, in steps, and begins anew"] = function()
	local counter = counted()
	local report = FrameReport.read(counter:write(MACHINE) :: buffer, 120) :: any
	assert.equal(
		{ report.input, report.display, report.screen, report.quality, report.memory },
		{ "touch", "medium", 720, 0, 1000 } :: any
	)
	assert.equal(#report.states, 2)
	local world, research = report.states[1], report.states[2]
	assert.equal(
		{ world.state, world.units, world.buildings, world.script, world.renderCpu },
		{ "world", 25, 250, 4, 6 } :: any
	)
	assert.equal({ world.dialog, world.renderGpu }, {})
	assert.equal(research, {
		state = "world",
		dialog = "research",
		units = 1,
		buildings = 0,
		seconds = 2,
		frames = 100,
		middle = research.middle,
		p95 = 20,
		p99 = 20,
		worst = 20,
		over33 = 0,
		over100 = 0,
		over500 = 0,
		script = 2,
		renderGpu = 3,
	})
	assert.equal(report.seconds, world.seconds + research.seconds)
	assert.equal(counter:write(MACHINE), nil)
	-- What isn't known of a machine isn't said.
	counter:frame(counter:slot(MENU, 0, 0), 5000, 1, 0, 0, 0, 0)
	local unknown = FrameReport.read(
		counter:write({ input = 0, display = 0, screen = 0, quality = -1, memory = 0 }) :: buffer,
		120
	) :: any
	assert.equal({ unknown.input, unknown.display, unknown.screen, unknown.quality, unknown.memory }, {} :: { any })
	assert.equal({ unknown.states[1].units, unknown.states[1].buildings }, {} :: { any })
end

tests["the steps of a fight's units are counted by themselves, and what has no room in a report waits"] = function()
	local counter = FrameReport.new()
	for units, ms in { [0] = 10, [1] = 11, [9] = 11, [10] = 12, [120] = 13, [900] = 14 } do
		for _ = 1, 200 do
			counter:frame(counter:slot(FIGHT, 0, units), ms, 1, 0, 0, units, 0)
		end
	end
	for i = 1, 9 do
		for _ = 1, 200 do
			counter:frame(counter:slot(WORLD, i, 0), 6, 1, 0, 0, 0, 0)
		end
	end
	-- Too short to say anything.
	counter:frame(counter:slot(MENU, 0, 0), 20, 1, 0, 0, 0, 0)
	local first = FrameReport.read(counter:write(MACHINE) :: buffer, 120) :: any
	assert.equal(#first.states, FrameReport.MOST)
	local fights: { [number]: number } = {}
	for _, one in first.states do
		if one.state == "fight" then
			fights[one.units] = one.frames
		end
	end
	assert.equal(fights, { [0] = 200, [1] = 400, [10] = 200, [100] = 200, [400] = 200 })
	local second = FrameReport.read(counter:write(MACHINE) :: buffer, 120) :: any
	assert.equal(#second.states, 5 + 9 - FrameReport.MOST)
	assert.equal(counter:write(MACHINE), nil)
end

tests["a state was bad if it was slow or stood still, for more than a moment, and loading isn't"] = function()
	-- Whether leaving a state of so many frames of this length says so.
	local function bad(state: number, count: number, ms: number, one: number?): boolean
		local counter = FrameReport.new()
		for i = 1, count do
			assert.equal(counter:visit(state, 0, if i == 5 and one ~= nil then one else ms), false)
		end
		return counter:visit(MENU, 1, 16)
	end
	assert.equal(bad(WORLD, 200, 16.7), false)
	assert.equal(bad(WORLD, 200, 40), true)
	assert.equal(bad(WORLD, 20, 40), false)
	assert.equal(bad(WORLD, 200, 16.7, 600), true)
	assert.equal(bad(LOADING, 200, 40), false)
	assert.equal(bad(FrameReport.CHANGE, 200, 40), true)
end

tests["what no client writes is no report"] = function()
	local whole = counted():write(MACHINE) :: buffer
	local function with(at: number, value: number, wide: boolean?): any
		local data = buffer.create(buffer.len(whole))
		buffer.copy(data, 0, whole)
		if wide then
			buffer.writeu32(data, at, value)
		else
			buffer.writeu8(data, at, value)
		end
		return FrameReport.read(data, 120)
	end
	assert.truthy(with(1, 2) ~= nil)
	-- The version, the machine, and how many states follow.
	for at, value in { [0] = 2, [1] = 4, [2] = 4, [3] = 9, [4] = 12, [5] = 9, [6] = 1 } do
		assert.equal(with(at, value), nil, `byte {at}`)
	end
	assert.equal(with(6, 200), nil)
	-- The first state: its name, a dialog over a world twice, its units and buildings.
	for at, value in { [7] = 0, [8] = 30, [9] = 0, [10] = 9 } do
		assert.equal(with(at, value), nil, `byte {at}`)
	end
	assert.equal(with(7, 8), nil)
	assert.equal(with(8, RESEARCH), nil, "a state twice")
	assert.equal(with(7, MENU), nil, "a menu with units")
	assert.equal(with(7 + 52, FIGHT), nil, "a dialog in a fight")
	-- Its numbers: each by itself too large, or none.
	for place = 1, 11 do
		assert.equal(with(7 + place * 4, 0xFFFFFFF0, true), nil, `number {place}`)
	end
	for _, place in { 1, 2, 8, 9 } do
		assert.equal(with(7 + place * 4, 0, true), nil, `number {place}`)
	end
	-- A few frames can't take as long as many, nor each longer than the longest.
	assert.equal(with(7 + 2 * 4, 10, true), nil)
	-- Another length, and more time than there was.
	for _, size in { 0, 6, 7, buffer.len(whole) - 1, buffer.len(whole) + 1, 60000 } do
		local data = buffer.create(size)
		buffer.copy(data, 0, whole, 0, math.min(size, buffer.len(whole)))
		assert.equal(FrameReport.read(data, 120), nil, `{size} bytes`)
	end
	assert.equal(FrameReport.read(whole, 50), nil)
end

tests["a frame of ten seconds is the longest that a report can have"] = function()
	for ms, believed in { [10000] = true, [10100] = false } do
		local counter = FrameReport.new()
		counter:frame(counter:slot(MENU, 0, 0), ms, 1, 0, 0, 0, 0)
		assert.equal(FrameReport.read(counter:write(MACHINE) :: buffer, 120) ~= nil, believed, `{ms}`)
	end
end

tests["bytes at random are no report, or one of names, steps and numbers that go together"] = function()
	local whole, seed = counted():write(MACHINE) :: buffer, 11
	local function random(most: number): number
		seed = (seed * 48271) % 2147483647
		return seed % most
	end
	for _ = 1, 3000 do
		local data = buffer.create(buffer.len(whole))
		buffer.copy(data, 0, whole)
		for _ = 0, random(4) do
			buffer.writeu8(data, random(buffer.len(whole)), random(256))
		end
		local report = FrameReport.read(data, 120)
		for _, one in if report ~= nil then report.states else {} do
			assert.truthy(table.find(FrameReport.STATES, one.state) ~= nil)
			assert.truthy(one.dialog == nil or table.find(FrameReport.DIALOGS, one.dialog) ~= nil)
			assert.truthy(one.units == nil or table.find(FrameReport.UNITS, one.units) ~= nil)
			assert.truthy(one.middle <= one.p95 and one.p95 <= one.p99 and one.p99 <= one.worst)
			assert.truthy(one.seconds <= 120 and one.worst <= 10000 and one.frames >= one.over33)
		end
	end
end

tests["a line for a person has the state, its frames and their parts"] = function()
	local counter = FrameReport.new()
	local slot = counter:slot(WORLD, RESEARCH, 3)
	assert.equal(FrameReport.line(slot), "world + research")
	for i = 1, 50 do
		counter:frame(slot, if i == 1 then 120 else 20, 4, 5, 0, 3, 70)
	end
	local line = FrameReport.line(slot)
	for _, part in
		{
			"world + research (3 units, 70 buildings)",
			"45.5 fps",
			"worst 120",
			"33: 1, 100: 1, 500: 0",
			"script 4.0, render 5.0, gpu 0.0",
		}
	do
		assert.truthy(string.find(line, part, 1, true), line)
	end
end

tests["docs/API.md has every state, every dialog and every step, and no other"] = function()
	local page = fs.readFile("docs/API.md")
	local section = string.match(page, "\n#### How it runs for your players\n(.-)\n### ") :: string
	local function row(field: string): string
		return string.match(section, `\n| \`{field}\` | ([^\n]+)`) or error(field)
	end
	local function sorted(names: { any }): { any }
		local out = table.clone(names)
		table.sort(out)
		return out
	end
	for field, names in { state = FrameReport.STATES, dialog = FrameReport.DIALOGS, input = FrameReport.INPUTS } do
		local said = {}
		for name in string.gmatch(row(field), '`"(%w+)"`') do
			table.insert(said, name)
		end
		assert.equal(sorted(said), sorted(names), field)
	end
	for field, steps in
		{
			units = FrameReport.UNITS,
			buildings = FrameReport.BUILDINGS,
			screen = FrameReport.SCREENS,
			memory = FrameReport.MEMORY,
		}
	do
		local said = `{table.concat(steps, ", ", 1, #steps - 1)} and {steps[#steps]}`
		assert.truthy(string.find(row(field), said, 1, true), `{field}: {said}`)
	end
end

return tests
