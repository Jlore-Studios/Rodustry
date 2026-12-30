--!strict
-- Rodustry: original file (GPL-3.0).
-- When a slow client draws its world less often, and when as often as ever again (roblox/client/Slow). That Stage does so is
-- WorldView.spec's.
local assert = require("../assert")
local CrowdUnits = require("../../src/view/CrowdUnits")
local Core = require("../../src/core/arc/Core") :: any
local host = require("./host")
local keep = require("../keep")
local Load = require("../../src/view/Load") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local Vars = require("../../src/core/Vars") :: any

-- How far apart the game's frames are, in seconds.
local APART = 0.06

-- What a frame of the game's costs that draws the world, and one that doesn't.
local function costs(Slow: any, drawn: number, rests: number)
	for _ = 1, 300 do
		Slow.cost(true, drawn)
		Slow.cost(false, rests)
	end
end

-- The module, and what runs it: frames that come so often, of which the game has that part, for so many seconds. It says each step that it
-- came to meanwhile. The world's picture is a third of what the game costs.
local function setup(): (any, (fps: number, part: number, seconds: number) -> string)
	local Slow = host.new().load("roblox/client/Slow")
	Slow.reset()
	costs(Slow, 0.04, 0.02)
	return Slow,
		function(fps: number, part: number, seconds: number): string
			local steps, last = "", Slow.step()
			for _ = 1, math.round(fps * seconds) do
				Slow.frame(1 / fps, part * APART, APART)
				if Slow.step() ~= last then
					last = Slow.step()
					steps ..= last
				end
			end
			return steps
		end
end

-- With what goes by the load on, and all as it was after it.
local function loads(run: () -> ())
	local from, on, forced = CrowdUnits.FROM, Load.on, Load.forced
	Load.reset()
	Load.on = true
	local ok, why = pcall(run)
	CrowdUnits.FROM, Load.on, Load.forced = from, on, forced
	CrowdUnits.many(0)
	Load.reset()
	assert.truthy(ok, tostring(why))
end

