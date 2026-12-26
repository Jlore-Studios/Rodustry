--!strict
-- Rodustry: original file (GPL-3.0).
-- What SpriteFrame does so that a busy frame is cheap, or that isn't a sprite: lists that are kept, levels that hold
-- still, buffers, ambient light and images whose clear edges a packer cut off. Its sprites are SpriteFrame.spec's.
local assert = require("../assert")
local drawn = require("../drawn")
local keep = require("../keep")
local newBackend = require("./backend")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Drawf = require("../../src/core/graphics/Drawf") :: any
local DrawList = require("../../src/view/DrawList")
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local FrameBuffer = require("../../src/core/arc/graphics/gl/FrameBuffer")
local Liquid = require("../../src/core/type/Liquid") :: any
local Levels = require("../../roblox/client/render/Levels")
local Shaders = require("../../src/core/graphics/Shaders") :: any
local Shapes = require("../../roblox/client/render/Shapes")
local Rect = require("../../src/core/arc/math/geom/Rect") :: any
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion") :: any

local REACH = 1000

local function setup(options: any?): (any, any, (() -> ()) -> { any })
	local list = drawn.setup()
	local backend = newBackend()
	local sprites = SpriteFrame.new(backend, options)
	return backend,
		sprites,
		function(draw: () -> (), beside: number?): { any }
			list:begin()
			Draw.reset()
			backend.calls = {}
			draw()
			list:finish()
			sprites:show(list, -REACH, -REACH, REACH, REACH, nil, beside)
			return backend.visible()
		end
end

-- A list of its own with what draw draws.
local function listOf(draw: () -> ()): any
	local list, before = DrawList.new(), Core.batch
	Core.batch = list
	list:begin()
	Draw.reset()
	draw()
	list:finish()
	Core.batch = before
	return list
end

local function square(x: number, y: number, size: number?)
	Fill.rect(x, y, size or 4, size or 4)
end

local function step(list: any, more: { [string]: any }?)
	local call: any = { name = "list", list = list }
	for name, value in more or {} do
		call[name] = value
	end
	Core.batch:call(call)
end

-- The sprite whose center is there.
local function at(visible: { any }, x: number, y: number): any
	for _, sprite in visible do
		if math.abs(sprite.x - x) < 0.01 and math.abs(sprite.y - y) < 0.01 then
			return sprite
		end
	end
	error(`nothing shows at {x}, {y}`)
end

-- Images.luau's stand-in: mode by buffer, and what it was asked to draw.
local function newImages(modes: { [any]: string }): any
	local images: any = { drawn = 0, finished = 0, found = {} }
	function images.begin(_self: any, buffer: any, clear: any, projection: any): any
		images.clear, images.projection = clear, projection
		return modes[buffer]
	end
	function images.draw(_self: any, list: any, i: number)
		images.drawn += if list:kind(i) == list.SPRITE or list:kind(i) == list.QUAD then 1 else 0
	end
	function images.finish()
		images.finished += 1
	end
	function images.find(_self: any, texture: any): ...any
		local found = images.found[texture]
		if found == nil then
			return nil
		end
		return found.image, found.map, found.black
	end
	return images
end

