--!strict
-- Rodustry: original file (GPL-3.0).
-- A pass over a thousand ambient sources is done over several frames (SoundControl's AudioThread). It comes to what one at once
-- does, and what the pass before found holds until then.
local SoundControl: any = require("../../../src/core/audio/SoundControl")
local assert = require("../../assert")

local AudioThread = SoundControl.AudioThread
local SLICE = AudioThread.SLICE

local SOUNDS = {}
for i = 1, 3 do
	SOUNDS[i] = {
		valid = function(): boolean
			return true
		end,
		calcFalloff = function(_self: any, x: number, y: number): number
			return 1 / (1 + x * x + y * y)
		end,
	}
end

local function source(i: number): any
	return {
		valid = true,
		asked = 0,
		isValid = function(self: any): boolean
			self.asked += 1
			return self.valid
		end,
		shouldAmbientSound = function(): boolean
			return i % 5 ~= 0
		end,
		getAmbientVolume = function(): number
			return (i % 7) / 7000
		end,
		getAmbientSound = function(): any
			return SOUNDS[i % 3 + 1]
		end,
		getX = function(): number
			return i % 31
		end,
		getY = function(): number
			return i % 17
		end,
	}
end

local function made(count: number): (any, { any })
	local thread, all = AudioThread.new(), {}
	for i = 1, count do
		all[i] = source(i)
		thread.sources:add(all[i])
	end
	return thread, all
end

local function found(thread: any): string
	local out = {}
	for _, data in thread.outputData do
		table.insert(
			out,
			`{table.find(SOUNDS, data.sound)} {data.volume} {data.pitch} {data.total} {data.totalVolume} {data.sumX} {data.sumY}`
		)
	end
	return table.concat(out, "\n")
end

-- One pass, and how many frames it took.
local function pass(thread: any): number
	local frames = 0
	repeat
		thread:doLoop()
		frames += 1
	until thread.at == 0
	return frames
end

local function whole<T>(run: () -> T): T
	AudioThread.SLICE = math.huge
	local ok, out = pcall(run)
	AudioThread.SLICE = SLICE
	assert.truthy(ok, tostring(out))
	return out
end

return {
	["a pass in parts finds what a whole one does"] = function()
		local count = SLICE * 3 + 50
		local thread, all = made(count)
		local other, others = made(count)
		-- some are gone, among them the last and a whole slice
		for i = 1, count do
			local gone = i % 11 == 0 or i == count or (i > SLICE and i <= SLICE * 2)
			all[i].valid, others[i].valid = not gone, not gone
		end
		for turn = 1, 3 do
			local once = whole(function()
				assert.equal(pass(other), 1)
				return found(other)
			end)
			assert.truthy(#once > 0)
			assert.truthy(pass(thread) > 1, `pass {turn} takes several frames`)
			assert.equal(found(thread), once, `pass {turn}`)
			assert.equal(thread.sources.size, other.sources.size)
			-- one that is new is heard from the next pass on
			local new = 5000 + turn
			table.insert(thread.inputSources, source(new))
			table.insert(other.inputSources, source(new))
		end
	end,

	["no frame asks more than a slice, and each is asked once"] = function()
		local thread, all = made(SLICE * 2 + 1)
		local before = 0
		assert.equal(pass(thread), 3)
		for _, one in all do
			before += one.asked
		end
		assert.equal(before, SLICE * 2 + 1)
		assert.equal(pass((made(SLICE))), 1)
	end,

	["what was found holds until the next pass is done"] = function()
		local thread, all = made(SLICE * 2)
		pass(thread)
		local first = found(thread)
		for _, one in all do
			one.valid = false
		end
		all[1].valid = true
		thread:doLoop()
		assert.equal(found(thread), first)
		while thread.at ~= 0 do
			thread:doLoop()
		end
		assert.truthy(found(thread) ~= first)
	end,
}
