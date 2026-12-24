--!strict
-- Rodustry: original file (GPL-3.0).
-- How much of each of Roblox's frames the game has (roblox/client/Share), with a made-up game and computer by a clock of their own.
local assert = require("../assert")
local host = require("./host")

type Played = {
	Pace: any,
	Share: any,
	Breaks: any,
	pace: any,
	-- What the script took of each frame, how long each was, and how many of the game's have ended.
	scripts: { number },
	lengths: { number },
	games: number,
	-- What a frame of the game's costs, and Roblox's own part.
	cost: number,
	roblox: number,
	-- What of it can't be cut.
	piece: number,
	-- What the frame waits for besides, whatever our script does: the graphics card.
	card: number,
	run: (count: number) -> (),
}

local function played(cost: number, roblox: number): Played
	local world = host.new()
	local clock = 0
	world.os = {
		clock = function(): number
			return clock
		end,
	}
	local self: any = {
		Pace = world.load("roblox/client/Pace"),
		Share = world.load("roblox/client/Share"),
		Breaks = world.load("roblox/client/Breaks"),
		scripts = {},
		lengths = {},
		games = 0,
		cost = cost,
		roblox = roblox,
		piece = 0.0002,
		card = 0,
	}
	self.pace = self.Pace.new(function()
		for _ = 1, math.round(self.cost / self.piece) do
			self.Breaks.slice()
			clock += self.piece
		end
		self.games += 1
	end, function() end)
	local seconds = 1 / 60
	function self.run(count: number)
		table.clear(self.scripts)
		table.clear(self.lengths)
		self.games = 0
		for _ = 1, count do
			local since = clock
			self.pace:step(seconds)
			local script = clock - since
			seconds = math.max(1 / 60, script + self.roblox, self.card)
			table.insert(self.scripts, script)
			table.insert(self.lengths, seconds)
		end
	end
	return self
end

local function mean(values: { number }): number
	local sum = 0
	for _, value in values do
		sum += value
	end
	return sum / #values
end