return keep({ Core, Vars }, {
	["late frames have the world wait, by steps, and it is drawn as ever once there is time"] = function()
		local Slow, run = setup()
		assert.equal({ run(60, 0.4, 20), Slow.waits() }, { "", 0 } :: { any })
		-- As fast as a laptop in a large fight.
		assert.equal(run(41, 0.4, 20), "")
		Slow.reset()
		costs(Slow, 0.04, 0.02)
		-- One step at a time, each after it has been seen what the last one did.
		assert.equal({ run(15, 0.6, 1.2), Slow.waits() }, { "1", 9 } :: { any })
		assert.equal({ run(15, 0.6, 1), Slow.waits() }, { "2", 13 } :: { any })
		assert.equal(run(15, 0.6, 20), "")
		assert.equal(run(60, 0.4, 2), "")
		assert.equal({ run(60, 0.4, 8), Slow.waits() }, { "10", 0 } :: { any })
	end,

	["a step that helps stays, though frames are no longer late"] = function()
		local _, run = setup()
		assert.equal(run(20, 0.6, 1.2), "1")
		assert.equal(run(32, 0.5, 120), "")
		assert.equal(run(44, 0.4, 120), "")
	end,

	["the second step is for a client that is far too late with the first, and is taken back sooner"] = function()
		local _, run = setup()
		-- A laptop in a fight of 400 units, which has 24 without a step and 28 with the first.
		assert.equal(run(22, 0.6, 1.2), "1")
		assert.equal(run(25, 0.6, 120), "")
		-- A phone in one, and then in a smaller one.
		assert.equal(run(12, 0.8, 5), "2")
		assert.equal(run(24, 0.6, 120), "")
		assert.equal(run(31, 0.5, 5), "1")
		assert.equal(run(27, 0.5, 120), "")
	end,

	["where the game has little of the time, the world is drawn as ever"] = function()
		local _, run = setup()
		-- Roblox itself is late.
		assert.equal(run(20, 0.3, 60), "")
		-- A screen that shows no more than 30 frames a second, on which there is time again.
		assert.equal(run(15, 0.6, 5), "12")
		assert.equal(run(30, 0.4, 60), "1")
		assert.equal(run(30, 0.2, 10), "0")
	end,

	["where the world's picture costs little, no step is taken, and one that saves nothing any more is taken back"] = function()
		local Slow, run = setup()
		-- As who looks away from a fight of 400 units, on a phone three times as slow as a laptop.
		costs(Slow, 0.105, 0.1)
		assert.near(Slow.saves(), 0.00125, 1e-5)
		assert.equal(run(9, 1.1, 60), "")
		-- They look at it again, and away.
		costs(Slow, 0.14, 0.1)
		assert.equal(run(9, 1.1, 5), "12")
		costs(Slow, 0.112, 0.1)
		assert.equal(run(9, 1.1, 30), "")
		costs(Slow, 0.103, 0.1)
		assert.equal(run(9, 1.1, 30), "10")
		-- Nothing is known where the world is drawn in each frame, or in none.
		Slow.reset()
		Slow.cost(true, 0.1)
		assert.equal(run(9, 1.1, 30), "")
	end,

	["frames that cost now more and now less don't look as if a picture was dear"] = function()
		local Slow, run = setup()
		local rand = Rand.new(7)
		-- Ten minutes of nine frames a second, each of 60 to 140 ms, whether it draws or not. By chance it may be wrong once.
		local steps = ""
		costs(Slow, 0.1, 0.1)
		for _ = 1, 600 do
			for i = 1, 9 do
				Slow.cost(i % 2 == 0, rand:random(0.06, 0.14))
			end
			steps ..= run(9, 1.1, 1)
		end
		assert.truthy(#steps <= 4, steps)
		-- With a picture that costs 40 ms it is right all the same, and stays so.
		steps = ""
		for _ = 1, 600 do
			for i = 1, 9 do
				Slow.cost(i % 2 == 0, rand:random(0.06, 0.14) + if i % 2 == 0 then 0.04 else 0)
			end
			steps ..= run(9, 1.1, 1)
		end
		assert.equal(string.sub(steps, -2), "12")
		assert.truthy(#steps <= 4, steps)
	end,

	["a client that is late without a step and has time with it doesn't go back and forth"] = function()
		local Slow, run = setup()
		-- 25 frames a second as ever, and 50 with a step.
		local changes, last = 0, 0
		local late, seconds = 0, 0
		for _ = 1, 600 do
			local slow = Slow.step() == 0
			run(if slow then 25 else 50, 0.5, 1)
			seconds += 1
			late += if slow then 1 else 0
			if Slow.step() ~= last then
				last = Slow.step()
				changes += 1
			end
		end
		-- Ten minutes: at first it tries again after some seconds, and in the end once a minute.
		assert.truthy(changes <= 32, `{changes} changes`)
		assert.truthy(late <= 40, `late for {late} seconds`)
	end,

	["a single long frame, as when a world loads, changes nothing"] = function()
		local Slow, run = setup()
		Slow.frame(9, APART, APART)
		assert.equal(run(60, 0.9, 5), "")
	end,

	["who has something in hand has the world drawn as ever"] = function()
		local Slow, run = setup()
		assert.equal(run(15, 0.6, 5), "12")
		local PlaceMode = require("../../src/core/input/PlaceMode") :: any
		local function input(): any
			return {
				block = nil,
				mode = PlaceMode.none,
				commandRect = false,
				selectPlans = { size = 0 },
				linePlans = { size = 0 },
			}
		end
		Vars.control = { input = input() }
		assert.equal(Slow.waits(), 13)
		-- DesktopInput has none until it needs one.
		Vars.control.input.mode = nil
		assert.equal(Slow.waits(), 13)
		for name, value in
			{
				block = {},
				mode = PlaceMode.breaking,
				commandRect = true,
				selectPlans = { size = 1 },
				linePlans = { size = 1 },
			} :: { [string]: any }
		do
			Vars.control.input = input()
			Vars.control.input[name] = value
			assert.equal(Slow.waits(), 0, name)
		end
	end,

	["the picture of a crowd waits by the load, the longer the larger it is, and not for long while the player shoots or turns"] = function()
		local Slow = host.new().load("roblox/client/Slow")
		Slow.reset()
		local dead = false
		local player: any = { shooting = false, unit = { rotation = 350 } }
		function player.dead(): boolean
			return dead
		end
		local client = true
		Vars.player = player
		Vars.net = {
			client = function(): boolean
				return client
			end,
		}
		Slow.pictured()
		local function waits(seen: number, forced: number?): number
			Load.forced = forced or 1
			Load.frame(1 / 60, 1 / 60)
			CrowdUnits.many(seen)
			return Slow.waits()
		end
		loads(function()
			CrowdUnits.FROM = nil
			assert.equal(waits(400), 0)
			CrowdUnits.FROM = 40
			assert.equal({ waits(39), waits(40), waits(100), waits(160), waits(400) }, { 0, 6, 7.5, 9, 9 })
			-- By how much there is to do. Up to every other frame it is as ever.
			assert.equal({ waits(400, 0), waits(400, 0.2), waits(400, 0.5), waits(400, 0.75) }, { 0, 0, 4.5, 6.75 })
			-- It turned past 0 by 2 degrees, and by 14.
			player.unit.rotation = 352
			assert.equal(waits(400), 9)
			player.unit.rotation = 4
			assert.equal({ waits(400), waits(400, 0.5), waits(400, 0.25) }, { 6, 3, 0 })
			Slow.pictured()
			assert.equal(waits(400), 9)
			player.shooting = true
			assert.equal(waits(400), 6)
			dead = true
			assert.equal(waits(400), 9)
			player.shooting = false
			-- A game of one's own has no such units.
			client = false
			assert.equal(waits(400), 0)
			client = true
			-- One that is late waits for longer, and one with something in hand doesn't.
			costs(Slow, 0.04, 0.02)
			for _ = 1, 40 do
				Slow.frame(1 / 15, 0.6 * APART, APART)
			end
			assert.equal(waits(400), 13)
			Vars.control = { input = { block = {}, selectPlans = { size = 0 }, linePlans = { size = 0 } } }
			assert.equal(waits(400), 0)
			Vars.control = nil
			Slow.reset()
			-- The switches.
			Load.on = false
			assert.equal(waits(400), 0)
			Load.on = true
			Slow.CROWD = 0
			assert.equal(waits(400), 0)
		end)
	end,

	["a crowd waits before the screen's frames are late, not on a fast computer, and it comes and goes slowly"] = function()
		local Slow = host.new().load("roblox/client/Slow")
		Slow.reset()
		Vars.player = nil
		Vars.net = {
			client = function(): boolean
				return true
			end,
		}
		loads(function()
			CrowdUnits.FROM = 40
			CrowdUnits.many(400)
			-- So many seconds with that many frames of the screen's, and of the game's. What the wait is then, and how much it changed at once.
			local function run(fps: number, own: number, seconds: number): (number, number)
				local most, last = 0, Slow.waits()
				for _ = 1, seconds * fps do
					Load.frame(1 / fps, 1 / own)
					local waits = Slow.waits()
					-- Up to 2 ticks are every other frame, so it begins and ends there.
					most, last = math.max(most, math.abs(math.max(waits, 2) - math.max(last, 2))), waits
				end
				return Slow.waits(), most
			end
			assert.equal((run(60, 60, 30)), 0)
			assert.equal((run(60, 40, 30)), 0)
			-- The screen has 60, and the game 20.
			local waits, most = run(60, 20, 2)
			assert.near(waits, 4.5, 0.1)
			assert.truthy(most < 0.04, tostring(most))
			assert.equal((run(60, 20, 10)), 9)
			assert.equal((run(60, 60, Load.WAIT)), 9)
			waits, most = run(60, 60, Load.DOWN / 2)
			assert.truthy(waits > 4 and waits < 6 and most < 0.04, waits .. " " .. most)
			assert.equal((run(60, 60, Load.DOWN)), 0)
		end)
	end,

	["a host whose world is only looked at says how long it waits at the least, and how much is spared"] = function()
		local Slow, run = setup()
		Vars.control, Vars.player = nil, nil
		Vars.net = {
			client = function(): boolean
				return true
			end,
		}
		loads(function()
			Slow.least, Load.least = 4, 0.5
			CrowdUnits.many(0)
			Load.frame(1 / 60, 1 / 60)
			assert.equal({ Load.level, Slow.waits() }, { 0.5, 4 })
			-- A late one waits as long as ever.
			assert.equal({ run(20, 0.8, 20), Slow.waits() }, { "12", 13 } :: { any })
			for _ = 1, 60 * Load.UP do
				Load.frame(1 / 20, 1 / 20)
			end
			assert.equal(Load.level, 1)
		end)
		Load.least = 0
	end,

	["who drags something is to see it at once, and who shoots isn't dragging"] = function()
		local Slow = setup()
		Vars.control, Vars.player = nil, nil
		assert.equal({ Slow.busy(false), Slow.busy(true) }, { false, true })
		Vars.player = { shooting = true }
		assert.equal({ Slow.busy(false), Slow.busy(true) }, { false, false })
		-- With a block in hand it doesn't matter.
		Vars.control = { input = { block = {}, selectPlans = { size = 0 }, linePlans = { size = 0 } } }
		assert.equal({ Slow.busy(false), Slow.busy(true) }, { true, true })
	end,
})
