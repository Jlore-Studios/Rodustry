--!strict
-- Rodustry: original file (GPL-3.0).
-- The snapshots that a client reads over several frames: which are read when, whatever the frame's clock says.
local Intake = require("../../src/net/Intake")
local assert = require("../assert")

-- A packet's sync is all that Intake looks at. n tells them apart.
local function packet(sync: number, n: number): buffer
	local data = buffer.create(6)
	buffer.writeu16(data, 3, sync % 65536)
	buffer.writeu8(data, 5, n)
	return data
end

-- An intake where each packet takes so many seconds, and what it reads: "sync.n", with ! where the way was hurried.
local function reading(cost: number): (Intake.Intake, () -> { string }, () -> { string })
	local time, out = 0, {} :: { string }
	local intake = Intake.new(function()
		return time
	end)
	local function read(data: buffer, hurried: boolean)
		time += cost
		table.insert(out, `{buffer.readu16(data, 3)}.{buffer.readu8(data, 5)}{if hurried then "!" else ""}`)
	end
	local function done(): { string }
		local all = out
		out = {}
		return all
	end
	return intake,
		function()
			intake:run(read)
			return done()
		end,
		function()
			intake:flush(read)
			return done()
		end
end

return {
	["a snapshot is read within the frames that it has, and as fast as there is time"] = function()
		local intake, frame = reading(1)
		for n = 1, 12 do
			intake:put(packet(7, n), 5)
		end
		-- However long each takes.
		local counts = {}
		while not intake:empty() do
			assert.equal(intake:busy(), true)
			table.insert(counts, #frame())
		end
		assert.equal(counts, { 3, 3, 2, 2, 2 })
		assert.equal(intake:busy(), false)
		assert.equal(frame(), {})
		-- A quarter of the time that a frame has for it: four, or five where the clock is not yet past it.
		intake, frame = reading(Intake.SECONDS / 4)
		for n = 1, 9 do
			intake:put(packet(8, n), 20)
		end
		assert.equal(frame(), { "8.1", "8.2", "8.3", "8.4" })
		assert.equal(frame(), { "8.5", "8.6", "8.7", "8.8" })
		assert.equal(frame(), { "8.9" })
	end,

	["of those that come at once the newest is read first, and the others where there is time"] = function()
		local intake, frame = reading(1)
		-- Past the number's end too.
		for sync = 65534, 65537 do
			for n = 1, 2 do
				intake:put(packet(sync, n), 2)
			end
		end
		-- One that came after a newer one.
		intake:put(packet(65532, 1), 2)
		assert.equal(frame(), { "1.1!" })
		assert.equal(intake:busy(), true)
		assert.equal(frame(), { "1.2!" })
		assert.equal({ intake:busy(), intake:empty() }, { false, false })
		-- Nothing has to be read by now, but one is in each frame.
		assert.equal(frame(), { "0.1!" })
		-- What comes next goes first, and wasn't late.
		intake:put(packet(2, 1), 1)
		assert.equal(frame(), { "2.1" })
		assert.equal(frame(), { "0.2!" })
		for _, want in { "65535.1!", "65535.2!", "65534.1", "65534.2", "65532.1" } do
			assert.equal(frame(), { want })
		end
		assert.equal(intake:empty(), true)
	end,

	["so many wait at most, and what has to be in order goes after the newest alone"] = function()
		local intake, frame, flush = reading(1)
		for sync = 1, Intake.MOST + 2 do
			intake:put(packet(sync, 1), 1)
			intake:put(packet(sync, 2), 1)
		end
		local count = 0
		repeat
			count += #frame()
		until intake:empty()
		assert.equal(count, Intake.MOST * 2)

		assert.equal(flush(), {})
		for sync = 20, 22 do
			intake:put(packet(sync, 1), 9)
			intake:put(packet(sync, 2), 9)
		end
		assert.equal(flush(), { "22.1!", "22.2!" })
		assert.equal(intake:empty(), true)

		intake:put(packet(30, 1), 9)
		intake:clear()
		assert.equal({ intake:busy(), intake:empty() }, { false, true })
		assert.equal(frame(), {})
	end,

	["reading may end it all"] = function()
		local intake = Intake.new(os.clock)
		for n = 1, 5 do
			intake:put(packet(1, n), 1)
		end
		local count = 0
		intake:run(function()
			count += 1
			intake:clear()
		end)
		assert.equal(count, 1)
	end,
}