local tests = {
	["a kept list is shown once, until another takes its place or it is left out"] = function()
		local backend, sprites, frame = setup()
		local kept = listOf(function()
			square(0, 0)
			square(20, 0)
			-- Off the screen, but the camera moves.
			square(5000, 0)
		end)
		local visible = frame(function()
			step(kept, { spot = "a" })
		end)
		assert.equal(#visible, 3)
		assert.equal(backend.calls.create, 3)
		local same = {}
		step(kept)
		for _ = 1, 3 do
			frame(function()
				local call: any = { name = "list", list = kept, spot = "a" }
				same = call
				Core.batch:call(call)
			end)
		end
		frame(function()
			Core.batch:call(same)
		end)
		assert.equal(backend.calls, {}, "the same step tells nothing")
		-- Another list of the same spot: only what differs.
		visible = frame(function()
			step(
				listOf(function()
					square(0, 0)
					square(24, 0)
					square(5000, 0)
				end),
				{ spot = "a" }
			)
		end)
		assert.equal(backend.calls, { move = 1, moved = 1 })
		assert.truthy(at(visible, 24, 0).shown)
		-- Left out, and back again.
		assert.equal(#frame(function() end), 0)
		assert.equal(backend.calls.create, nil)
		assert.equal(#frame(function()
			step(kept, { spot = "a" })
		end), 3)
		assert.equal(backend.calls.create, nil)
		-- Left out for long, it is gone.
		sprites.keep = 5
		for _ = 1, 7 do
			frame(function() end)
		end
		for _, sprite in backend.sprites do
			assert.equal(sprite.alive, false)
		end
		sprites:destroy()
	end,

	["kept lists that left the screen go, those that left first before the others, once they have too many sprites"] = function()
		local backend, sprites, frame = setup({ waiting = 20 })
		local chunks = {}
		for n = 1, 12 do
			chunks[n] = listOf(function()
				for i = 1, 8 do
					square(n * 100, i * 10)
				end
			end)
		end
		local function alive(): number
			local count = 0
			for _, sprite in backend.sprites do
				count += if sprite.alive then 1 else 0
			end
			return count
		end
		local function show(from: number, to: number): { any }
			return frame(function()
				for n = from, to do
					step(chunks[n], { spot = n })
				end
			end)
		end
		-- A camera that flies over them, two at a time.
		local most = 0
		for n = 1, 11 do
			for _ = 1, 3 do
				assert.equal(#show(n, n + 1), 16)
			end
			most = math.max(most, alive())
		end
		assert.equal(most, 16 + 16)
		-- It turns: what left last is still there, and what left before that is made again.
		show(9, 10)
		assert.equal(backend.calls.create, nil)
		show(1, 2)
		assert.equal(backend.calls.create, 16)
		-- As many as are on the screen may wait.
		show(1, 12)
		show(1, 6)
		for _ = 1, 9 do
			show(1, 6)
		end
		assert.equal(alive(), 96)
		show(1, 1)
		for _ = 1, 9 do
			show(1, 1)
		end
		assert.equal(alive(), 8 + 16)
		sprites:destroy()
		assert.equal(alive(), 0)

		-- Without the option only time takes them.
		backend, sprites, frame = setup()
		show(1, 12)
		for _ = 1, 9 do
			show(1, 1)
		end
		assert.equal(alive(), 96)
		sprites:destroy()
	end,

	["nothing holds a sprite that was destroyed, nor what drew the last frame of a world that is gone"] = function()
		local _, sprites, frame = setup()
		local function squares(count: number)
			frame(function()
				for i = 1, count do
					square(i * 10, 0)
				end
			end)
		end
		squares(500)
		sprites.keep = 3
		for i = 1, 5 do
			squares(3 + i % 2)
		end
		-- A large frame's sprites, by what moved them.
		for _, sprite in sprites.moved do
			assert.truthy(sprite.alive, "a destroyed one is held")
		end
		assert.truthy(sprites.made <= 5, tostring(sprites.made))

		frame(function()
			for i = 1, 4 do
				Core.batch:own({ x = i, y = i })
				square(i * 10, 50)
				Core.batch:own(nil)
			end
		end)
		assert.equal({ #sprites.entities, #sprites.ownedSlots, #sprites.moved }, { 4, 4, 4 })
		sprites:destroy()
		assert.equal({ #sprites.entities, #sprites.ownedSlots, #sprites.moved }, { 0, 0, 0 })
		-- A frame without a list has nothing to move then.
		sprites:glide()
	end,

	["kept lists of a layer lie side by side, over what is before and under what is after"] = function()
		local _, sprites, frame = setup()
		local layer, other = {}, {}
		local visible = frame(function()
			square(0, 0)
			square(0, 0, 5)
			step(
				listOf(function()
					square(100, 0)
					square(100, 0, 5)
				end),
				{ layer = layer }
			)
			step(
				listOf(function()
					square(200, 0)
				end),
				{ layer = layer }
			)
			step(
				listOf(function()
					square(300, 0)
				end),
				{ layer = other }
			)
			square(400, 0)
		end)
		local first, second = at(visible, 100, 0).level, at(visible, 200, 0).level
		assert.truthy(first > 2, "over all that came before")
		assert.equal(math.min(first, second), second)
		assert.truthy(math.abs(first - second) <= 1)
		assert.truthy(at(visible, 300, 0).level > first)
		assert.truthy(at(visible, 400, 0).level > at(visible, 300, 0).level)
		sprites:destroy()
	end,

	["a fluid's next image is shown by the sprites that showed the one before"] = function()
		assert.equal(Liquid.animationFrames, 50, "as SpriteFrame has it")
		local backend, sprites, frame = setup()
		local textures: { [string]: any } = {}
		-- Three of a fluid at such an image, two of another, whose images are ahead of it, and one that shows only the middle of it.
		local function scene(turn: number, count: number?): { any }
			return frame(function()
				local function draw(image: number, x: number, y: number, inset: number?)
					local name = `fluid-liquid-{image % 50}`
					local texture = textures[name] or { name = name, width = 32, height = 32 }
					textures[name] = texture
					local cut = inset or 0
					Draw.rect(TextureRegion.new(texture, cut, cut, 1 - cut, 1 - cut), x, y, 8, 8)
				end
				for i = 1, count or 3 do
					draw(turn, i * 10, 0)
				end
				for i = 1, 2 do
					draw(turn + 20, i * 10, 20)
				end
				draw(turn, 0, 40, 0.25)
			end)
		end
		local function check(visible: { any }, turn: number, count: number)
			assert.equal(#visible, count + 3)
			for i = 1, count do
				assert.equal(at(visible, i * 10, 0).look.image, `fluid-liquid-{turn % 50}`)
			end
			for i = 1, 2 do
				assert.equal(at(visible, i * 10, 20).look.image, `fluid-liquid-{(turn + 20) % 50}`)
			end
			local middle = at(visible, 0, 40).look
			assert.equal({ middle.image, middle.u, middle.u2 }, { `fluid-liquid-{turn % 50}`, 0.25, 0.75 })
		end
		check(scene(0), 0, 3)
		assert.equal(backend.calls.create, 6)
		-- Twice around, one, two or three further each time.
		local turn = 0
		for again = 1, 50 do
			turn += again % 3 + 1
			check(scene(turn), turn, 3)
			assert.equal(backend.calls, { look = 6 }, "nothing is made, moved or hidden")
			check(scene(turn), turn, 3)
			assert.equal(backend.calls, {}, "nor told twice")
		end
		-- One more, and one less, together with the next image.
		check(scene(turn + 1, 4), turn + 1, 4)
		assert.equal(backend.calls.create, 1)
		assert.equal(backend.calls.moved, 1)
		check(scene(turn + 2, 2), turn + 2, 2)
		assert.equal({ backend.calls.create, backend.calls.hide }, { nil, 2 })
		-- A game that stood still for long: what was shown is hidden, wherever it is held.
		check(scene(turn + 27, 3), turn + 27, 3)
		assert.equal(#frame(function() end), 0)
		-- A backend that can't.
		check(scene(turn + 28, 3), turn + 28, 3)
		backend.stiff = true
		check(scene(turn + 29, 3), turn + 29, 3)
		assert.equal(backend.calls.create, 6)
		sprites.keep = 2
		for _ = 1, 4 do
			frame(function() end)
		end
		for _, sprite in backend.sprites do
			assert.equal(sprite.alive, false)
		end
		assert.equal(sprites.made, 0)
		sprites:destroy()
	end,

	["a flicker under a kept list moves neither it nor what is on it"] = function()
		local backend, sprites, frame = setup()
		local call: any = {
			name = "list",
			list = listOf(function()
				square(0, 0)
			end),
		}
		local function scene(under: number): () -> ()
			return function()
				for i = 1, under do
					square(0, 0, i)
				end
				Core.batch:call(call)
				square(0, 0, 3)
			end
		end
		frame(scene(3))
		-- One more under it than it has room for: up once.
		frame(scene(4))
		assert.equal(backend.calls.moved, 3)
		local function heights(visible: { any }): { number }
			local levels = {}
			for _, sprite in visible do
				if sprite.width >= 3 then
					table.insert(levels, sprite.level)
				end
			end
			table.sort(levels)
			-- The kept one, and the one on it.
			return { levels[#levels - 1], levels[#levels] }
		end
		local before = heights(frame(scene(4)))
		assert.truthy(before[2] > before[1])
		for _, under in { 3, 5, 4, 6, 3 } do
			assert.equal(heights(frame(scene(under))), before)
		end
		sprites:destroy()
	end,

	["levels: over() keeps its place while it is high enough and not far too high"] = function()
		local levels = Levels.new()
		local function covers(sprites: number): number
			levels:clear()
			for _ = 1, sprites do
				levels:place(0, 0, 4, 4, 0)
			end
			return levels:over()
		end
		assert.equal(covers(2), 3)
		assert.equal(covers(1), 3)
		assert.equal(covers(3), 12)
		assert.equal(covers(10), 12)
		assert.equal(covers(11), 12)
		assert.equal(covers(12), 21)
		assert.equal(covers(0), 21)
		assert.equal(covers(60), 69)
		assert.equal(covers(36), 69)
		assert.equal(covers(35), 44)
		-- What comes after is over it, and over what reach() names.
		assert.equal(levels:place(500, 0, 4, 4, 0), 45)
		levels:reach(50)
		assert.equal(levels:place(-500, 0, 4, 4, 0), 51)
		levels:reach(20)
		assert.equal(levels:place(900, 0, 4, 4, 0), 52)
	end,

	["levels: what lies higher is drawn further out, so all the room of a frame together is bounded"] = function()
		-- As many sprites on top of each other under each cover as counts says, and the last ones above them all.
		local x = 0
		local function fill(levels: any, counts: { number }): (number, { number })
			local covers = {}
			levels:within(x - 100, -100, x + 100, 100)
			levels:clear()
			for i, count in counts do
				for _ = 1, count do
					levels:place(0, 0, 4, 2 + i / 4, 0)
				end
				if i < #counts then
					table.insert(covers, levels:over(nil, i))
				end
			end
			return levels.top, covers
		end
		local rand = require("../../src/core/arc/math/Rand").new(7) :: any
		local steady = Levels.new(8, 4, true)
		local counts = table.create(8, 4)
		-- moves: how often a cover got another level, and tightMoves: how often without any room.
		local highest, moves, tightMoves = 0, 0, 0
		local before: { number }, tightBefore: { number } = {}, {}
		local countsBefore, topBefore = table.clone(counts), 0
		-- How far the camera goes in a frame.
		local moving = 9
		local function advance()
			x += moving
			local tight, more = 0, 0
			for i, count in counts do
				tight += count + if i < #counts then 1 else 0
				more += math.max(0, count - countsBefore[i])
			end
			countsBefore = table.clone(counts)
			local top, covers = fill(steady, counts)
			local _, tightAt = fill(Levels.new(8, 4), counts)
			-- What is more above a cover than in the last frame isn't known as that is placed, and the frame that first goes above the
			-- ceiling may have all its room and its sprites' too: only until the next one.
			local first = if topBefore <= 160 then 24 else 0
			topBefore = top
			assert.truthy(top <= math.max(160 + more + first, tight + 64), `{top} for {tight}, {more} more`)
			for i, level in covers do
				moves += if before[i] ~= nil and before[i] ~= level then 1 else 0
				tightMoves += if tightBefore[i] ~= nil and tightBefore[i] ~= tightAt[i] then 1 else 0
			end
			before, tightBefore = covers, tightAt
			highest = math.max(highest, top)
			return top, tight
		end
		local function walk(count: number, least: number, most: number)
			for _ = 1, count do
				for i in counts do
					if rand:randomInt(0, 3) == 0 then
						counts[i] = math.clamp(counts[i] + rand:randomInt(-6, 6), least, most)
					end
				end
				advance()
			end
		end
		walk(3000, 0, 45)
		assert.truthy(highest > 220, "there was enough to be bounded")
		-- Where there is little, it is for not moving.
		walk(300, 0, 12)
		moves, tightMoves = 0, 0
		walk(1000, 0, 12)
		assert.truthy(moves < tightMoves / 4, `{moves} moves for {tightMoves}`)
		-- A peak that goes: what it had pushed up is down before long, once and for good.
		local calm = { 1, 1, 1, 6, 1, 1, 35, 28 }
		local function peak(least: number)
			counts = { 1, 1, 1, 10, 1, 1, 160, 20 }
			advance()
			counts = table.clone(calm)
			moving = 0
			local last = math.huge
			for frame = 1, 1000 do
				moves = 0
				local top, tight = advance()
				assert.equal(tight, 81)
				assert.truthy(top <= last, "it only comes down")
				last = top
				assert.truthy(frame < 361 or top <= tight + least, tostring(top))
				assert.truthy(frame < 361 or moves == 0, "and stands in the end")
			end
		end
		peak(40)
		steady = Levels.new(8, 4, true)
		topBefore = 0
		peak(24)
	end,

	["levels: a steady sprite keeps its place while it isn't much too high, and none in a picture above the ceiling"] = function()
		local levels = Levels.new(8, 4, true)
		-- One at 100, 0 on so many others, as the camera moves.
		local x = 0
		local function on(count: number, stands: boolean?): number
			x = if stands then x // 9 * 9 + (x + 1) % 2 else x // 9 * 9 + 9
			levels:within(x - 200, -100, x + 200, 100)
			levels:clear()
			for i = 1, count do
				levels:place(0, 0, 200, 4 + i / 8, 0)
			end
			return levels:place(100, 0, 4, 4, 0)
		end
		assert.equal(on(4), 5)
		assert.equal(on(2), 5)
		assert.equal(on(6), 7)
		assert.equal(on(0), 7)
		assert.equal(on(20), 21)
		assert.equal(on(12), 21)
		assert.equal(on(11), 12)
		assert.equal(on(170), 171)
		assert.equal(on(169), 170)
		-- Asking costs something, so once the camera stood for long, but for an explosion's shaking, nothing is asked, and all is as low as it can be.
		assert.equal({ on(20), on(12), on(12) }, { 21, 13, 13 })
		assert.equal({ on(10), on(5) }, { 13, 13 })
		for _ = 1, 29 do
			assert.equal(on(5, true), 13)
		end
		on(5, true)
		on(5, true)
		assert.equal({ on(5, true), on(3, true), on(5, true) }, { 6, 4, 6 })
		-- Nor does it start with what was there before that.
		assert.equal({ on(3), on(1) }, { 4, 4 })
	end,

	["levels: large sprites and small ones keep their order wherever they touch"] = function()
		local rand = require("../../src/core/arc/math/Rand").new(11) :: any
		for round = 1, 40 do
			local levels = Levels.new(8, round % 2 * 4)
			local boxes = {}
			for i = 1, 60 do
				local large = rand:chance(0.3)
				local w = if large then rand:random(80, 200) else rand:random(2, 40)
				local h = if large then rand:random(80, 200) else rand:random(2, 40)
				local x, y = rand:random(-300, 300), rand:random(-300, 300)
				local level = levels:place(x, y, w, h, 0)
				for _, box in boxes do
					local touch = math.abs(box.x - x) < (box.w + w) / 2 and math.abs(box.y - y) < (box.h + h) / 2
					if touch and box.level >= level then
						error(`sprite {i} at level {level} is under one at {box.level}`)
					end
				end
				table.insert(boxes, { x = x, y = y, w = w, h = h, level = level })
			end
			-- They aren't simply stacked.
			assert.truthy(levels.top < 40, tostring(levels.top))
		end
	end,

	["levels: nothing of the frames before counts, wherever the view goes and however large it gets"] = function()
		local rand = require("../../src/core/arc/math/Rand").new(5) :: any
		-- One that goes on from frame to frame, beside a new one for each that knows of no view.
		local going = Levels.new(8, 4)
		local larges, most = 0, 0
		for frame = 1, 120 do
			local x, y = rand:random(-900, 900), rand:random(-900, 900)
			local halfX, halfY = rand:random(100, 400), rand:random(60, 300)
			if frame % 10 == 0 then
				-- A list that is kept has no view.
				going:within(-math.huge, -math.huge, math.huge, math.huge)
			else
				going:within(x - halfX, y - halfY, x + halfX, y + halfY)
			end
			local base = if frame % 3 == 0 then frame else nil
			going:clear(base)
			local new = Levels.new(8, 4)
			new:clear(base)
			for i = 1, 60 do
				local large = rand:chance(0.1)
				local w = math.min(if large then rand:random(80, 200) else rand:random(0, 40), halfX)
				local h = math.min(if large then rand:random(80, 200) else rand:random(0, 40), halfY)
				local atX = x + rand:random(-1, 1) * (halfX - w / 2)
				local atY = y + rand:random(-1, 1) * (halfY - h / 2)
				local tall = if i % 7 == 0 then 3 else nil
				local want = new:put(atX, atY, w / 2, h / 2, tall)
				assert.equal(going:put(atX, atY, w / 2, h / 2, tall), want, `frame {frame}, sprite {i}`)
				larges += if new.larges then 1 else 0
				most = math.max(most, want)
			end
			assert.equal(going.top, new.top)
		end
		-- Of all kinds: under large ones, and on top of each other.
		assert.truthy(larges > 1000 and most > 10, `{larges} {most}`)
	end,

	["levels: what reaches out of the view, or lies beside it, is in order too"] = function()
		local rand = require("../../src/core/arc/math/Rand").new(7) :: any
		local levels = Levels.new()
		for round = 1, 60 do
			levels:within(-100, -60, 100, 60)
			levels:clear()
			local boxes = {}
			for i = 1, 60 do
				local far = if round % 2 == 0 then 1 else 3
				local w = if rand:chance(0.2) then rand:random(80, 260) else rand:random(2, 40)
				local h = if rand:chance(0.2) then rand:random(80, 260) else rand:random(2, 40)
				local x, y = rand:random(-100, 100) * far, rand:random(-60, 60) * far
				-- Some are several on top of each other.
				local tall = if i % 3 == 0 then 4 else 1
				local level = levels:put(x, y, w / 2, h / 2, tall)
				for _, box in boxes do
					local touch = math.abs(box.x - x) < (box.w + w) / 2 and math.abs(box.y - y) < (box.h + h) / 2
					if touch and box.level >= level then
						error(`round {round}: sprite {i} at level {level} is under one at {box.level}`)
					end
				end
				table.insert(boxes, { x = x, y = y, w = w, h = h, level = level + tall - 1 })
			end
		end
		-- What reaches out on one side isn't in the way on the other.
		levels:within(-100, -60, 100, 60)
		levels:clear()
		assert.equal(levels:place(-100, 0, 40, 24, 0), 1)
		assert.equal(levels:place(100, 0, 40, 60, 0), 1)
		assert.equal(levels:place(0, -60, 24, 40, 0), 1)
		assert.equal(levels:place(0, 60, 24, 40, 0), 1)
	end,

	["a shader's edge is around what is drawn into its buffer, over it, and around nothing else"] = function()
		local shield, other, buffer = { name = "shield" }, { name = "other" }, FrameBuffer.new(8, 8)
		local _, sprites, frame = setup({
			images = newImages({ [buffer] = "screen" }),
			fades = { [shield] = 0.18, [other] = 0.43 },
			edges = { [shield] = 2 },
		})
		local function shown(shader: any): ({ any }, { any })
			local solid, faint = {}, {}
			local visible = frame(function()
				buffer:begin()
				Draw.color(Color.red)
				Fill.poly(0, 0, 6, 20)
				-- Covered by the next, which is as one with it.
				Fill.square(50, 0, 5)
				Fill.square(50, 0, 10)
				buffer:end_()
				buffer:blit(shader)
				Fill.poly(-50, 0, 6, 20)
			end)
			for _, sprite in visible do
				if sprite.x > -25 then
					table.insert(if sprite.a > 0.9 then solid else faint, sprite)
				end
			end
			return solid, faint
		end
		local solid, faint = shown(shield)
		assert.equal(#solid, 10, "six sides, and four")
		local squares = 0
		for _, sprite in faint do
			squares += if sprite.x > 25 then 1 else 0
		end
		assert.equal(squares, 1)
		local top = 0
		for _, sprite in faint do
			assert.near(sprite.a, 0.18, 0.01)
			top = math.max(top, sprite.level)
		end
		for _, sprite in solid do
			assert.near(sprite.height, 2, 1e-6)
			assert.near(sprite.r, 1, 0.01)
			assert.near(sprite.g, 0, 0.01)
			assert.truthy(sprite.level > top or math.abs(sprite.x) > 25, "over the shapes")
		end
		solid, faint = shown(other)
		assert.equal(#solid, 0)
		assert.truthy(#faint > 0)
		sprites:destroy()
	end,

	["a force field comes as a whole where the camera jumped to, however few may come in a frame"] = function()
		local shield, buffer = { name = "shield" }, FrameBuffer.new(8, 8)
		local _, sprites, frame = setup({
			images = newImages({ [buffer] = "screen" }),
			fades = { [shield] = 0.18 },
			edges = { [shield] = 2 },
		})
		local function field()
			buffer:begin()
			Draw.color(Color.red)
			Fill.poly(0, 0, 6, 20)
			buffer:end_()
			buffer:blit(shield)
		end
		frame(field)
		local whole = #sprites.backend.visible()
		assert.truthy(whole > 6)
		sprites:destroy()
		frame(function() end)
		sprites.comes = 1
		sprites:show(Core.batch, 9000, 9000, 9000 + 2 * REACH, 9000 + 2 * REACH)
		local visible = frame(function()
			-- Two that come by and by.
			square(100, 0)
			square(200, 0)
			field()
		end)
		assert.equal(sprites.pending, true)
		assert.equal(#visible, 1 + whole)
		sprites:destroy()
	end,

	["what is drawn into a buffer is drawn there, shown, or skipped"] = function()
		local drawnInto, screen, skipped = FrameBuffer.new(8, 8), FrameBuffer.new(9, 9), FrameBuffer.new(7, 7)
		local modes: { [any]: string } = {
			[drawnInto] = "draw",
			[screen] = "screen",
			[skipped] = "skip",
		}
		local images = newImages(modes)
		local shader = { name = "fades" }
		local _, sprites, frame = setup({ images = images, fades = { [shader] = 0.25 } })
		local steps = {}
		sprites.onStep = function(list: any, i: number)
			table.insert(steps, list:kind(i))
		end
		local visible = frame(function()
			drawnInto:begin(Color.white)
			square(0, 0)
			square(10, 0)
			-- Within it, another: what is skipped is skipped whatever is in it.
			skipped:begin()
			square(20, 0)
			skipped:end_()
			square(30, 0)
			drawnInto:end_()
			screen:begin()
			square(40, 0)
			screen:end_()
			screen:blit(shader)
			square(50, 0)
		end)
		assert.equal(images.drawn, 3)
		assert.equal(images.finished, 1)
		assert.equal(#visible, 2)
		assert.near(at(visible, 40, 0).a, 0.25, 0.01)
		assert.near(at(visible, 50, 0).a, 1, 0.01)
		assert.equal(steps, {}, "the blit is what was shown")
		-- By a shader nothing is known of, all of it shows.
		visible = frame(function()
			screen:begin()
			square(40, 0)
			screen:end_()
			screen:blit({ name = "other" })
		end)
		assert.near(at(visible, 40, 0).a, 1, 0.01)
		assert.equal(#steps, 1)
		sprites:destroy()
		-- Without images, nothing of a buffer shows.
		_, sprites, frame = setup()
		assert.equal(#frame(function()
			screen:begin()
			square(40, 0)
			screen:end_()
			square(50, 0)
		end), 1)
		sprites:destroy()
	end,

	["a disc whose color changes toward its edge is one image"] = function()
		local rim, core = { Size = 1 }, { Size = 2 }
		local discs = {
			get = function(_self: any, name: string): any
				return if name == "rim" then rim else core
			end,
		}
		local edge = Color.valueOf("ff000080")
		local _, sprites, frame = setup({ discs = discs })
		local visible = frame(function()
			Fill.light(10, 20, 24, 30, Color.clear, edge)
			square(200, 0)
		end)
		assert.equal(#visible, 2)
		local shown = at(visible, 10, 20)
		assert.equal(shown.look.object, rim)
		assert.near(shown.width, 60, 1e-3)
		assert.near(shown.height, 60, 1e-3)
		assert.near(shown.r, 1, 0.01)
		assert.near(shown.a, 0.5, 0.01)
		-- Neither is clear: one over the other. Two discs in a row are two.
		visible = frame(function()
			Fill.light(10, 20, 24, 30, Color.green, edge)
			Fill.light(80, 20, 24, 10, edge, Color.clear)
		end)
		assert.equal(#visible, 3)
		assert.equal(at(visible, 80, 20).look.object, core)
		-- A polygon of one color isn't one, nor is what doesn't close.
		visible = frame(function()
			Fill.poly(10, 20, 8, 30)
		end)
		for _, sprite in visible do
			assert.equal(sprite.look.object, nil)
		end
		sprites:destroy()
		-- Without the images, it is its quads.
		_, sprites, frame = setup()
		assert.truthy(#frame(function()
			Fill.light(10, 20, 24, 30, Color.clear, edge)
		end) > 10)
		sprites:destroy()
	end,

	["a mix color is the sprite's white shape over it"] = function()
		local white, asked = { Size = 1 }, {}
		local whites = {
			get = function(_self: any, name: string, ...: number): any
				table.insert(asked, { name, ... })
				return white
			end,
		}
		local _, sprites, frame = setup({ whites = whites })
		local region = Core.atlas:find("duo")
		local function drawnWith(color: any, amount: number, tint_: any?): { any }
			return frame(function()
				Draw.color(tint_ or Color.white)
				Draw.mixcol(color, amount)
				Draw.rect(region, 10, 20, -8, 8, 30)
				Draw.reset()
			end)
		end
		local function sorted(visible: { any }): (any, any)
			table.sort(visible, function(a: any, b: any): boolean
				return a.level < b.level
			end)
			return visible[1], visible[2]
		end
		local visible = drawnWith(Color.white, 0.5)
		assert.equal(#visible, 2)
		local own, over = sorted(visible)
		assert.equal(own.look.object, nil)
		assert.near(own.a, 1, 0.01)
		assert.equal(over.look.object, white)
		assert.near(over.a, 0.5, 0.01)
		assert.near(over.width, 8, 1e-6)
		assert.near(over.x, 10, 1e-6)
		assert.near(over.rotation, 30, 1e-6)
		assert.equal(over.flipX, own.flipX)
		assert.truthy(over.level > own.level)
		assert.equal(asked[1], { region.texture.name, region.u, region.v, region.u2, region.v2 })
		-- The batch's shader multiplies the mixed color with the sprite's, whose alpha both have.
		own, over = sorted(drawnWith(Color.valueOf("ff8000"), 0.5, Color.valueOf("80ff0080")))
		assert.near(own.r, 0.5, 0.01)
		assert.near(own.g, 1, 0.01)
		assert.near(own.a, 0.5, 0.01)
		assert.near(over.r, 0.5, 0.01)
		assert.near(over.g, 0.5, 0.01)
		assert.near(over.a, 0.25, 0.01)
		-- All of it: the sprite itself isn't seen. Hardly any: it isn't worth a sprite.
		visible = drawnWith(Color.white, 1)
		assert.equal(#visible, 1)
		assert.equal(visible[1].look.object, white)
		assert.near(visible[1].a, 1, 1e-6)
		visible = drawnWith(Color.white, 0.1)
		assert.equal(#visible, 1)
		assert.equal(visible[1].look.object, nil)
		-- While there is no white image, the tint turns toward the color.
		whites.get = function(): any
			return nil
		end
		visible = drawnWith(Color.valueOf("ff0000"), 0.5)
		assert.equal(#visible, 1)
		assert.near(visible[1].g, 0.5, 0.01)
		sprites:destroy()
	end,

	["a unit that a factory makes fades in under its shape in the shader's color"] = function()
		local white = { Size = 1 }
		local _, sprites, frame = setup({
			whites = {
				get = function(): any
					return white
				end,
			},
		})
		local region = Core.atlas:find("duo")
		local function construct(progress: number, alpha: number): (any, any)
			local visible = frame(function()
				Drawf.construct(10, 20, region, Color.valueOf("ff8000"), 30, progress, alpha, 0)
			end)
			table.sort(visible, function(a: any, b: any): boolean
				return a.level < b.level
			end)
			return visible[1], visible[2]
		end
		local own, over = construct(0.5, 1)
		assert.equal(own.look.object, nil)
		assert.near(own.a, 0.5, 0.01)
		assert.equal(over.look.object, white)
		-- The shader leaves a band free of the color, where abs(sin) is over 0.9: 0.287 of it.
		assert.near(over.a, 0.713, 0.01)
		assert.near(over.g, 0.5, 0.01)
		assert.near(over.b, 0, 0.01)
		assert.near(over.rotation, 30, 1e-6)
		-- A factory that stands still shows only the unit.
		own, over = construct(1, 0)
		assert.near(own.a, 1, 0.01)
		assert.equal(over, nil)
		sprites:destroy()
	end,

	["a block that is built fades in inside a border in the site's color"] = function()
		local _, sprites, frame = setup({
			whites = {
				get = function(): any
					return nil
				end,
			},
		})
		local region = Core.atlas:find("duo")
		local function build(progress: number): ({ any }, { any })
			local shader = Shaders.blockbuild
			shader.region, shader.progress, shader.alpha, shader.time = region, progress, 1, 0
			local images, sides = {}, {}
			for _, sprite in
				frame(function()
					Draw.shader(shader, true)
					Draw.color(Color.valueOf("ff8000"))
					Draw.rect(region, 10, 20, 8, 8)
					Draw.shader()
					Draw.reset()
				end)
			do
				table.insert(if sprite.look.kind == "image" then images else sides, sprite)
			end
			return images, sides
		end
		local images, sides = build(0.25)
		assert.equal(#images, 1)
		assert.near(images[1].a, 0.25, 0.01)
		-- The color is the border's alone.
		assert.near(images[1].b, 1, 0.01)
		assert.equal(#sides, 4)
		local area = 0
		for _, side in sides do
			area += math.abs(side.width * side.height)
			assert.near(side.b, 0, 0.01)
			assert.near(side.a, 0.75, 0.01)
			assert.truthy(math.abs(side.x - 10) < 4 and math.abs(side.y - 20) < 4)
		end
		-- 3.5 pixels, 0.875 units, around the 8 units of the block.
		assert.near(area, 8 * 8 - 6.25 * 6.25, 1e-3)
		-- Nothing is built yet: only the border.
		images, sides = build(0)
		assert.equal(#images, 0)
		assert.equal(#sides, 4)
		sprites:destroy()
	end,

	["a mask shows as all of the map, whichever part is asked for, right side up"] = function()
		local buffer = FrameBuffer.new(10, 20)
		local images = newImages({})
		local image = {}
		images.found[buffer:getTexture()] = { image = image, map = true, black = true }
		local backend, sprites, frame = setup({ images = images })
		-- The map is 80 by 160 from -4, -4. A window of it: 40 by 80 around x, y.
		local function window(x: number, y: number)
			Core.camera.position:set(x, y)
			Core.camera:resize(40, 80)
			Draw.color(1, 0, 0, 0.5)
			Draw.fbo(buffer:getTexture(), 10, 20, 8, 4)
		end
		local visible = frame(function()
			window(40, 80)
		end)
		assert.equal(#visible, 1)
		local sprite = visible[1]
		assert.equal(sprite.look.object, image)
		assert.near(sprite.x, 36, 1e-3)
		assert.near(sprite.y, 76, 1e-3)
		assert.near(sprite.width, 80, 1e-3)
		assert.near(sprite.height, 160, 1e-3)
		assert.equal(sprite.flipY, false, "its image has the top first")
		assert.near(sprite.r, 0, 1e-6)
		assert.near(sprite.a, 1, 1e-6)
		-- The camera moves and it doesn't.
		frame(function()
			window(50, 70)
		end)
		assert.equal(backend.calls.create, nil)
		assert.near(sprite.x, 36, 1e-2)
		assert.near(sprite.y, 76, 1e-2)
		-- One in a color of its own.
		images.found[buffer:getTexture()].black = false
		frame(function()
			window(40, 80)
		end)
		assert.near(sprite.r, 1, 0.01)
		assert.near(sprite.a, 0.5, 0.01)
		sprites:destroy()
	end,

	["where only a part of what is seen is drawn, a mask shows that part of the map"] = function()
		local buffer = FrameBuffer.new(10, 20)
		local images = newImages({})
		images.found[buffer:getTexture()] = { image = {}, map = true, black = true }
		local backend, sprites, frame = setup({ images = images })
		function backend.setLook() end
		function backend.setPart(_self: any, sprite: any, ...: number)
			sprite.part = { ... }
		end
		sprites.parted = true
		-- The map is 80 by 160 from -4, -4, and the box has the part from 16, 36 to 56, 116.
		Core.camera.position:set(0, 0)
		Core.camera:resize(4000, 4000)
		Core.camera.detail = Rect.new(16, 36, 40, 80)
		local function draw(detailed: boolean): { any }
			return frame(function()
				Draw.fbo(buffer:getTexture(), 10, 20, 8, 4, detailed)
			end)
		end
		local ok, fault = pcall(function()
			local sprite = draw(true)[1]
			assert.equal({ sprite.x, sprite.y, sprite.width, sprite.height }, { 36, 76, 40, 80 })
			for i, want in { 0.25, 0.25, 0.75, 0.75 } do
				assert.near(sprite.part[i], want, 1e-6)
			end
			-- All that is seen is all of the map, as for the fog.
			sprite = draw(false)[1]
			assert.near(sprite.x, 36, 1e-2)
			assert.near(sprite.width, 80, 1e-2)
			Core.camera.detail:set(16, 36, 0, 0)
			assert.equal(#draw(true), 0)
		end)
		Core.camera.detail = nil
		sprites:destroy()
		assert.truthy(ok, tostring(fault))
	end,

	["a scissor cuts a kept list, and a mask of the whole map"] = function()
		local texture = { name = "framebuffer" }
		local images = newImages({})
		images.found[texture] = { image = { Size = 1 }, map = true, black = true }
		local backend, _, frame = setup({ images = images })
		function backend.setCut(_self: any, sprite: any, left: number, bottom: number, right: number, top: number)
			sprite.cut = { left, bottom, right, top }
		end
		local kept = listOf(function()
			square(0, 0)
			square(20, 0)
			square(40, 0)
		end)
		-- The same table each frame, as FloorRenderer's.
		local call = { name = "list", list = kept }
		local function cut(left: number, right: number): { any }
			local shown = frame(function()
				Core.batch:call({
					name = "scissor",
					x = REACH + left,
					y = 0,
					width = right - left,
					height = REACH * 2,
				})
				Core.batch:call(call)
				Core.batch:call({ name = "scissor" })
			end)
			table.sort(shown, function(a: any, b: any): boolean
				return a.x < b.x
			end)
			return shown
		end
		local shown = cut(0, 30)
		assert.equal(#shown, 2)
		-- Half of the first is out of it.
		assert.equal({ shown[1].x, shown[1].width, shown[2].x, shown[2].width }, { 1, 2, 20, 4 })
		cut(0, 30)
		assert.equal(backend.calls, {})
		assert.equal(#cut(10, 100), 2)
		assert.equal(#cut(-10, 100), 3)
		assert.equal(#frame(function()
			Core.batch:call(call)
		end), 3)

		local region = { texture = texture, u = 0, v = 1, u2 = 1, v2 = 0 }
		local function mask(left: number, right: number): { any }
			return frame(function()
				Core.batch:call({
					name = "scissor",
					x = REACH + left,
					y = 0,
					width = right - left,
					height = REACH * 2,
				})
				Draw.rect(region, 0, 0, 100, 100)
			end)
		end
		shown = mask(-25, 1000)
		assert.equal(#shown, 1)
		assert.equal(shown[1].cut, { 0.25, 0, 0, 0 })
		assert.equal(#mask(60, 100), 0)
	end,

	["the ambient light is one rectangle over what is seen"] = function()
		local _, sprites, frame = setup()
		local function lit(alpha: number, beside: number?): { any }
			return frame(function()
				square(0, 0)
				Core.batch:call({ name = "lightBegin" })
				square(10, 0)
				Core.batch:call({ name = "lightEnd", ambient = Color.new(0, 0, 0.2, alpha) })
				square(20, 0)
			end, beside)
		end
		local visible = lit(0.6)
		assert.equal(#visible, 3)
		local dark
		for _, sprite in visible do
			if sprite.width == 2 * REACH then
				dark = sprite
			end
		end
		assert.near(dark.a, 0.6, 1e-6)
		assert.near(dark.b, 0.2, 0.01)
		assert.equal(dark.height, 2 * REACH)
		assert.truthy(dark.level > at(visible, 0, 0).level or at(visible, 0, 0) == dark)
		assert.truthy(at(visible, 20, 0).level > dark.level)
		assert.equal(#lit(0), 2)
		-- And as far beside it as the camera may go before the next.
		local wide = 0
		for _, sprite in lit(0.6, 7) do
			wide = math.max(wide, sprite.width)
		end
		assert.equal(wide, 2 * REACH + 14)
		sprites:destroy()
	end,

	["a sprite whose clear edges were cut shows its whole image, where the rest of it stays"] = function()
		local _, sprites, frame = setup({
			cropped = function(): (number, number, number, number)
				return 0.25, 0.5, 0.75, 1
			end,
		})
		local region = Core.atlas:find("plain")
		local part = region.texture
		local cut: any = Draw.wrap(part)
		cut:set(0.25, 0.5, 0.75, 1)
		-- The middle two quarters across, and the lower half: 10 by 20 of 20 by 40, whose middle is 10 higher.
		local sprite = frame(function()
			Draw.rect(cut, 100, 50, 10, 20)
		end)[1]
		assert.equal({ sprite.look.u, sprite.look.v, sprite.look.u2, sprite.look.v2 }, { 0, 0, 1, 1 })
		assert.near(sprite.x, 100, 1e-3)
		assert.near(sprite.y, 60, 1e-3)
		assert.near(sprite.width, 20, 1e-3)
		assert.near(sprite.height, 40, 1e-3)
		-- Turned a quarter to the left, up is left.
		sprite = frame(function()
			Draw.rect(cut, 100, 50, 10, 20, 90)
		end)[1]
		assert.near(sprite.x, 90, 1e-3)
		assert.near(sprite.y, 50, 1e-3)
		-- Upside down.
		sprite = frame(function()
			Draw.rect(cut, 100, 50, 10, -20)
		end)[1]
		assert.near(sprite.y, 40, 1e-3)
		assert.equal(sprite.flipY, true)
		-- Another part of it is a part.
		cut:set(0.25, 0.5, 0.75, 0.75)
		sprite = frame(function()
			Draw.rect(cut, 100, 50, 10, 20)
		end)[1]
		assert.near(sprite.look.v2, 0.75, 1e-6)
		assert.near(sprite.width, 10, 1e-3)
		sprites:destroy()
	end,

	["a ring is a rectangle to a segment, with no gaps"] = function()
		-- A ring of 16 sides, 2 wide.
		local inner, outer, sides = 9, 11, 16
		local covered = {}
		for i = 0, sides - 1 do
			local a, b = i / sides * 2 * math.pi, (i + 1) / sides * 2 * math.pi
			local rect = Shapes.strip(
				math.cos(a) * inner,
				math.sin(a) * inner,
				math.cos(a) * outer,
				math.sin(a) * outer,
				math.cos(b) * outer,
				math.sin(b) * outer,
				math.cos(b) * inner,
				math.sin(b) * inner
			) :: any
			assert.truthy(rect ~= nil, tostring(i))
			assert.near(math.min(rect.width, rect.height), 2 * math.cos(math.pi / sides), 1e-6)
			table.insert(covered, rect)
		end
		for n = 0, 719 do
			local angle = math.rad(n / 2)
			local x, y = math.cos(angle) * 10, math.sin(angle) * 10
			local hit = false
			for _, rect in covered do
				local turn = math.rad(-rect.rotation)
				local dx, dy = x - rect.x, y - rect.y
				local lx, ly = dx * math.cos(turn) - dy * math.sin(turn), dx * math.sin(turn) + dy * math.cos(turn)
				hit = hit or math.abs(lx) <= rect.width / 2 + 1e-6 and math.abs(ly) <= rect.height / 2 + 1e-6
			end
			assert.truthy(hit, `a gap at {n / 2} degrees`)
		end
		-- No ring's: a wedge, a parallelogram, one much narrower at an end, a kite.
		assert.equal(Shapes.strip(0, 0, 5, 9, 5, 9, 10, 0), nil)
		assert.equal(Shapes.strip(0, 0, 3, 10, 13, 10, 10, 0), nil)
		assert.equal(Shapes.strip(0, 0, 3, 10, 7, 10, 10, 0), nil)
		assert.equal(Shapes.strip(0, 16, -32, 46, 0, 64, 32, 46), nil)
	end,
}

return keep({ Core }, tests)
