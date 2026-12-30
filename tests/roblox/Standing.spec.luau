--!strict
-- Rodustry: original file (GPL-3.0).
-- What stands in the world and is put there by and by (roblox/client/render/Standing, SpriteFrame's `ahead`): a player sees what they would
-- without it, in every frame, and no frame makes or moves more than it has to. And the levels that hold still for it (Levels.new's `steady`).
local assert = require("../assert")
local drawn = require("../drawn")
local keep = require("../keep")
local newBackend = require("./backend")
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../src/view/DrawList")
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local Levels = require("../../roblox/client/render/Levels")
local Rand = require("../../src/core/arc/math/Rand") :: any
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")

local AHEAD = 6
-- What the camera sees, to each side of where it is, and how far beside that is drawn too.
local HALF, BESIDE = 50, 5

type Square = { x: number, y: number, size: number, shade: number }

local function draws(squares: { Square })
	for _, one in squares do
		Draw.color(one.shade, one.shade, one.shade)
		Fill.rect(one.x, one.y, one.size, one.size)
	end
	Draw.color()
end

-- A chunk's step, with these squares in it, anew each time.
local function chunk(spot: string, squares: { Square }): any
	local list, before = DrawList.new(), Core.batch
	Core.batch = list
	list:begin()
	Draw.reset()
	draws(squares)
	list:finish()
	Core.batch = before
	return { name = "list", list = list, spot = spot }
end

-- So many in rows, 10 apart, from x on.
local function rows(x: number, count: number): { Square }
	local out = {}
	for i = 0, count - 1 do
		table.insert(out, { x = x + i // 10 * 10, y = i % 10 * 10 - 45, size = 8, shade = 1 })
	end
	return out
end

local function setup(options: any): (any, any, (x: number, y: number, draw: () -> ()) -> ())
	local list = drawn.setup()
	local backend = newBackend()
	local sprites = SpriteFrame.new(backend, options)
	return backend,
		sprites,
		function(x: number, y: number, draw: () -> ())
			Core.batch = list
			list:begin()
			Draw.reset()
			backend.calls = {}
			draw()
			list:finish()
			sprites:show(list, x - HALF, y - HALF, x + HALF, y + HALF, nil, BESIDE)
		end
end

-- What is seen from there: of every two that touch, the one that is over the other comes later.
local function seen(backend: any, x: number, y: number): { any }
	local out = {}
	for _, sprite in backend.visible() do
		if
			math.abs(sprite.x - x) < HALF + BESIDE + sprite.width / 2
			and math.abs(sprite.y - y) < HALF + BESIDE + sprite.height / 2
		then
			table.insert(out, sprite)
		end
	end
	return out
end

local function nameOf(sprite: any): string
	return string.format("%.2f %.2f %.1f %.2f", sprite.x, sprite.y, sprite.width, sprite.r)
end

local function touch(a: any, b: any): boolean
	return math.abs(a.x - b.x) < (a.width + b.width) / 2 and math.abs(a.y - b.y) < (a.height + b.height) / 2
end

local function names(sprites: { any }): { string }
	local out = {}
	for n, sprite in sprites do
		out[n] = nameOf(sprite)
	end
	table.sort(out)
	return out
end

-- How many are put somewhere, all in all.
local function alive(backend: any): number
	local count = 0
	for _, sprite in backend.sprites do
		count += if sprite.alive then 1 else 0
	end
	return count
end

return keep({ Core }, {
	["a flight sees in each frame what it would if all of a chunk came at once"] = function()
		local rand = Rand.new(3)
		local shade = 0
		-- Each square has a shade of its own, so that it is known.
		local function some(x: number, y: number, count: number): { Square }
			local out = {}
			for _ = 1, count do
				shade = (shade + 1) % 251
				table.insert(out, {
					x = x + rand:random(-50, 50),
					y = y + rand:random(-50, 50),
					size = rand:random(2, 14),
					shade = shade / 255,
				})
			end
			return out
		end
		local contents: { [string]: { Square } } = {}
		local steps: { [string]: any } = {}
		local function chunkAt(cx: number, cy: number): any
			local spot = `{cx} {cy}`
			if steps[spot] == nil then
				contents[spot] = some(cx * 100, cy * 100, 40)
				steps[spot] = chunk(spot, contents[spot])
			elseif rand:chance(0.05) then
				-- A building comes, or goes, or all of them do.
				local all = contents[spot]
				if rand:chance(0.1) then
					table.clear(all)
				elseif #all > 0 and rand:chance(0.5) then
					table.remove(all, rand:random(1, #all) // 1)
				else
					table.insert(all, some(cx * 100, cy * 100, 1)[1])
				end
				steps[spot] = chunk(spot, all)
			end
			return if #contents[spot] > 0 then steps[spot] else nil
		end
		local x, y, toX, toY = 0, 0, 0, 0
		local sets = {}
		for n, ahead in { AHEAD, false } :: { any } do
			local backend, sprites, frame = setup({ ahead = ahead or nil, waiting = 60 })
			sets[n] = { backend = backend, sprites = sprites, frame = frame }
		end
		local most: { number } = {}
		for round = 1, 400 do
			if round % 40 == 1 then
				-- Somewhere else at once, now and then.
				toX, toY = rand:random(-300, 300), rand:random(-300, 300)
				if round % 120 == 1 then
					x, y = toX, toY
				end
			end
			x += math.clamp(toX - x, -9, 9)
			y += math.clamp(toY - y, -9, 9)
			-- The chunks that have something in the frame.
			local calls = {}
			for cx = -5, 5 do
				for cy = -5, 5 do
					local there = false
					if math.abs(cx * 100 - x) < 170 and math.abs(cy * 100 - y) < 170 then
						chunkAt(cx, cy)
						for _, one in contents[`{cx} {cy}`] do
							there = there
								or (
									math.abs(one.x - x) < HALF + BESIDE + one.size / 2
									and math.abs(one.y - y) < HALF + BESIDE + one.size / 2
								)
						end
					end
					if there then
						table.insert(calls, steps[`{cx} {cy}`])
					end
				end
			end
			local under, over = some(x, y, rand:random(0, 12) // 1), some(x, y, rand:random(0, 12) // 1)
			local shown = {}
			for n, set in sets do
				set.frame(x, y, function()
					draws(under)
					for _, call in calls do
						Core.batch:call(call)
					end
					draws(over)
				end)
				shown[n] = seen(set.backend, x, y)
			end
			assert.equal(names(shown[1]), names(shown[2]), `frame {round}`)
			local levels = {}
			for _, sprite in shown[1] do
				levels[nameOf(sprite)] = sprite.level
			end
			for a, first in shown[2] do
				for b = a + 1, #shown[2] do
					local second = shown[2][b]
					if touch(first, second) and first.level ~= second.level then
						assert.equal(
							levels[nameOf(first)] < levels[nameOf(second)],
							first.level < second.level,
							`frame {round}: {nameOf(first)} and {nameOf(second)}`
						)
					end
				end
			end
			for n, set in sets do
				most[n] = math.max(most[n] or 0, alive(set.backend))
			end
		end
		assert.truthy(most[1] <= most[2] + 60, `{most[1]} and {most[2]} at most: what is far behind goes`)
		for _, set in sets do
			set.sprites:destroy()
			assert.equal(alive(set.backend), 0)
		end
	end,

	["what isn't seen yet comes by and by, the nearest first, and what is seen at once"] = function()
		local backend, sprites, frame = setup({ ahead = AHEAD })
		local step = chunk("a", rows(20, 100))
		local function show(x: number)
			frame(x, 0, function()
				Core.batch:call(step)
			end)
		end
		-- The first frame of a world, which here has nothing.
		frame(0, 0, function() end)
		show(0)
		-- Five rows of ten reach into the picture and what is beside it. That is enough for one frame.
		assert.equal(backend.calls.create, 50)
		assert.equal(backend.calls.moved, 50)
		for _, sprite in backend.visible() do
			assert.truthy(sprite.x <= 60, "the nearest")
		end
		for _ = 1, 8 do
			show(0)
			assert.equal(backend.calls.create, AHEAD)
			assert.equal(backend.calls.move, 1)
		end
		show(0)
		assert.equal(backend.calls.create, 2)
		show(0)
		assert.equal(backend.calls, {}, "all stand")
		assert.equal(#backend.visible(), 100)
		show(1000)
		assert.equal(backend.calls, {}, "wherever the camera goes")
		sprites:destroy()
	end,

	["where the camera jumped to, so many come in a frame, the lowest first, until all are there"] = function()
		local COMES = 30
		local backend, sprites, show = setup({ ahead = AHEAD })
		local whole, others, showWhole = setup({ ahead = AHEAD })
		sprites.comes = COMES
		-- 100 of a chunk, and over them 100 that are drawn in each frame.
		local over, there = {}, chunk("there", rows(955, 100))
		for _, one in rows(955, 100) do
			table.insert(over, { x = one.x, y = one.y, size = 4, shade = 0.5 })
		end
		local home = chunk("home", rows(-45, 100))
		local function draw()
			Core.batch:call(home)
			Core.batch:call(there)
			draws(over)
		end
		-- The first frame of a world has all that it is given.
		local function begins()
			Core.batch:call(home)
		end
		show(0, 0, begins)
		showWhole(0, 0, begins)
		assert.equal(names(seen(backend, 0, 0)), names(seen(whole, 0, 0)))
		assert.equal(sprites.pending, false)

		local before = alive(backend)
		showWhole(1000, 0, draw)
		assert.equal(others.pending, false)
		local last = names(seen(whole, 1000, 0))
		assert.equal(#last, 200)
		local frames = 0
		repeat
			show(1000, 0, draw)
			frames += 1
			local visible = seen(backend, 1000, 0)
			local now = alive(backend)
			assert.truthy(now - before <= COMES, `{now - before} in a frame`)
			before = now
			local low, high = 0, 0
			for _, one in visible do
				low += if one.width == 8 then 1 else 0
				high += if one.width == 4 then 1 else 0
			end
			assert.equal(low + high, math.min(200, frames * COMES))
			assert.truthy(high == 0 or low == 100, `{low} and {high}`)
			assert.equal(sprites.pending, frames * COMES < 200)
		until not sprites.pending or frames > 20
		assert.equal(names(seen(backend, 1000, 0)), last)

		-- What lies over much of the view, as the ambient light, comes at once, however many others wait.
		local function dark()
			Core.batch:call(home)
			for _ = 1, 3 do
				draws(rows(1955, 100))
			end
			draws({ { x = 2000, y = 0, size = 100, shade = 0.1 } })
		end
		show(2000, 0, dark)
		assert.equal(sprites.pending, true)
		local covers = 0
		for _, one in seen(backend, 2000, 0) do
			covers += if one.width == 100 then 1 else 0
		end
		assert.equal(covers, 1)
		show(0, 0, dark)
		showWhole(0, 0, dark)
		show(1000, 0, draw)
		for _ = 1, 20 do
			show(1000, 0, draw)
		end

		-- A flight has all at once again, and what is beside it by and by.
		local far = chunk("far", rows(1055, 100))
		local function flies()
			draw()
			Core.batch:call(far)
		end
		show(1030, 0, flies)
		showWhole(1030, 0, flies)
		assert.equal(sprites.pending, false)
		assert.equal(names(seen(backend, 1030, 0)), names(seen(whole, 1030, 0)))

		-- One that goes on before all are there leaves nothing over.
		local function elsewhere()
			Core.batch:call(home)
			draws(rows(4955, 100))
		end
		for _, x in { 3000, 5000, 0 } do
			show(x, 0, elsewhere)
			showWhole(x, 0, elsewhere)
		end
		for _ = 1, 10 do
			show(5000, 0, elsewhere)
		end
		showWhole(5000, 0, elsewhere)
		assert.equal(names(seen(backend, 5000, 0)), names(seen(whole, 5000, 0)))
		-- Without the switch all come at once.
		sprites.comes = nil
		show(1000, 0, draw)
		assert.equal(names(seen(backend, 1000, 0)), last)
	end,

	["of hundreds that are drawn at once so many come in a frame, the lowest first, and a chunk's all at once"] = function()
		local BURSTS = 30
		local backend, sprites, show = setup({ ahead = AHEAD })
		sprites.bursts = BURSTS
		local before, blocks, low, high = rows(-45, 10), rows(-35, 50), rows(5, 40), {}
		for _, one in low do
			table.insert(high, { x = one.x, y = one.y, size = 4, shade = 0.5 })
		end
		-- The first frame of a world has all that it is given.
		show(0, 0, function()
			draws(before)
		end)
		assert.equal(#seen(backend, 0, 0), 10)
		assert.equal(sprites.pending, false)
		local built = chunk("built", blocks)
		local function draw()
			Core.batch:call(built)
			draws(before)
			draws(low)
			draws(high)
			-- What lies over much of the view doesn't wait.
			draws({ { x = 0, y = 0, size = 100, shade = 0.1 } })
		end
		local whole = #before + #blocks + #low + #high + 1
		local frames, most = 0, 0
		repeat
			local count = alive(backend)
			show(0, 0, draw)
			frames += 1
			most = math.max(most, alive(backend) - count)
			local all = { [4] = 0, [8] = 0, [100] = 0 }
			for _, one in seen(backend, 0, 0) do
				all[one.width] += 1
			end
			assert.equal(all[100], 1)
			assert.truthy(all[8] >= #before + #blocks, `{all[8]}: the chunk's, and those that were there`)
			assert.truthy(all[4] == 0 or all[8] == #before + #blocks + #low, `{all[8]}, {all[4]}`)
		until not sprites.pending or frames > 20
		assert.equal(#seen(backend, 0, 0), whole)
		assert.truthy(frames >= 2 and frames < 5, `{frames} frames`)
		assert.truthy(most <= #blocks + BURSTS + 1, `{most} in a frame`)
		-- Without the switch all come at once.
		local other, all, showAll = setup({ ahead = AHEAD })
		showAll(0, 0, function() end)
		showAll(0, 0, draw)
		assert.equal(all.pending, false)
		assert.equal(names(seen(other, 0, 0)), names(seen(backend, 0, 0)))
		sprites:destroy()
		all:destroy()
	end,

	["the first frame of a world has all of it, and so has the first after it was destroyed"] = function()
		local backend, sprites, frame = setup({ ahead = AHEAD })
		local step = chunk("a", rows(20, 100))
		for _ = 1, 2 do
			frame(0, 0, function()
				Core.batch:call(step)
			end)
			assert.equal(#backend.visible(), 100)
			frame(0, 0, function()
				Core.batch:call(step)
			end)
			assert.equal(backend.calls, {})
			sprites:destroy()
			assert.equal(alive(backend), 0)
		end
	end,

	["a chunk that the camera has left stays, and is there when it comes back"] = function()
		local backend, sprites, frame = setup({ ahead = 1000 })
		local step = chunk("a", rows(0, 30))
		local function here()
			Core.batch:call(step)
		end
		frame(0, 0, here)
		for _ = 1, 3 do
			frame(500, 0, function() end)
			assert.equal(backend.calls, {}, "nobody sees it")
		end
		frame(0, 0, here)
		assert.equal(backend.calls, {}, "it is there")
		-- Its blocks went while the camera was away, and it comes back to where they were.
		frame(500, 0, function() end)
		frame(0, 0, function() end)
		assert.equal(#seen(backend, 0, 0), 0, "nothing is left over")
		frame(0, 0, here)
		assert.equal(#seen(backend, 0, 0), 30)
		assert.equal(backend.calls.create, nil)
		-- Let go of, it gives them back by and by, and none is seen meanwhile.
		sprites.keep, sprites.options.ahead = 2, 10
		frame(500, 0, function() end)
		frame(500, 0, function() end)
		frame(500, 0, function() end)
		assert.equal(alive(backend), 20)
		frame(0, 0, function() end)
		assert.equal(#seen(backend, 0, 0), 0)
		frame(0, 0, function() end)
		assert.equal(alive(backend), 0)
		sprites:destroy()
	end,

	["a building that comes or goes moves nothing else of its chunk"] = function()
		local backend, sprites, frame = setup({ ahead = 1000 })
		local squares = rows(0, 40)
		local function show()
			local step = chunk("a", squares)
			frame(0, 0, function()
				Core.batch:call(step)
			end)
		end
		show()
		table.remove(squares, 5)
		show()
		assert.equal(backend.calls, { destroy = 1 })
		table.insert(squares, 9, { x = 44, y = 44, size = 6, shade = 0.5 })
		show()
		assert.equal(backend.calls, { create = 1, size = 1, color = 1, move = 1, moved = 1 })
		-- One that looks otherwise in its place is another.
		squares[20].shade = 0.25
		show()
		assert.equal(backend.calls.moved, 1)
		assert.equal(#backend.visible(), 40)
		sprites:destroy()
	end,

	["steady levels are in order too, wherever the view goes"] = function()
		local rand = Rand.new(13)
		local levels = Levels.new(8, 4, true)
		local world: { any } = {}
		for i = 1, 400 do
			local large = rand:chance(0.05)
			world[i] = {
				x = rand:random(-300, 300),
				y = rand:random(-300, 300),
				w = if large then rand:random(80, 200) else rand:random(2, 30),
				h = if large then rand:random(80, 200) else rand:random(2, 30),
				tall = if i % 7 == 0 then 3 else 1,
			}
			if i % 5 == 0 then
				-- Several of one size in one place.
				world[i].x, world[i].y, world[i].w, world[i].h =
					world[i - 1].x, world[i - 1].y, world[i - 1].w, world[i - 1].h
			end
		end
		local x, stayed, all, most = -200, 0, 0, 0
		for frame = 1, 300 do
			x += if frame % 150 < 75 then 3 else -3
			levels:within(x - 100, -100, x + 100, 100)
			levels:clear()
			local boxes = {}
			for i, box in world do
				-- Some come and go.
				if math.abs(box.x - x) > 100 + box.w / 2 or (i % 11 == 0 and rand:chance(0.3)) then
					box.level = nil
					continue
				end
				local level = levels:put(box.x, box.y, box.w / 2, box.h / 2, box.tall)
				for _, under in boxes do
					if
						math.abs(under.x - box.x) < (under.w + box.w) / 2
						and math.abs(under.y - box.y) < (under.h + box.h) / 2
						and under.level + under.tall > level
					then
						error(`frame {frame}: {i} at {level} is under one at {under.level}`)
					end
				end
				all += if box.level ~= nil then 1 else 0
				stayed += if box.level == level then 1 else 0
				box.level = level
				table.insert(boxes, box)
				most = math.max(most, level)
			end
		end
		assert.truthy(stayed > all * 0.9, `{stayed} of {all} stay on their level`)
		assert.truthy(most < 100, `{most}: they don't climb`)
	end,

	["a steady picture doesn't climb while it stands, and comes down once it was too high for long"] = function()
		local levels = Levels.new(8, 0, true)
		local function frame(under: number): (number, number)
			levels:clear()
			for _ = 1, under do
				levels:place(0, 0, 4, 4, 0)
			end
			local cover = levels:over(nil, "a")
			return cover, levels:place(0, 0, 4, 4, 0)
		end
		local cover, on = frame(3)
		for _ = 1, 50 do
			local a, b = frame(3)
			assert.equal({ a, b }, { cover, on })
		end
		local high = frame(100)
		assert.truthy(high >= 101 + 101 // 4, "room for more, by how much there is")
		for _ = 1, 119 do
			assert.equal(frame(2), high)
		end
		for _ = 1, 121 do
			frame(2)
		end
		assert.truthy(frame(2) < 20, "down again")
		-- One that comes before it, for something else, doesn't change which level it has.
		local before = frame(2)
		levels:clear()
		levels:over(nil, "b")
		assert.equal(levels:over(nil, "a"), before)
	end,
})
