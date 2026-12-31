--!strict
-- Rodustry: original file (GPL-3.0).
-- What Hums makes of a factory's ambient sources, held to upstream's way (SoundControl's AudioThread without CELL), which asks each in every pass.
local assert = require("../../assert")
local Core: any = require("../../../src/core/arc/Core")
local keep = require("../../keep")
local Sound: any = require("../../../src/core/arc/audio/Sound")
local SoundControl: any = require("../../../src/core/audio/SoundControl")

local AudioThread = SoundControl.AudioThread
local CELL, TILE = 64, 8
-- Passes in a second, and how much of the way to where it is to be a volume glides in one (updateLoops, three frames).
local SECOND, GLIDE = 20, 1 - (1 - 0.11) ^ 3

-- Whole numbers from one to another, the same in every run.
local function dice(seed: number): (from: number, to: number) -> number
	local at = seed
	return function(from: number, to: number): number
		at = (at * 48271) % 2147483647
		return from + at % (to - from + 1)
	end
end

local function sound(offset: number?): any
	local out = Sound.new()
	out.handle, out.falloffOffset = 1, offset or 0
	return out
end

-- A building that hums. asked counts all that it is asked.
local function building(at: any, x: number, y: number, volume: number): any
	return {
		on = true,
		stands = true,
		asked = 0,
		x = x,
		y = y,
		isValid = function(self: any): boolean
			return self.stands
		end,
		shouldAmbientSound = function(self: any): boolean
			self.asked += 1
			return self.on
		end,
		getAmbientVolume = function(): number
			return volume
		end,
		getAmbientSound = function(): any
			return at
		end,
		getX = function(self: any): number
			return self.x
		end,
		getY = function(self: any): number
			return self.y
		end,
	}
end

type Place = {
	sounds: { any },
	all: { any },
	-- What is heard now: of each sound its volume as it glides, where it comes from, and how loud it is to be.
	old: { [any]: any },
	new: { [any]: any },
	-- A pass of both.
	pass: () -> (),
	-- How often a source was asked since the last look, by each.
	asked: () -> (number, number),
	add: (source: any) -> (),
}

-- Halls of machines, with belts between them, over 300 by 60 tiles: 2,700 sources with four sounds, as loud as those of the game's are.
local function factory(seed: number): Place
	local random = dice(seed)
	local sounds = { sound(), sound(), sound(40), sound() }
	local all: { any } = {}
	for i = 1, 1800 do
		-- belts: a row every fourth tile
		all[i] = building(sounds[1], (i % 300) * TILE, (i // 300) * 10 * TILE, 0.002 + (i % 3) * 0.001)
	end
	for _ = 1, 900 do
		local kind = random(2, 4)
		-- a sound's machines stand together, as they do
		local x = random(0, 60) + (random(0, 1) * 3 + kind - 2) * 50
		table.insert(all, building(sounds[kind], x * TILE, random(0, 60) * TILE, random(4, 30) / 1000))
	end
	local first, second = AudioThread.new(), AudioThread.new()
	local place: any = { sounds = sounds, all = all, old = {}, new = {} }
	function place.add(source: any)
		first.sources:add(source)
		second.sources:add(source)
	end
	for _, each in all do
		place.add(each)
	end
	local function glide(found: { [any]: any }, thread: any)
		local comes = {}
		for _, data in thread.outputData do
			comes[data.sound] = data
		end
		for _, each in sounds do
			local data, now = comes[each], found[each] or { volume = 0, wants = 0, pan = 0, pitch = 1 }
			found[each] = now
			now.wants = if data ~= nil then data.volume else 0
			now.volume += (now.wants - now.volume) * GLIDE
			if data ~= nil then
				now.pan = each:calcPan(data.sumX / data.total, data.sumY / data.total)
				now.pitch = data.pitch / data.totalVolume
			end
		end
	end
	local before, asks = 0, { 0, 0 }
	local function since(): number
		local sum = 0
		for _, each in all do
			sum += each.asked
		end
		local out = sum - before
		before = sum
		return out
	end
	function place.pass()
		since()
		local slice = AudioThread.SLICE
		AudioThread.SLICE = math.huge
		first:doLoop()
		AudioThread.SLICE = slice
		asks[1] += since()
		glide(place.old, first)
		second:hum(CELL)
		asks[2] += since()
		glide(place.new, second)
	end
	function place.asked(): (number, number)
		local a, b = asks[1], asks[2]
		asks = { 0, 0 }
		return a, b
	end
	return place
end

local function listens(test: () -> ()): () -> ()
	return function()
		Core.app = {
			isHeadless = function(): boolean
				return false
			end,
		}
		Core.audio = { falloff = 16000 }
		Core.camera = { position = { x = 0, y = 30 * TILE }, width = 110 * TILE, height = 62 * TILE }
		test()
	end
end

-- How far apart the two are at most, in volume and in pan, where there is something to hear.
local function apart(place: Place): (number, number, number)
	local volume, ratio, pan = 0, 1, 0
	for _, each in place.sounds do
		local old, new = place.old[each], place.new[each]
		volume = math.max(volume, math.abs(old.volume - new.volume))
		if old.volume > 0.02 then
			ratio = math.max(ratio, old.volume / new.volume, new.volume / old.volume)
			pan = math.max(pan, math.abs(old.pan - new.pan))
			assert.equal(new.pitch, 1)
		end
	end
	return volume, ratio, pan
end

return keep({ Core }, {
	["over a flight across a factory each loop is as loud as before to half a decibel, and from the same side"] = listens(
		function()
			local place = factory(1)
			for _ = 1, 3 * SECOND do
				place.pass()
			end
			local most, loudest = 0, 0
			for i = 0, 20 * SECOND do
				-- Fifteen tiles a second, up and down between the halls.
				Core.camera.position.x = i * 15 * TILE / SECOND
				Core.camera.position.y = (30 + 25 * math.sin(i / 60)) * TILE
				place.pass()
				local volume, ratio, pan = apart(place)
				-- 0.5 dB is 1.06 in volume.
				assert.truthy(ratio < 1.06, `{i}: {ratio}`)
				assert.truthy(volume < 0.02, `{i}: {volume}`)
				assert.truthy(pan < 0.03, `{i}: {pan}`)
				most = math.max(most, ratio)
				for _, each in place.sounds do
					loudest = math.max(loudest, place.old[each].volume)
				end
			end
			assert.truthy(loudest > 0.3 and loudest < 1, loudest)
		end
	),

	["machines that stop, go on, go and come are heard as before but for a few hundredths of the volume, and silence comes"] = listens(
		function()
			local place, random = factory(2), dice(3)
			Core.camera.position.x = 100 * TILE
			for _ = 1, 3 * SECOND do
				place.pass()
			end
			for i = 1, 20 * SECOND do
				for _ = 1, 5 do
					local each = place.all[random(1, #place.all)]
					each.on = not each.on
				end
				if i % 10 == 0 then
					place.all[random(1, #place.all)].stands = false
					local near = Core.camera.position
					local other = building(place.sounds[2], near.x + random(-20, 20) * TILE, near.y, 0.02)
					table.insert(place.all, other)
					place.add(other)
				end
				place.pass()
				local volume, _, pan = apart(place)
				assert.truthy(volume < 0.04, `{i}: {volume}`)
				assert.truthy(pan < 0.06, `{i}: {pan}`)
			end
			-- And all at once, as when the power goes: nine tenths of it within a second, and the rest, from more than 64 tiles off, within three.
			local before = 0
			for _, each in place.sounds do
				before += place.new[each].wants
			end
			for _, each in place.all do
				each.on = false
			end
			for _ = 1, SECOND do
				place.pass()
			end
			local left = 0
			for _, each in place.sounds do
				left += place.new[each].wants
			end
			assert.truthy(left < before / 10, `{left} of {before}`)
			for _ = 1, 3 * SECOND do
				place.pass()
			end
			for _, each in place.sounds do
				assert.equal(place.new[each].wants, 0)
			end
		end
	),

	["a second of a large factory asks an eighth of what it did, and no pass more than its share"] = listens(function()
		local place = factory(1)
		Core.camera.position.x = 100 * TILE
		for _ = 1, 4 * SECOND do
			place.pass()
		end
		place.asked()
		local most = 0
		for _ = 1, 3 * SECOND do
			local before = 0
			for _, each in place.all do
				before += each.asked
			end
			place.pass()
			local after = 0
			for _, each in place.all do
				after += each.asked
			end
			most = math.max(most, after - before - #place.all)
		end
		local old, new = place.asked()
		assert.equal(old, 3 * SECOND * #place.all)
		assert.truthy(new * 8 < old, `{new} of {old}`)
		assert.truthy(most < 400, most)
	end),

	["a small factory is asked in every pass, and what it comes to is upstream's"] = listens(function()
		local at = { sound(), sound(40) }
		local first, second, all = AudioThread.new(), AudioThread.new(), {}
		for i = 1, 60 do
			all[i] = building(at[i % 2 + 1], (i % 10) * 24, 200 + (i // 10) * 24, 0.01)
			first.sources:add(all[i])
			second.sources:add(all[i])
		end
		local random = dice(5)
		for turn = 1, 200 do
			for _ = 1, 3 do
				local each = all[random(1, 60)]
				each.on = not each.on
			end
			Core.camera.position.x += random(-1, 1) * 8
			first:doLoop()
			second:hum(CELL)
			assert.equal(first.outputData.size, second.outputData.size)
			for _, data in first.outputData do
				for _, other in second.outputData do
					if other.sound == data.sound then
						assert.near(other.volume, data.volume, 0.02 * data.volume, `{turn}`)
						assert.near(other.sumX / other.total, data.sumX / data.total, 8)
					end
				end
			end
		end
	end),

	["one that is carried elsewhere hums there, those that are gone are let go, and one without a file is asked for nothing"] = listens(
		function()
			local thread, at = AudioThread.new(), sound()
			local one, other = building(at, 0, 240, 0.1), building(at, 8, 240, 0.1)
			local mute = building(Sound.new(), 0, 240, 0.1)
			for _, each in { one, other, mute } do
				thread.sources:add(each)
			end
			local function pass(times: number)
				for _ = 1, times do
					thread:hum(CELL)
				end
			end
			pass(1)
			assert.equal(thread.outputData.size, 1)
			assert.near(thread.outputData:first().volume, 0.2, 1e-9)
			one.x = 4000
			pass(6)
			assert.near(thread.outputData:first().volume, 0.1 + 0.1 * 16000 / 4000 ^ 2, 1e-6)
			one.stands, other.stands, mute.stands = false, false, false
			pass(61)
			assert.equal(thread.outputData.size, 0)
			assert.equal(thread.hums:size(), 0)
			assert.equal(#thread.hums.groups, 0)
			assert.equal(mute.asked, 0)
		end
	),
})
