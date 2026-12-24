--!strict
-- Rodustry: original file (GPL-3.0).
-- Where a client shows what moves while the game's frame takes several of the screen's (src/view/Glides): evenly, a little late, never
-- further than the game had it, and the player's own unit without being late.
local DrawList = require("../../src/view/DrawList") :: any
local Glides = require("../../src/view/Glides") :: any
local assert = require("../assert")

local FRAME = 1 / 60

type Thing = { x: number, y: number }

-- A list that these entities own a thing each of, where they are.
local function drawn(things: { Thing }): any
	return {
		owned = #things,
		entities = things,
		entityX = (function(): { number }
			local out = {}
			for i, thing in things do
				out[i] = thing.x
			end
			return out
		end)(),
		entityY = (function(): { number }
			local out = {}
			for i, thing in things do
				out[i] = thing.y
			end
			return out
		end)(),
		shift = function(self: any, xs: { number }, ys: { number })
			self.shifted = { table.clone(xs), table.clone(ys) }
		end,
	}
end

return {
	["with a game whose frame is done in the screen's own, everything is just where it is"] = function()
		local own = Glides.Ahead.new()
		local a, b, mine: Thing = { x = 0.1, y = 7 }, { x = 3, y = 0.3 }, { x = 5.7, y = 1 / 3 }
		local glides = Glides.new(function(entity: any): any
			return if entity == mine then own else nil
		end)
		for n = 1, 50 do
			local now = n * FRAME
			a.x += 0.1 + n / 700
			b.y -= 0.37
			mine.x += 1 / 3
			own:set(mine.x, mine.y, 20, 0, now, now)
			glides:aim(now, now, mine.x + 0.7, mine.y, 300, if n % 20 < 10 then own else nil)
			glides:advance(now, FRAME)
			local list = drawn({ a, b, mine })
			glides:adopt(list, now)
			assert.equal(list.shifted, nil)
			assert.equal({ glides.x[1], glides.y[2], glides.x[3] }, { a.x, b.y, mine.x })
			assert.equal({ glides.eye.x, glides.eye.y, glides.eye.height }, { mine.x + 0.7, mine.y, 300 })
		end
	end,

	["what goes at one speed is shown so, though the game's frames are uneven, and waits for none"] = function()
		local thing: Thing = { x = 0, y = 0 }
		local glides = Glides.new()
		glides:adopt(drawn({ thing }), 0)
		local at, now, spans = 0, 0, { 3, 2, 3, 4, 2, 3, 3 }
		local before, slowest, fastest = 0, math.huge, 0
		for n = 1, 200 do
			local span = spans[n % #spans + 1]
			-- The game has its places as of the beginning of its frame, and says so a frame of the screen later.
			for f = 1, span do
				now += FRAME
				if f == 1 then
					at = now
				elseif f == 2 then
					thing.x = at * 60
					glides:aim(at, now, 0, 0, 100)
				end
				glides:advance(now, FRAME)
				local x = glides.x[1]
				assert.truthy(x <= thing.x + 1e-9, "never further than the game had it")
				if n > 60 then
					slowest, fastest = math.min(slowest, x - before), math.max(fastest, x - before)
				end
				before = x
			end
		end
		-- One unit a frame, give or take the twentieth that it makes up for being late with.
		assert.truthy(slowest > 0.94 and fastest < 1.06, `{slowest} to {fastest}`)
		-- And it isn't later than it has to be: the longest of the game's frames, the one of the screen's, and SPARE.
		assert.truthy(now * 60 - before < 7, `{now * 60 - before} frames late`)
	end,

	["it waits at the game's last place if that takes long, and then goes on without a jump"] = function()
		local thing: Thing = { x = 0, y = 0 }
		local glides = Glides.new()
		glides:adopt(drawn({ thing }), 0)
		local now = 0
		local function frame(aims: boolean): number
			local before = glides.x[1]
			now += FRAME
			if aims then
				thing.x = now * 60
				glides:aim(now, now, 0, 0, 100)
			end
			glides:advance(now, FRAME)
			return glides.x[1] - before
		end
		for _ = 1, 30 do
			frame(true)
		end
		for _ = 1, 12 do
			assert.equal(frame(false), 0)
		end
		for _ = 1, 10 do
			local went = frame(true)
			assert.truthy(went > 0 and went < 1.06, tostring(went))
		end
	end,

	["what was put elsewhere is there at once, and so is what comes from nowhere"] = function()
		local thing: Thing = { x = 0, y = 0 }
		local glides = Glides.new()
		glides:adopt(drawn({ thing }), 0)
		thing.x = Glides.Ahead.FAR + 1
		glides:aim(1, 1, 500, 0, 100)
		assert.equal({ glides.x[1], glides.eye.x }, { thing.x, 500 })
		local new: Thing = { x = 3, y = 4 }
		glides:adopt(drawn({ thing, new }), 1)
		assert.equal({ glides.x[2], glides.y[2] }, { 3, 4 })
		-- One that was nowhere is where it is, once it is somewhere.
		local lost: Thing = { x = 0 / 0, y = 0 }
		glides:adopt(drawn({ lost }), 1)
		lost.x = 9
		glides:adopt(drawn({ lost }), 1)
		assert.equal(glides.x[1], 9)
	end,

	["a new picture has what the last one had where that was shown, and holds no entity that is gone"] = function()
		local a: Thing, b: Thing = { x = 0, y = 0 }, { x = 5, y = 5 }
		local glides = Glides.new()
		glides:adopt(drawn({ a, b }), 0)
		a.x = 4
		glides:aim(0.04, 0.05, 0, 0, 100)
		glides:advance(0.05, 0.01)
		assert.near(glides.x[1], 1, 1e-9)
		local list = drawn({ b, a })
		glides:adopt(list, 0.05)
		assert.near(list.shifted[1][2], 1, 1e-9)
		assert.equal(list.shifted[1][1], 5)
		-- Its way goes on to where the game has it.
		glides:advance(0.08, 0.03)
		assert.near(glides.x[2], 4, 1e-9)

		glides:adopt(drawn({ b }), 0.05)
		assert.equal({ #glides.entities, glides.entities[1] == b }, { 1, true } :: any)
		glides:clear()
		assert.equal({ #glides.entities, glides.count }, { 0, 0 })
	end,

	["the player's own unit isn't late, and a guess that was wrong is put right without a jump"] = function()
		local mine: Thing = { x = 0, y = 0 }
		local own = Glides.Ahead.new()
		local now, x = 0, 0
		-- It flies at 60 a second, and says so every third frame of the screen.
		for n = 0, 29 do
			now += FRAME
			if n % 3 == 0 then
				mine.x = now * 60
				own:set(mine.x, 0, 60, 0, now, now)
			end
			x = own:where(now)
			assert.near(x, now * 60, 1e-9)
		end
		-- It stands before a wall, which nobody knew.
		local stands = mine.x + 1
		local before = x
		for n = 0, 29 do
			now += FRAME
			if n % 3 == 0 then
				own:set(stands, 0, 0, 0, now, now)
			end
			x = own:where(now)
			assert.truthy(math.abs(x - before) <= 1.01, `from {before} to {x}`)
			before = x
		end
		assert.near(x, stands, 0.01)
		-- It was put there, as by a new core.
		own:set(500, 0, 0, 0, now, now)
		assert.equal(own:where(now), 500)
		-- Another unit begins where it is.
		own:forget()
		own:set(510, 0, 0, 0, now, now)
		assert.equal(own:where(now), 510)
	end,

	["the camera that goes along with the player's unit has it stand still on the screen"] = function()
		local own = Glides.Ahead.new()
		local glides = Glides.new()
		local now = 0
		for n = 0, 120 do
			now += FRAME
			if n % 3 == 0 then
				local x = now * 200
				own:set(x, 0, 200, 0, now, now)
				glides:aim(now, now, x - 12, 0, 300, own)
			end
			glides:advance(now, FRAME)
			assert.near(own:where(now) - glides.eye.x, 12, 1e-9)
		end
		-- Once it goes its own way it begins where it was, and glides.
		local before = glides.eye.x
		now += FRAME
		glides:aim(now, now, before + 40, 0, 300, nil)
		assert.equal(glides.eye.x, before)
		for _ = 1, 30 do
			glides:advance(now, FRAME)
			assert.truthy(glides.eye.x - before < 41)
		end
		assert.near(glides.eye.x, before + 40, 1e-9)
		-- And one that is put somewhere is there, and goes on from there.
		glides:put(7, 8, 200, now)
		assert.equal({ glides.eye.x, glides.eye.y, glides.eye.height }, { 7, 8, 200 })
	end,

	["on a slow client the parts take turns: none is further from its place than it may be, or goes back, and half as many move"] = function()
		local own = Glides.Ahead.new()
		-- 40 that go from 2 to 158 pixels a second, one that is as fast as a bullet, one that is pointed at, and the player's.
		local PIXEL, LONG = 1 / 3, 0.022
		local things: { Thing } = {}
		for n = 1, 43 do
			things[n] = { x = n * 100, y = 5 }
		end
		local bullet, pointed, mine = things[41], things[42], things[43]
		local function speed(n: number): number
			return if n <= 40 then (4 * n - 2) * PIXEL elseif n == 41 then 600 * PIXEL else 80 * PIXEL
		end
		local glides = Glides.new(function(entity: any): any
			return if entity == mine then own else nil
		end)
		local moved, asked, off, offs, most = 0, 0, 0, 0, 0
		local game, last = 0, {}
		for f = 1, 400 do
			local now = f * LONG
			-- The game has a frame in two or three of the screen's.
			local new = f % 5 == 0 or f % 5 == 2
			if new then
				for n, thing in things do
					thing.x += speed(n) * (now - game)
				end
				game = now
				own:set(mine.x, mine.y, speed(43), 0, now, now)
				glides:aim(now, now, 0, 0, 139, nil)
				glides.pointX, glides.pointY = pointed.x, pointed.y + 10
			end
			glides:advance(now, LONG)
			if f % 10 == 0 then
				glides:adopt(drawn(things), now)
				last = table.clone(glides.hereX)
				assert.equal(glides.hereX, glides.x)
				continue
			end
			glides:hold(LONG, PIXEL)
			if f < 100 then
				last = table.clone(glides.hereX)
				continue
			end
			assert.equal(glides.slow, true)
			for n = 1, #things do
				local here = glides.hereX[n]
				local away = (here - glides.x[n]) / PIXEL
				assert.truthy(math.abs(away) <= Glides.MOST + 1e-9, `{n} is {away} pixels off`)
				-- Nothing is beyond the place that the game has it at.
				assert.truthy(n == 43 or here <= glides.toX[n] + 1e-9, tostring(n))
				if n >= 41 then
					assert.equal(away, 0)
				else
					assert.truthy(here >= last[n] - 1e-9, `{n} went back`)
					asked += 1
					moved += if here ~= last[n] then 1 else 0
					off += away
					offs += 1
					most = math.max(most, math.abs(away))
				end
			end
			last = table.clone(glides.hereX)
		end
		assert.truthy(moved / asked < 0.52, tostring(moved / asked))
		-- They are as often ahead as behind.
		assert.truthy(math.abs(off / offs) < 0.35, tostring(off / offs))
		assert.truthy(most > 1, tostring(most))
	end,

	["what stands or stops is in its place within two frames of a slow client, but for a pixel"] = function()
		local thing: Thing = { x = 0, y = 0 }
		local glides = Glides.new()
		glides:adopt(drawn({ thing }), 0)
		local now = 0
		for f = 1, 60 do
			now = f * 0.03
			thing.x += if f < 50 then 0.7 else 0
			glides:aim(now, now, 0, 0, 139, nil)
			glides:advance(now, 0.03)
			glides:hold(0.03, 1 / 3)
		end
		assert.truthy(math.abs(glides.hereX[1] - thing.x) < 1 / 3 + 1e-9, tostring(glides.hereX[1] - thing.x))
	end,

	["a client that keeps up has all in its place, and one that is slow now and then doesn't change its ways all the time"] = function()
		local thing: Thing = { x = 0, y = 0 }
		local glides = Glides.new()
		glides:adopt(drawn({ thing }), 0)
		local now, changes, was = 0, 0, false
		local function screen(seconds: number)
			now += seconds
			thing.x += 0.01
			glides:aim(now, now, 0, 0, 139, nil)
			glides:advance(now, seconds)
			glides:hold(seconds, 1 / 3)
			changes += if glides.slow ~= was then 1 else 0
			was = glides.slow
			if not was then
				assert.equal(glides.hereX[1], glides.x[1])
			end
		end
		-- 60, 144 and 240 pictures a second, and one that is missed every second.
		for _, rate in { 60, 144, 240 } do
			for f = 1, rate * 5 do
				screen(if f % rate == 0 then 2 / rate else 1 / rate)
			end
		end
		assert.equal(changes, 0)
		-- It has 60 while they take turns, and 45 without.
		for _ = 1, 60 * 60 do
			screen(if glides.slow then 1 / 60 else 1 / 45)
		end
		assert.truthy(changes >= 3 and changes <= 12, tostring(changes))
	end,

	["a list whose entities are shown elsewhere has all of theirs there, and nothing else"] = function()
		local list = DrawList.new()
		list:begin()
		local a, b = { x = 10, y = 20 }, { x = -5, y = 0 }
		local texture = { name = "a", width = 8, height = 8 }
		local region = { texture = texture, u = 0, v = 0, u2 = 1, v2 = 1, width = 8, height = 8 }
		local function put(x: number, y: number)
			list:draw(region, x, y, 4, 4, 8, 8, 0)
		end
		put(1, 2)
		list:own(a)
		put(a.x, a.y)
		put(a.x + 3, a.y)
		list:own(b)
		put(b.x, b.y)
		list:own(nil)
		put(50, 60)
		list:finish()
		local function places(): { { number } }
			local out = {}
			for i = 0, list.count - 1 do
				local x, y = list:rect(i)
				table.insert(out, { x, y })
			end
			return out
		end
		local before = places()
		assert.equal({ #before, list.owned }, { 5, 2 })
		list:shift({ 11, -5 }, { 18, 0 })
		local after = places()
		for i, was in before do
			local own = i == 2 or i == 3
			assert.equal(after[i], { was[1] + (if own then 1 else 0), was[2] - (if own then 2 else 0) }, tostring(i))
		end
		-- They are there now.
		assert.equal({ list.entityX[1], list.entityY[1] }, { 11, 18 })
		list:shift({ 11, -5 }, { 18, 0 })
		assert.equal(places(), after)
	end,
}