return {
	["whoever is late gives back what they are late by, and is on time"] = function()
		local it = played(0.007, 0.0126)
		it.run(60)
		assert.truthy(mean(it.lengths) > 0.018, tostring(mean(it.lengths)))
		it.run(600)
		it.run(600)
		assert.truthy(mean(it.lengths) < it.Share.LATE, tostring(mean(it.lengths)))
		-- The game still has thirty of its frames a second.
		local span = mean(it.lengths) * 600
		assert.truthy(it.games / span > 29, tostring(it.games / span))
	end,

	["whoever is on time gives nothing back"] = function()
		local it = played(0.007, 0.009)
		it.run(1200)
		assert.equal(it.pace.share.spared, 0)
	end,

	["the game's frames don't become rarer than 30 a second, however late Roblox's are"] = function()
		-- 12 ms of the game, of which 6 in each frame are 27 a second already.
		local it = played(0.012, 0.0126)
		it.run(1200)
		assert.equal(it.pace.share.spared, 0)
		-- And 8 ms with 17 of Roblox's: it would have to give back all.
		it = played(0.008, 0.017)
		it.run(600)
		it.run(600)
		assert.truthy(it.pace.share.spared > 0)
		local span = mean(it.lengths) * 600
		assert.truthy(it.games / span > 28.5, tostring(it.games / span))
	end,

	["where frames aren't shorter for it the game takes it all back, and tries it seldom"] = function()
		local it = played(0.007, 0.008)
		it.card = 0.021
		local saved, tries, before = 0, 0, 0
		for _ = 1, 200 do
			it.run(48)
			local spared = it.pace.share.spared
			saved += if spared > 0 then 1 else 0
			tries += if spared > 0 and before == 0 then 1 else 0
			before = spared
		end
		-- 200 seconds.
		assert.truthy(tries >= 1 and tries <= 6, tostring(tries))
		assert.truthy(saved <= 12, tostring(saved))
	end,

	["one second in which something else takes long doesn't have the game take it all back"] = function()
		local it = played(0.007, 0.0126)
		it.run(60)
		assert.truthy(it.pace.share.spared > 0.001)
		it.roblox = 0.016
		it.run(50)
		it.roblox = 0.0126
		it.run(120)
		assert.truthy(it.pace.share.spared > 0.001, tostring(it.pace.share.spared))
	end,

	["a long frame now and then isn't the game's, and nothing is given back for it"] = function()
		-- Sector 27's core: 60 frames a second, and one that takes 50 ms twice a second or so, which makes each second late by the mean.
		local it = played(0.0035, 0.009)
		for _ = 1, 60 do
			it.run(24)
			it.roblox = 0.05
			it.run(1)
			it.roblox = 0.009
			assert.equal(it.pace.share.spared, 0)
		end
	end,

	["a single late second isn't believed before the next one is late too"] = function()
		local it = played(0.0035, 0.009)
		it.run(120)
		it.roblox = 0.017
		it.run(24)
		it.roblox = 0.009
		it.run(120)
		assert.equal(it.pace.share.spared, 0)
	end,

	["pieces that can't be cut take more than the game's share, and don't hide how late it is"] = function()
		local it = played(0.0056, 0.0135)
		it.piece = 0.0014
		it.run(1200)
		-- 4 ms are there for it, and it needs 2.8 for thirty frames a second.
		it.run(600)
		assert.truthy(mean(it.lengths) < it.Share.LATE + 0.0002, tostring(mean(it.lengths)))
	end,

	["what the game costs differs from second to second, and it gives back as much all the same"] = function()
		local it = played(0.0085, 0.0135)
		it.run(600)
		local games, seconds = 0, 0
		for i = 1, 60 do
			it.cost = if i % 2 == 0 then 0.0079 else 0.0091
			it.run(30)
			games += it.games
			seconds += mean(it.lengths) * 30
		end
		-- As few as may be, or there would be more of Roblox's. It leaves alone what is less than 0.3 ms of the 4.7 it has here, so there can be
		-- 6 in 100 more than thirty.
		assert.truthy(games / seconds < 30 * (1 + 0.3 / 4.7), tostring(games / seconds))
		assert.truthy(games / seconds > 29, tostring(games / seconds))
	end,

	["a dear half second is over when it is over, and the game doesn't keep the time for it"] = function()
		local it = played(0.0076, 0.0135)
		it.run(600)
		local spared, looks = 0, 0
		for i = 1, 80 do
			it.cost = if i % 4 == 0 then 0.0105 else 0.0076
			it.run(30)
			if i % 4 ~= 0 then
				spared += it.pace.share.spared
				looks += 1
			end
		end
		-- 1.4 ms in between, and 0.8 if each dear one were to stay in the mean.
		assert.truthy(spared / looks > 0.0011, tostring(spared / looks))
	end,

	["once there is room again, the game takes it back step by step"] = function()
		local it = played(0.007, 0.0126)
		it.run(900)
		assert.truthy(it.pace.share.spared > 0.001)
		it.roblox = 0.008
		it.run(6000)
		assert.equal(it.pace.share.spared, 0)
	end,

	["while there is no more room, the tries to take some back become seldom"] = function()
		local it = played(0.007, 0.0126)
		it.run(1200)
		it.run(6000)
		local late = 0
		for _, seconds in it.lengths do
			late += if seconds > it.Share.LATE then 1 else 0
		end
		assert.truthy(late < 300, tostring(late))
	end,

	["a press has the game's whole budget until the frame that hears it is over"] = function()
		local it = played(0.007, 0.0126)
		it.run(1200)
		assert.truthy(math.max(table.unpack(it.scripts, 1100)) < 0.005)
		it.pace:hurry()
		it.run(1)
		assert.near(it.scripts[1], 0.006, 0.0003)
		assert.truthy(it.pace.hurries ~= nil)
		it.run(8)
		assert.equal(it.pace.hurries, nil)
		it.run(1)
		assert.truthy(it.scripts[1] < 0.005, tostring(it.scripts[1]))
	end,

	["who handles something in the world has all of it for as long"] = function()
		local it = played(0.007, 0.0126)
		it.run(1200)
		local handles = true
		it.pace.eager = function(): boolean
			return handles
		end
		it.run(5)
		assert.near(it.scripts[5], 0.006, 0.0003)
		handles = false
		it.run(1)
		assert.truthy(it.scripts[1] < 0.005, tostring(it.scripts[1]))
	end,

	["presses don't make it think that giving back is no help"] = function()
		local it = played(0.007, 0.0126)
		-- The first second of it, in which it is found that frames are late, and then some presses a second.
		it.run(56)
		for _ = 1, 200 do
			it.pace:hurry()
			it.run(12)
			assert.equal(it.pace.share.rests, 0)
		end
		assert.truthy(it.pace.share.spared > 0.001, tostring(it.pace.share.spared))
	end,

	["if the game's frames become dearer it has enough for thirty of them at once"] = function()
		local it = played(0.004, 0.0136)
		it.run(1200)
		assert.truthy(it.pace.share.spared > 0.001, tostring(it.pace.share.spared))
		-- As when a fight begins: 7 ms each are 3.7 of each of Roblox's.
		it.cost = 0.007
		it.run(60)
		it.run(60)
		local span = mean(it.lengths) * 60
		assert.truthy(it.games / span > 28, tostring(it.games / span))
	end,

	["the game goes on when its budget becomes less than what is given back"] = function()
		local it = played(0.007, 0.0126)
		it.run(1200)
		assert.truthy(it.pace.share.spared > 0.001)
		it.Pace.BUDGET = 0.001
		it.run(3)
		assert.truthy(math.min(table.unpack(it.scripts)) > 0, "it stands")
	end,

	["a long halt says nothing, and another world begins anew"] = function()
		local it = played(0.007, 0.009)
		it.run(30)
		it.pace:step(5)
		it.run(300)
		assert.equal(it.pace.share.spared, 0)
		it.roblox = 0.0126
		it.run(900)
		assert.truthy(it.pace.share.spared > 0)
		it.pace:forget()
		assert.equal(it.pace.share.spared, 0)
	end,
}
