--!strict
-- Rodustry: original file (GPL-3.0).
-- The renderer's pure half (roblox/client/render): quads as shapes, the levels that keep the drawing order, and
-- SpriteFrame, which draws real draw lists through a backend that notes what it is told.

local assert = require("../assert")
local drawn = require("../drawn")
local newBackend = require("./backend")
local Core = require("../../src/core/arc/Core")
local Color = require("../../src/core/arc/graphics/Color")
local DrawList = require("../../src/view/DrawList")
local Draw = require("../../src/core/arc/graphics/g2d/Draw")
local Gl = require("../../src/core/arc/graphics/Gl")
local Fill = require("../../src/core/arc/graphics/g2d/Fill")
local Levels = require("../../roblox/client/render/Levels")
local Mat = require("../../src/core/arc/math/Mat")
local NinePatch = require("../../src/core/arc/graphics/g2d/NinePatch") :: any
local Num = require("../../src/core/java/Num")
local Lines = require("../../src/core/arc/graphics/g2d/Lines")
local Rand = require("../../src/core/arc/math/Rand")
local Shapes = require("../../roblox/client/render/Shapes")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Texture = require("../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion")

local function frame(list: any, sprites: any, draw: () -> (), far: number?)
	local reach = far or 1000
	list:begin()
	Draw.reset()
	draw()
	list:finish()
	sprites:show(list, -reach, -reach, reach, reach)
end

local function setup(): (any, any, any)
	local list = drawn.setup()
	local backend = newBackend()
	return list, SpriteFrame.new(backend), backend
end

local function cleanup()
	local core: any = Core
	core.batch, core.camera, core.atlas = nil, nil, nil
end

-- The area of what a list of right triangles covers, and whether a point is in one of them.
local function inside(t: Shapes.RightTriangle, x: number, y: number): boolean
	local angle = math.rad(-t.rotation)
	local dx, dy = x - t.x, y - t.y
	local lx = (dx * math.cos(angle) - dy * math.sin(angle)) / t.width + 0.5
	local ly = (dx * math.sin(angle) + dy * math.cos(angle)) / t.height + 0.5
	if t.flipped then
		ly = 1 - ly
	end
	-- Below the diagonal from the bottom left to the top right.
	return ly >= 0 and lx <= 1 and ly <= lx
end

return {
	["a quad's rectangle has its corners"] = function()
		local rand = Rand.new(5)
		for _ = 1, 200 do
			local x, y = rand:random(-50, 50), rand:random(-50, 50)
			local w, h, turn = rand:random(0.5, 30), rand:random(0.5, 30), rand:random(-180, 180)
			local mirrored = rand:chance(0.5)
			local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
			local corners = {}
			for _, c in { { -1, -1 }, { -1, 1 }, { 1, 1 }, { 1, -1 } } do
				local lx, ly = c[1] * w / 2, c[2] * h / 2 * (if mirrored then -1 else 1)
				table.insert(corners, x + lx * cos - ly * sin)
				table.insert(corners, y + lx * sin + ly * cos)
			end
			local rect = Shapes.rect(table.unpack(corners :: any)) :: any
			assert.near(rect.x, x, 1e-6)
			assert.near(rect.y, y, 1e-6)
			assert.near(rect.width, w, 1e-6)
			assert.near(rect.height, h, 1e-6)
			assert.near((rect.rotation - turn + 180) % 360 - 180, 0, 1e-6)
			assert.equal(rect.flipped, mirrored)
			-- Moving one corner breaks it.
			corners[5] += 1
			assert.equal(Shapes.rect(table.unpack(corners :: any)), nil)
		end
		-- A parallelogram, and a rectangle with no width or no height.
		assert.equal(Shapes.rect(0, 0, 3, 10, 13, 10, 10, 0), nil)
		assert.equal(Shapes.rect(0, 0, 0, 10, 0, 10, 0, 0), nil)
		assert.equal(Shapes.rect(0, 0, 0, 0, 10, 0, 10, 0), nil)
	end,

	["a texture that repeats shows whole copies side by side"] = function()
		local list, sprites, backend = setup()
		local noise = Texture.new(128, 128)
		noise.name = "noise"
		local region = TextureRegion.new(noise)
		-- The copies of a texture 100 wide that show in a view of 80, scrolled so far: one sprite has them all, and is told
		-- which part of the images side by side it shows. Each whole, or cut where the sprite ends.
		local function drawAt(u: number, v: number, width: number, height: number, cut: boolean?): { any }
			frame(list, sprites, function()
				region:set(u, v, u + 0.8, v + 0.8)
				Draw.rect(region, 0, 0, width, height)
			end, 40)
			local seen = backend.visible()
			assert.equal(#seen, 1)
			local sprite = seen[1]
			assert.equal(sprite.look.repeats, true)
			assert.equal(sprite.flipX or sprite.flipY, false)
			local wide, tall = sprite.width / (sprite.u2 - sprite.u), sprite.height / (sprite.v2 - sprite.v)
			local left, top = sprite.x - sprite.width / 2, sprite.y + sprite.height / 2
			local copies = {}
			for column = math.floor(sprite.u + 1e-4), math.ceil(sprite.u2 - 1e-4) - 1 do
				for row = math.ceil(sprite.v2 - 1e-4) - 1, math.floor(sprite.v + 1e-4), -1 do
					local a, b, a2, b2 = column, row, column + 1, row + 1
					if cut then
						a, b = math.max(a, sprite.u), math.max(b, sprite.v)
						a2, b2 = math.min(a2, sprite.u2), math.min(b2, sprite.v2)
					end
					table.insert(copies, {
						x = left + ((a + a2) / 2 - sprite.u) * wide,
						y = top - ((b + b2) / 2 - sprite.v) * tall,
						width = (a2 - a) * wide,
						height = (b2 - b) * tall,
						u = a - column,
						u2 = a2 - column,
						v = b - row,
						v2 = b2 - row,
					})
				end
			end
			return copies
		end
		noise:setWrap(Texture.TextureWrap["repeat"])
		-- Its left is 0.5 into the texture, and its top 0.7.
		local seen = drawAt(3.5, -0.3, 80, 80)
		assert.equal(#seen, 4)
		for i, at in { { -40, -40 }, { -40, 60 }, { 60, -40 }, { 60, 60 } } do
			assert.near(seen[i].x, at[1], 1e-4)
			assert.near(seen[i].y, at[2], 1e-4)
			assert.near(seen[i].width, 100, 1e-4)
			assert.near(seen[i].height, 100, 1e-4)
		end
		-- As it scrolls, the same one shows more of them.
		local created = backend.calls.create
		for n = 1, 50 do
			assert.equal(#drawAt(3.5 + n * 0.001, -0.3 - n * 0.001, 80, 80), 4)
		end
		assert.equal(backend.calls.create, created)

		-- Upside down, as the weather draws it: 0.7 is at the bottom. Each copy is upright, in its place.
		seen = drawAt(3.5, -0.3, 80, -80)
		assert.near(seen[1].y, -60, 1e-4)
		assert.near(seen[2].y, 40, 1e-4)

		-- One that ends in the view is cut there.
		seen = drawAt(3.5, 0.1, 40, 40, true)
		assert.equal(#seen, 2)
		assert.near(seen[1].x, -7.5, 1e-4)
		assert.near(seen[1].width, 25, 1e-4)
		assert.near(seen[1].u, 0.5, 1e-4)
		assert.near(seen[1].u2, 1, 1e-4)
		assert.near(seen[2].x, 12.5, 1e-4)
		assert.near(seen[2].width, 15, 1e-4)
		assert.near(seen[2].u, 0, 1e-4)
		assert.near(seen[2].u2, 0.3, 1e-4)
		assert.near(seen[2].v, 0.1, 1e-4)
		assert.near(seen[2].v2, 0.9, 1e-4)
		cleanup()
	end,

	["right triangles cover exactly their triangle"] = function()
		local rand = Rand.new(9)
		for n = 1, 60 do
			local p = {}
			for i = 1, 6 do
				p[i] = rand:random(-20, 20)
			end
			local x1, y1, x2, y2, x3, y3 = table.unpack(p)
			local double = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1)
			if math.abs(double) < 20 then
				continue
			end
			local out = {}
			Shapes.triangle(out, x1, y1, x2, y2, x3, y3)
			assert.truthy(#out == 1 or #out == 2)
			local area = 0
			for _, t in out do
				area += t.width * t.height / 2
			end
			assert.near(area, math.abs(double) / 2, 1e-6)
			for _ = 1, 40 do
				-- A point in the triangle or around it, by its weights, off the edges.
				local a, b = rand:random(-0.4, 1.2), rand:random(-0.4, 1.2)
				local c = 1 - a - b
				if math.min(math.abs(a), math.abs(b), math.abs(c)) < 0.001 then
					continue
				end
				local x, y = a * x1 + b * x2 + c * x3, a * y1 + b * y2 + c * y3
				local covered = false
				for _, t in out do
					covered = covered or inside(t, x, y)
				end
				assert.equal(covered, a > 0 and b > 0 and c > 0, `triangle {n}`)
			end
		end
		-- One with no area gives none, and one with a right angle on its base only itself.
		local none = {}
		Shapes.triangle(none, 1, 1, 1, 1, 1, 1)
		Shapes.triangle(none, 0, 0, 5, 5, 10, 10)
		assert.equal(#none, 0)
		local two = {}
		Shapes.quad(two, 0, 0, 0, 10, 10, 10, 10, 0)
		local area = 0
		for _, t in two do
			area += t.width * t.height / 2
		end
		assert.near(area, 100, 1e-6)
	end,

	["levels put a sprite above what it touches, and leave the rest low"] = function()
		local levels = Levels.new()
		assert.equal(levels:place(4, 4, 8, 8, 0), 1)
		-- The tile next to it, edge to edge.
		assert.equal(levels:place(12, 4, 8, 8, 0), 1)
		assert.equal(levels:place(4, 12, 8, 8, 0), 1)
		-- Across the two.
		assert.equal(levels:place(8, 4, 8, 8, 0), 2)
		assert.equal(levels:place(12, 4, 8, 8, 0), 3)
		assert.equal(levels:place(4, 12, 8, 8, 0), 2)
		-- Turned an eighth, a tile's sprite reaches over its neighbors, on every side.
		assert.equal(levels:place(100, 100, 8, 8, 0), 1)
		assert.equal(levels:place(92, 108, 8, 8, 0), 1)
		assert.equal(levels:place(100, 100, 8, 8, 45), 2)
		assert.equal(levels:place(92, 108, 8, 8, 0), 3)
		-- A line is long one way only, turned a quarter the other.
		assert.equal(levels:place(-100, -100, 40, 1, 90), 1)
		assert.equal(levels:place(-100, -116, 1, 1, 0), 2)
		assert.equal(levels:place(-116, -100, 1, 1, 0), 1)
		-- Something over the whole screen is above everything, and everything after is above it.
		assert.equal(levels:place(0, 0, 4000, 4000, 0), 4)
		assert.equal(levels:place(-500, 500, 8, 8, 0), 5)
		levels:clear()
		assert.equal(levels:place(-500, 500, 8, 8, 0), 1)
		-- No size still has a place.
		assert.equal(levels:place(-500, 500, 0, 0, 0), 2)
	end,

	["in a list that is scrolled a row keeps its levels, whichever rows are there with it"] = function()
		local levels = Levels.new(32)
		levels.deep = 600
		-- A row's button, and two things on it. Each touches a cell that the next row does.
		local function rows(from: number, to: number): { [number]: string }
			levels:within(0, 0, 400, 600)
			levels:clear()
			local out = {}
			for i = from, to do
				local y = 600 - 53 * i
				local button = levels:place(200, y, 300, 50, 0)
				local text, mark = levels:place(150, y, 100, 23, 0), levels:place(180, y, 30, 30, 0)
				assert.truthy(button < text and text < mark, "in the order that they are drawn")
				out[i] = `{button} {text} {mark}`
			end
			return out
		end
		local all = rows(1, 30)
		for _, some in { { 5, 15 }, { 6, 16 }, { 2, 12 }, { 20, 30 } } do
			for i, had in rows(some[1], some[2]) do
				assert.equal(had, all[i], `row {i} of {some[1]} to {some[2]}`)
			end
		end
	end,

	["what lies on the ground piles up in a few levels, in order, and the rest is over all of it"] = function()
		local levels = Levels.new(8, 4, true)
		levels:clear()
		local floor = levels:over(nil, "floor")
		local before = floor
		for _ = 1, 200 do
			local level = levels:put(20, 20, 10, 10, Levels.FINE)
			assert.truthy(level > before + 1 / 100, "two in one plane")
			before = level
		end
		assert.truthy(before < floor + 7, `200 of them took {before - floor} levels`)
		assert.equal(levels:put(200, 200, 4, 4, Levels.FINE), floor + 1 / 32)
		assert.truthy(levels:put(20, 20, 4, 4) >= before + 1)
		assert.truthy(levels:over(nil, "walls") >= before + 2)
		levels:clear()
		assert.equal(levels:put(200, 200, 4, 4) % 1, 0)
		-- One over everything has a level, however little it needs.
		assert.equal(levels:put(0, 0, 4000, 4000, Levels.FINE) % 1, 0)
	end,

	["images below the blocks lie close on each other, and what isn't an image keeps its level"] = function()
		local function highest(ground: number?): { number }
			local list, backend = drawn.setup(), newBackend()
			local sprites = SpriteFrame.new(backend, { ground = ground })
			frame(list, sprites, function()
				Draw.z(100)
				Draw.rect("plain", 20, 30, 16, 16)
			end)
			frame(list, sprites, function()
				Draw.z(1)
				Draw.rect("plain", 20, 30, 16, 16)
				Draw.z(10)
				for _ = 1, 64 do
					Draw.rect("wide", 20, 30, 16, 16, 45)
				end
				-- A white shape is a part without an image.
				Fill.rect(20, 30, 8, 8)
				Draw.rect("plain", 20, 30, 8, 8)
				Draw.z(30)
				Draw.rect("plain", 20, 30, 8, 8)
				Draw.rect("plain", 20, 30, 8, 8)
			end)
			local levels = {}
			for _, sprite in backend.visible() do
				table.insert(levels, sprite.level)
			end
			table.sort(levels)
			assert.equal(#levels, 69)
			sprites:destroy()
			cleanup()
			return { levels[1], levels[65], levels[66], levels[67], levels[68], levels[69] }
		end
		assert.equal(highest(nil), { 1, 65, 66, 67, 68, 69 })
		local fine = 1 / 32
		assert.equal(highest(30), { fine, 65 * fine, 1 + 65 * fine, 1 + 66 * fine, 2 + 66 * fine, 3 + 66 * fine })
	end,

	["a draw list's sprites and lines show where they are drawn, in color"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			Draw.color(1, 0.5, 0.25, 0.5)
			Draw.rect("plain", 20, 30, 16, 8, 30)
			Draw.color()
			Draw.mixcol(Color.new(0, 1, 0, 1), 1)
			Draw.rect("wide", -20, 30, -16, 8)
			Draw.mixcol()
			Lines.stroke(2)
			Lines.line(0, 0, 0, 10, false)
			Fill.tri(100, 0, 110, 0, 100, 10)
		end)
		local seen = backend.visible()
		assert.equal(seen[1].look.image, "plain")
		assert.equal(seen[1].look.kind, "image")
		assert.near(seen[1].x, 20, 1e-3)
		assert.near(seen[1].y, 30, 1e-3)
		assert.near(seen[1].width, 16, 1e-3)
		assert.near(seen[1].height, 8, 1e-3)
		assert.near(seen[1].rotation, 30, 1e-3)
		assert.near(seen[1].r, 1, 0.003)
		assert.near(seen[1].g, 0.5, 0.003)
		assert.near(seen[1].b, 0.25, 0.003)
		assert.near(seen[1].a, 0.5, 0.005)
		-- Flipped by a negative width, and tinted by the color mixed in.
		assert.equal(seen[2].look.image, "wide")
		assert.equal(seen[2].flipX, true)
		assert.equal(seen[2].flipY, false)
		assert.near(seen[2].width, 16, 1e-3)
		assert.near(seen[2].r, 0, 0.01)
		assert.near(seen[2].g, 1, 0.01)
		assert.near(seen[2].a, 1, 0.001)
		-- The line is a plain rectangle, 10 long and 2 wide, and the triangle one or two wedges.
		assert.equal(seen[3].look.kind, "rect")
		assert.near(seen[3].x, 0, 1e-3)
		assert.near(seen[3].y, 5, 1e-3)
		assert.near(math.max(seen[3].width, seen[3].height), 10, 1e-3)
		assert.near(math.min(seen[3].width, seen[3].height), 2, 1e-3)
		assert.equal(seen[4].look.kind, "triangle")
		local area = 0
		for i = 4, #seen do
			area += seen[i].width * seen[i].height / 2
		end
		assert.near(area, 50, 1e-2)
		cleanup()
	end,

	["what a frame shows no more goes in the call that moves the rest, or in one of its own"] = function()
		local list, sprites, backend = setup()
		local calls = 0
		local move = backend.move
		function backend.hideAll(_self: any, gone: { any }, count: number)
			calls += 1
			assert.equal(#gone, count)
			for _, sprite in gone do
				assert.truthy(sprite.alive, "destroyed before it is hidden")
				backend:hide(sprite)
			end
		end
		function backend.move(
			self: any,
			moved: { any },
			placements: { number },
			count: number,
			gone: { any },
			hides: number
		)
			move(self, moved, placements, count)
			calls += 1
			assert.equal(#gone, hides)
			for _, sprite in gone do
				-- What is after the first count is an earlier frame's.
				assert.truthy(sprite.alive and (table.find(moved, sprite) or math.huge) > count)
				backend:hide(sprite)
			end
		end
		local many, x = 4, 0
		local function draw()
			Draw.rect("plain", x, 0)
			for i = 1, many do
				Draw.rect("plain", i * 40, 0)
				Draw.rect("wide", i * 40, 100)
				Fill.rect(i * 40, 200, 8, 8)
			end
		end
		frame(list, sprites, draw)
		assert.equal(calls, 1)
		assert.equal(#backend.visible(), 13)
		-- Three pools have some that go, and one moves.
		calls, many, x = 0, 2, 5
		frame(list, sprites, draw)
		assert.equal(calls, 1)
		assert.equal(backend.calls.hide, 6)
		assert.equal(#backend.visible(), 7)
		-- Nothing moves.
		calls, many = 0, 1
		frame(list, sprites, draw)
		assert.equal(calls, 1)
		assert.equal(#backend.visible(), 4)
		calls = 0
		frame(list, sprites, draw)
		assert.equal(calls, 0)
		-- One that goes for good in the frame that hides it is hidden while it is still there (hideAll and move look).
		sprites.keep, many = 0, 0
		frame(list, sprites, draw)
		assert.equal(#backend.visible(), 1)
		assert.equal(backend.calls.hide, 12)
		assert.truthy(backend.calls.destroy > 0)
		-- All of it.
		many = 2
		frame(list, sprites, draw)
		calls = 0
		sprites:hide()
		assert.equal(calls, 1)
		assert.equal(#backend.visible(), 0)
		cleanup()
	end,

	["a frame like the last sends nothing, and one that differs sends the difference"] = function()
		local list, sprites, backend = setup()
		local x, extra = 0, false
		local function draw()
			for i = 1, 5 do
				Draw.rect("plain", i * 40, 0)
			end
			Draw.color(Color.new(1, 0, 0, 1))
			Draw.rect("wide", x, 100)
			if extra then
				Draw.rect("wide", 0, 200)
			end
		end
		frame(list, sprites, draw)
		assert.equal(backend.calls.create, 6)
		assert.equal(backend.calls.moved, 6)
		backend.calls = {}
		frame(list, sprites, draw)
		assert.equal(next(backend.calls), nil)
		-- One moved, by enough to see.
		x = 0.001
		frame(list, sprites, draw)
		assert.equal(next(backend.calls), nil)
		x = 5
		frame(list, sprites, draw)
		assert.equal(backend.calls.moved, 1)
		assert.equal(backend.calls.color, nil)
		-- One more, then gone, then back: the sprite is kept.
		extra = true
		frame(list, sprites, draw)
		assert.equal(backend.calls.create, 1)
		extra = false
		frame(list, sprites, draw)
		assert.equal(backend.calls.hide, 1)
		assert.equal(#backend.visible(), 6)
		frame(list, sprites, draw)
		assert.equal(backend.calls.hide, 1)
		extra = true
		frame(list, sprites, draw)
		assert.equal(backend.calls.create, 1)
		assert.equal(#backend.visible(), 7)
		-- Unused for long enough, it goes.
		sprites.keep = 3
		extra = false
		for _ = 1, 3 do
			frame(list, sprites, draw)
		end
		assert.equal(backend.calls.destroy, nil)
		frame(list, sprites, draw)
		assert.equal(backend.calls.destroy, 1)
		extra = true
		frame(list, sprites, draw)
		assert.equal(backend.calls.create, 2)
		sprites:destroy()
		assert.equal(backend.calls.destroy, 8)
		cleanup()
	end,

	["plain shapes have no flip, a turn is from 0 to 360, and a color from a texture is a plain shape"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			Draw.rect("white", 0, 0, -8, -8, -20)
			-- Its corners run the other way around.
			Fill.quad(50, 0, 60, 0, 60, 10, 50, 10)
			Draw.rect("plain", 100, 0, 8, 8, -20)
			local texture = Core.atlas:find("wide").texture
			local function sliver(x: number, u: number, v: number, u2: number, v2: number)
				local region = TextureRegion.new(texture, u, v, u2, v2)
				Fill.quad(region, x, 10, x, 0, x + 10, 0, x + 10, 10)
			end
			sliver(150, 0.5, 0, 0.5, 1)
			sliver(170, 0, 0.5, 1, 0.5)
			Fill.tri(200, 0, 220, 0, 205, 10)
		end)
		local kinds = {}
		for _, sprite in backend.visible() do
			assert.equal(sprite.flipX, false)
			assert.truthy(not sprite.flipY or sprite.look.kind == "triangle")
			table.insert(kinds, sprite.look.kind)
			assert.truthy(sprite.rotation >= 0 and sprite.rotation < 360)
			if sprite.x < 40 or sprite.look.kind == "image" then
				assert.near(sprite.rotation, 340, 1e-3)
			end
		end
		assert.equal(table.concat(kinds, " "), "rect rect image rect rect triangle triangle")
		-- Triangles turned any way are too, and none is mirrored left to right.
		frame(list, sprites, function()
			for turn = 0, 330, 30 do
				local a, b = math.rad(turn), math.rad(turn + 100)
				Fill.tri(0, 0, math.cos(a) * 20, math.sin(a) * 20, math.cos(b) * 9, math.sin(b) * 9)
			end
		end)
		for _, sprite in backend.visible() do
			assert.equal(sprite.flipX, false)
			assert.truthy(sprite.rotation >= 0 and sprite.rotation < 360)
		end
		cleanup()
	end,

	["what is clear, broken or off the screen isn't shown"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			Draw.rect("plain", 50, 0) -- on the edge
			Draw.rect("plain", 200, 0)
			Draw.rect("plain", -200, 0)
			Draw.rect("plain", 0, 200)
			Draw.rect("plain", 0, -200)
			Draw.rect("plain", 0 / 0, 0)
			Draw.rect("plain", 0, 0, 0, 8)
			Lines.line(200, 0, 210, 0)
			Fill.quad(0, 0 / 0, 0, 10, 10, 10, 10, 0)
			Fill.quad(0 / 0, 0, 0, 10, 10, 10, 10, 0)
			Draw.alpha(0)
			Draw.rect("plain", 0, 0)
			Lines.line(0, 0, 10, 0)
		end, 50)
		assert.equal(#backend.visible(), 1)
		assert.equal(backend.visible()[1].x, 50)
		cleanup()
	end,

	["sprites that overlap keep their order, whatever their looks"] = function()
		local list, sprites, backend = setup()
		local rand = Rand.new(3)
		-- The list's own order, by the center each command has: every pair that overlaps must be higher when later.
		local placed: { { number } } = {}
		frame(list, sprites, function()
			list:setSort(true)
			for i = 1, 200 do
				Draw.z(rand:randomInt(1, 4))
				local name = if i % 3 == 0 then "plain" elseif i % 3 == 1 then "wide" else "half"
				Draw.rect(name, rand:random(-60, 60), rand:random(-60, 60), 12, 9, rand:random(0, 360))
			end
			Draw.flush()
			list:setSort(false)
		end)
		for i = 0, list.count - 1 do
			if list:kind(i) == list.SPRITE then
				local x, y = list:rect(i)
				table.insert(placed, { x, y })
			end
		end
		assert.equal(#placed, 200)
		local levelAt: { [string]: number } = {}
		for _, sprite in backend.visible() do
			levelAt[string.format("%.2f %.2f", sprite.x, sprite.y)] = sprite.level
		end
		local overlaps = 0
		for i, a in placed do
			for j = i + 1, #placed do
				local b = placed[j]
				if math.abs(a[1] - b[1]) < 6 and math.abs(a[2] - b[2]) < 6 then
					overlaps += 1
					local low = levelAt[string.format("%.2f %.2f", a[1], a[2])]
					local high = levelAt[string.format("%.2f %.2f", b[1], b[2])]
					assert.truthy(high > low, `{i} and {j}`)
				end
			end
		end
		assert.truthy(overlaps > 100, tostring(overlaps))
		cleanup()
	end,

	["quads average their colors and keep their texture, and steps go to the renderer"] = function()
		local list, sprites, backend = setup()
		local steps = {}
		sprites.onStep = function(from: any, i: number)
			table.insert(steps, from:source(i).name)
		end
		local red, clear = Color.new(1, 0, 0, 1):toFloatBits(), Color.new(0, 0, 1, 0):toFloatBits()
		frame(list, sprites, function()
			Fill.quad(0, 0, red, 0, 10, red, 10, 10, clear, 10, 0, clear)
			local region = Core.atlas:find("half")
			-- Upstream gives a quad's first corner the texture's top left: this one is upright, and the next upside down.
			Fill.quad(region, 50, 10, 50, 0, 60, 0, 60, 10)
			Fill.quad(region, 70, 0, 70, 10, 80, 10, 80, 0)
			list:call({ name = "bloom" })
		end)
		local seen = backend.visible()
		assert.equal(seen[1].look.kind, "rect")
		assert.near(seen[1].r, 1, 0.01)
		assert.near(seen[1].b, 0, 0.01)
		assert.near(seen[1].a, 0.5, 0.01)
		assert.equal(seen[2].look.image, "half")
		assert.equal(seen[2].flipX, false)
		assert.equal(seen[2].flipY, false)
		assert.near(seen[2].rotation, 0, 1e-6)
		assert.equal(seen[3].look.image, "half")
		assert.equal(seen[3].flipX, false)
		assert.equal(seen[3].flipY, true)
		assert.equal(table.concat(steps, " "), "bloom")
		cleanup()
	end,

	["a sprite whose corners sway keeps its texture, and one drawn out of shape has none"] = function()
		local list, sprites, backend = setup()
		local sway = 0.3
		for _, turn in { 0, 90, 131, 270 } do
			for _, height in { 24, -24 } do
				frame(list, sprites, function()
					local corner = 0
					-- As TreeBlock draws a tree.
					Draw.rectv(Core.atlas:find("half"), 40, 30, 32, height, turn, function(at: any)
						corner += 1
						at:add(if corner % 2 == 0 then sway else -sway, if corner > 2 then sway else -sway / 2)
					end)
				end)
				local seen = backend.visible()
				assert.equal(#seen, 1, `{turn} {height}`)
				local sprite = seen[1]
				assert.equal(sprite.look.image, "half")
				assert.near(sprite.x, 40, sway)
				assert.near(sprite.y, 30, sway)
				assert.near(sprite.width, 32, 2 * sway)
				assert.near(sprite.height, 24, 2 * sway)
				-- Its flips and its turn are those of the sprite that stands still, give or take the sway.
				frame(list, sprites, function()
					Draw.rectv(Core.atlas:find("half"), 40, 30, 32, height, turn, function() end)
				end)
				local still = backend.visible()[1]
				assert.equal(sprite.flipX, still.flipX)
				assert.equal(sprite.flipY, still.flipY)
				assert.near((sprite.rotation - still.rotation + 180) % 360 - 180, 0, 2)
			end
		end
		frame(list, sprites, function()
			Fill.quad(Core.atlas:find("half"), 50, 10, 50, 0, 60, 0, 90, 40)
		end)
		for _, sprite in backend.visible() do
			assert.equal(sprite.look.kind, "triangle")
		end
		cleanup()
	end,

	["a tint multiplies, and a mix color pulls it toward itself, by its alpha"] = function()
		local list, sprites, backend = setup()
		local rand = Rand.new(21)
		for n = 1, 60 do
			local c, m = {}, {}
			for i = 1, 4 do
				c[i], m[i] = rand:random(0.2, 1), rand:random(0, 1)
			end
			frame(list, sprites, function()
				Draw.color(c[1], c[2], c[3], c[4])
				Draw.mixcol(Color.new(m[1], m[2], m[3], 1), m[4])
				Draw.rect("plain", 0, 0)
				Draw.mixcol()
			end)
			local seen = backend.visible()
			assert.equal(#seen, 1)
			for i, name in { "r", "g", "b" } do
				-- What upstream's shader makes of a white pixel, times the color.
				local want = c[i] * (1 - m[4] + m[i] * m[4])
				assert.near(seen[1][name], want, 0.012, `{n} {name}`)
			end
			assert.near(seen[1].a, c[4], 0.008, `{n} alpha`)
		end
		cleanup()
	end,

	["a sprite that flashes and an upright quad show the short way as they do the long way"] = function()
		local list = drawn.setup()
		local rand = Rand.new(33)
		-- The white images come late, as they do in the game, and each is asked for until it is there.
		local images: { [string]: any }, asked = {}, 0
		local whites = {
			get = function(_self: any, name: string, u: number, v: number, u2: number, v2: number): any?
				asked += 1
				return images[`{name} {u} {v} {u2} {v2}`]
			end,
		}
		local function shown(long: boolean, draws: { () -> () }): { any }
			local backend = newBackend()
			local sprites = SpriteFrame.new(backend, { whites = whites } :: any)
			for _ = 1, 2 do
				frame(list, sprites, function()
					if long then
						-- A scissor around all of it cuts nothing, but nothing in it goes the short way.
						list:call({ name = "scissor", x = 0, y = 0, width = 2000, height = 2000 })
					end
					for _, draw in draws do
						draw()
					end
				end)
			end
			return backend.visible()
		end
		local flashed = 0
		for round = 1, 40 do
			if round == 10 then
				for _, name in { "plain", "wide" } do
					local region = Core.atlas:find(name)
					local minU, maxU = math.min(region.u, region.u2), math.max(region.u, region.u2)
					local minV, maxV = math.min(region.v, region.v2), math.max(region.v, region.v2)
					images[`{region.texture.name} {minU} {minV} {maxU} {maxV}`] =
						{ name = name, Size = { X = 8, Y = 8 } }
				end
			end
			local draws = {}
			for _ = 1, 8 do
				local x, y, w, h =
					rand:random(-90, 90), rand:random(-90, 90), rand:random(-20, 20), rand:random(-20, 20)
				local turn = if rand:chance(0.3) then 0 else rand:random(-400, 400)
				local a, m = rand:random(0.2, 1), rand:random(3)
				local mix = if m < 1 then 1 elseif m < 1.3 then 0.05 else rand:random(0, 1)
				local name = if rand:chance(0.5) then "plain" else "wide"
				table.insert(draws, function()
					Draw.color(1, a, 0.5, a)
					Draw.mixcol(Color.new(a, 1, mix, 1), mix)
					Draw.rect(name, x, y, w, h, turn)
					Fill.quad(x, y, x, y + h, x + w, y + h, x + w, y)
					Draw.mixcol()
				end)
			end
			local short, long = shown(false, draws), shown(true, draws)
			assert.equal(#short, #long, `round {round}: how many`)
			for i, sprite in short do
				local same = long[i]
				assert.equal(sprite.look.object, same.look.object, `round {round}: {i}`)
				assert.equal(sprite.look.kind, same.look.kind, `round {round}: {i}`)
				if sprite.look.object ~= nil then
					flashed += 1
				end
				assert.equal({ sprite.flipX, sprite.flipY, sprite.level }, { same.flipX, same.flipY, same.level })
				for _, field in { "x", "y", "width", "height", "rotation", "r", "g", "b", "a" } do
					assert.near(sprite[field], same[field], 1e-4, `round {round}: {i}'s {field}`)
				end
			end
		end
		assert.truthy(flashed > 50, `{flashed} white ones`)
		assert.truthy(asked > 100)
		cleanup()
	end,

	["a region that is cut elsewhere in each frame, as a payload conveyor's top is, makes no more of anything"] = function()
		local list = drawn.setup()
		local kept: { [string]: any }, made = {}, 0
		local whites = {
			get = function(_self: any, name: string, u: number, v: number, u2: number, v2: number): any?
				local key = `{name} {u} {v} {u2} {v2}`
				if kept[key] == nil then
					made += 1
					kept[key] = { Size = { X = 8, Y = 8 }, part = { u, v, u2, v2 } }
				end
				return kept[key]
			end,
		}
		local backend = newBackend()
		local sprites = SpriteFrame.new(backend, { whites = whites } :: any)
		local whole = Core.atlas:find("plain")
		local region = TextureRegion.new()
		-- What of the whole image a sprite shows.
		local function part(sprite: any): { number }
			local look = sprite.look
			local own = if look.object ~= nil then look.object.part else { 0, 0, 1, 1 }
			local shows = if sprite.u ~= nil
				then { sprite.u, sprite.v, sprite.u2, sprite.v2 }
				else { look.u, look.v, look.u2, look.v2 }
			local wide, tall = own[3] - own[1], own[4] - own[2]
			return {
				own[1] + shows[1] * wide,
				own[2] + shows[2] * tall,
				own[1] + shows[3] * wide,
				own[2] + shows[4] * tall,
			}
		end
		for now = 1, 500 do
			local at = now / 501
			frame(list, sprites, function()
				-- Two beside each other that are cut alike, and the rest of both. They glow all the while.
				Draw.mixcol(Color.new(1, 0.5, 0, 1), 0.5)
				for n = 0, 1 do
					region:set(whole.texture)
					region:set(0, 0, at, 1)
					Draw.rect(region, n * 30, 0, 10, 20)
					region:set(at, 0, 1, 1)
					Draw.rect(region, n * 30, 40, 10, 20)
				end
				Draw.mixcol()
			end)
			local shown = backend.visible()
			assert.equal(#shown, 8, `frame {now}`)
			local white = 0
			for _, sprite in shown do
				local shows, first = part(sprite), sprite.y < 20
				assert.near(shows[1], if first then 0 else at, 1e-5, `frame {now}`)
				assert.near(shows[3], if first then at else 1, 1e-5, `frame {now}`)
				assert.equal({ shows[2], shows[4], sprite.width, sprite.height }, { 0, 1, 10, 20 })
				white += if sprite.look.object ~= nil then 1 else 0
			end
			assert.equal(white, 4, `frame {now}`)
		end
		assert.truthy(#backend.sprites <= 200, `{#backend.sprites} sprites were made`)
		assert.truthy(#sprites.order <= 100, `{#sprites.order} pools are there`)
		assert.truthy(made <= 40, `{made} white images were made`)
		cleanup()
	end,

	["what an image doesn't show any more shows another before anything is made"] = function()
		for _, stiff in { false, true } do
			local list, sprites, backend = setup()
			-- A backend may refuse.
			backend.stiff = stiff
			local function show(name: string?, count: number, width: number, color: any)
				frame(list, sprites, function()
					Draw.color(color)
					for i = 1, count do
						Draw.rect(Core.atlas:find(name :: string), i * 8 - 500, 40, width, 10, i)
					end
					Draw.color()
				end)
			end
			show("plain", 100, 10, Color.new(1, 0, 0, 0.5))
			-- Those that were there in the last frame may be needed in the next.
			show("wide", 10, 30, Color.white)
			assert.equal(#backend.sprites, 110)
			assert.equal(#backend.visible(), 10)
			show("wide", 90, 30, Color.white)
			assert.equal(#backend.sprites, if stiff then 190 else 110)
			show("half", 6, 24, Color.white)
			show("plain", 8, 10, Color.white)
			show("wide", 98, 30, Color.white)
			-- An image keeps some of its own.
			show("plain", 8, 10, Color.white)
			for _, name in { "wide", "plain", "half" } do
				local width = if name == "wide" then 30 elseif name == "half" then 24 else 10
				show(name, 40, width, Color.white)
				local seen = backend.visible()
				assert.equal(#seen, 40)
				table.sort(seen, function(one: any, other: any): boolean
					return one.x < other.x
				end)
				for i, sprite in seen do
					assert.equal(sprite.look.image, name)
					assert.equal({ sprite.width, sprite.height, sprite.x, sprite.y }, { width, 10, i * 8 - 500, 40 })
					assert.equal({ sprite.r, sprite.g, sprite.b, sprite.a }, { 1, 1, 1, 1 })
					assert.near(sprite.rotation, i, 1e-4)
				end
			end
			cleanup()
		end
	end,

	["while parts wait that nobody wants back, an image keeps those it doesn't show"] = function()
		local list, sprites, backend = setup()
		local waiting = true
		function backend.waits(_self: any): boolean
			return waiting
		end
		local function show(name: string, count: number)
			frame(list, sprites, function()
				for i = 1, count do
					Draw.rect(Core.atlas:find(name), i * 8 - 500, 40, 10, 10)
				end
			end)
		end
		show("plain", 100)
		show("wide", 0)
		show("wide", 40)
		assert.equal(#backend.sprites, 140)
		waiting = false
		show("half", 40)
		assert.equal(#backend.sprites, 140)
		assert.equal(#backend.visible(), 40)
		cleanup()
	end,

	["a sprite of nearly the mix color, as a mech's leg that steps, needs no second one"] = function()
		local list = drawn.setup()
		-- A leg's two grays: Pal.darkMetal, which it turns toward, and a darker one. And one that is a little too far from it.
		local ranges = { plain = { 86, 86, 104, 110, 112, 128 }, wide = { 80, 86, 104, 110, 112, 128 } }
		local asked, there = 0, false
		local whites = {
			get = function(_self: any, name: string): (any?, any?)
				asked += 1
				for own, range in ranges do
					if there and name == Core.atlas:find(own).texture.name then
						return { name = own, Size = { X = 8, Y = 8 } }, range
					end
				end
				return nil
			end,
		}
		local leg = Color.valueOf("6e7080")
		for _, long in { false, true } do
			local backend = newBackend()
			local sprites = SpriteFrame.new(backend, { whites = whites } :: any)
			local function shown(name: string, own: any, toward: any, strength: number): { any }
				frame(list, sprites, function()
					if long then
						list:call({ name = "scissor", x = 0, y = 0, width = 2000, height = 2000 })
					end
					Draw.color(own)
					Draw.mixcol(toward, strength)
					Draw.rect(name, 0, 0, 8, 8, 30)
					Draw.reset()
				end)
				return backend.visible()
			end
			there = false
			-- Its image isn't there yet: a tint alone.
			assert.equal(#shown("plain", Color.white, leg, 0.5), 1)
			assert.truthy(shown("plain", Color.white, leg, 0.5)[1].r < 0.9)
			there = true
			shown("plain", Color.white, leg, 0.5)
			local before = asked
			-- As it is, at each strength. Also faint, and to the full, so that a step has nothing that comes and goes.
			for _, strength in { 0.02, 0.05, 0.1, 0.11, 0.3, 0.64, 0.99, 1 } do
				local sprite = shown("plain", Color.white, leg, strength)
				assert.equal(#sprite, 1, `{strength}`)
				assert.equal(sprite[1].look.object, nil, `{strength}`)
				for _, field in { "r", "g", "b", "a" } do
					assert.near(sprite[1][field], 1, 1e-6, `{field} at {strength}`)
				end
			end
			-- And its white image isn't asked for again.
			assert.equal(asked, before)
			-- A hit turns it white, and in dark water it is further from its color.
			assert.equal(#shown("plain", Color.white, Color.white, 0.5), 2)
			assert.equal(#shown("plain", Color.valueOf("909090"), leg, 0.5), 2)
			assert.equal(#shown("plain", Color.white, leg, 0.5), 1)
			-- Another, one of whose pixels is 30 of 255 from it.
			assert.equal(#shown("wide", Color.white, leg, 0.5), 2)
			assert.equal(#shown("wide", Color.white, leg, 0.5), 2)
			sprites:destroy()
		end
		cleanup()
	end,

	["a region without a texture shows as the error sprite"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			Draw.rect(TextureRegion.new(), 0, 0, 8, 8)
		end)
		local shown = backend.visible()
		assert.equal(#shown, 1)
		assert.equal(shown[1].look.image, "error")
		cleanup()
	end,

	["a part of a texture is a look of its own, and a region that runs backwards is mirrored"] = function()
		local list, sprites, backend = setup()
		local texture = Core.atlas:find("wide").texture
		local shown: { any } = {}
		-- Each region's coordinates, and the look and flips it should have.
		local cases = {
			{ { 0.25, 0.5, 0.75, 1 }, { 0.25, 0.5, 0.75, 1 }, false, false },
			{ { 0.75, 0.5, 0.25, 1 }, { 0.25, 0.5, 0.75, 1 }, true, false },
			{ { 0.25, 1, 0.75, 0.5 }, { 0.25, 0.5, 0.75, 1 }, false, true },
			{ { 0, 0, 0.5, 1 }, { 0, 0, 0.5, 1 }, false, false },
			{ { 0.5, 0, 1, 1 }, { 0.5, 0, 1, 1 }, false, false },
			{ { 0, 0.5, 1, 1 }, { 0, 0.5, 1, 1 }, false, false },
			{ { 0, 0, 1, 0.5 }, { 0, 0, 1, 0.5 }, false, false },
			{ { 1, 1, 0, 0 }, { 0, 0, 1, 1 }, true, true },
		}
		local function draw()
			for i, case in cases do
				Draw.rect(TextureRegion.new(texture, table.unpack(case[1] :: any)), i * 30, 0, 16, 8)
			end
			-- As quads: the same looks.
			for i, case in cases do
				local r = TextureRegion.new(texture, table.unpack(case[1] :: any))
				Fill.quad(r, i * 30, 50, i * 30, 40, i * 30 + 10, 40, i * 30 + 10, 50)
			end
		end
		frame(list, sprites, draw)
		for _, sprite in backend.visible() do
			local row = if sprite.y > 20 then 1 else 0
			shown[row * #cases + sprite.x // 30] = sprite
		end
		for i, case in cases do
			for row = 0, 1 do
				local sprite, label = shown[row * #cases + i], `case {i} row {row}`
				local look = sprite.look
				assert.equal(look.kind, "image", label)
				assert.equal(look.image, "wide", label)
				assert.equal(
					table.concat({ look.u, look.v, look.u2, look.v2 }, " "),
					table.concat(case[2] :: any, " "),
					label
				)
				assert.equal(sprite.flipX, case[3], `{label} flipX`)
				assert.equal(sprite.flipY, case[4], `{label} flipY`)
			end
		end
		-- Every one finds its own sprite again.
		backend.calls = {}
		frame(list, sprites, draw)
		assert.equal(next(backend.calls), nil)
		cleanup()
	end,

	["a sprite at the edge of the view shows while any turn of it could"] = function()
		local list, sprites, backend = setup()
		-- Half the diagonal of an 8 by 8 square is 5.657, and of a 24 by 10 one is 13.
		local function count(x: number, y: number, width: number, height: number, quad: boolean): number
			list:begin()
			Draw.reset()
			if quad then
				Fill.quad(
					x - width / 2,
					y - height / 2,
					x - width / 2,
					y + height / 2,
					x + width / 2,
					y + height / 2,
					x + width / 2,
					y - height / 2
				)
			else
				Draw.rect("plain", x, y, width, height)
			end
			list:finish()
			sprites:show(list, -100, -50, 200, 80)
			return #backend.visible()
		end
		for _, quad in { false, true } do
			for _, box in { { 8, 8, 5.657 }, { 24, 10, 13 } } do
				local w, h, reach = box[1], box[2], box[3]
				for _, case in { { -100, 0, -1, 0 }, { 200, 0, 1, 0 }, { 0, -50, 0, -1 }, { 0, 80, 0, 1 } } do
					local near, far = reach - 0.02, reach + 0.02
					local label = `{quad} {w} {case[3]} {case[4]}`
					assert.equal(count(case[1] + case[3] * near, case[2] + case[4] * near, w, h, quad), 1, label)
					assert.equal(count(case[1] + case[3] * far, case[2] + case[4] * far, w, h, quad), 0, label)
				end
			end
		end
		cleanup()
	end,

	["each thing about a sprite is sent when it alone changes"] = function()
		local list, sprites, backend = setup()
		local now = { x = 0, y = 0, width = 10, height = 6, turn = 20, alpha = 1, red = 1 }
		local function draw()
			Draw.color(now.red, 1, 1, now.alpha)
			Draw.rect("plain", now.x, now.y, now.width, now.height, now.turn)
		end
		frame(list, sprites, draw)
		local sent =
			{ x = "move", y = "move", turn = "move", width = "size", height = "size", alpha = "color", red = "color" }
		for _, name in { "x", "y", "turn", "width", "height", "alpha", "red" } do
			local values: any = now
			values[name] *= 0.5
			if values[name] == 0 then
				values[name] = 3
			end
			backend.calls = {}
			frame(list, sprites, draw)
			local calls = {}
			for call in backend.calls do
				if call ~= "moved" then
					table.insert(calls, call)
				end
			end
			assert.equal(table.concat(calls, " "), sent[name], name)
		end
		local sprite = backend.visible()[1]
		assert.near(sprite.width, 5, 1e-3)
		assert.near(sprite.height, 3, 1e-3)
		assert.near(sprite.x, 3, 1e-3)
		assert.near(sprite.y, 3, 1e-3)
		assert.near(sprite.rotation, 10, 1e-3)
		cleanup()
	end,

	["a quad's color is the average of its corners', each by its alpha"] = function()
		local list, sprites, backend = setup()
		local rand = Rand.new(8)
		for n = 1, 40 do
			local bits, want, sum = {}, { 0, 0, 0 }, 0
			for i = 1, 4 do
				local c = { rand:random(0, 1), rand:random(0, 1), rand:random(0, 1) }
				-- Some corners like the first, and some clear.
				local a = if n % 4 == i then 0 else rand:random(0.2, 1)
				if n % 5 == 0 and i > 1 and i ~= n % 3 + 2 then
					bits[i] = bits[1]
					continue
				end
				bits[i] = Color.new(c[1], c[2], c[3], a):toFloatBits()
			end
			for i = 1, 4 do
				local r, g, b, a = list.components(Num.floatToRawIntBits(bits[i]) % 4294967296)
				for k, value in { r, g, b } do
					want[k] += value / 255 * a / 255
				end
				sum += a / 255
			end
			-- A rectangle, then a kite.
			frame(list, sprites, function()
				Fill.quad(0, 0, bits[1], 0, 10, bits[2], 10, 10, bits[3], 10, 0, bits[4])
				Fill.quad(50, 0, bits[1], 45, 20, bits[2], 50, 25, bits[3], 55, 20, bits[4])
			end)
			local seen = backend.visible()
			assert.truthy(#seen >= 3)
			for _, sprite in seen do
				assert.near(sprite.a, sum / 4, 0.002, `{n} alpha`)
				for k, name in { "r", "g", "b" } do
					assert.near(sprite[name], want[k] / sum, 0.004, `{n} {name}`)
				end
			end
		end
		cleanup()
	end,

	["triangles share a level over all of their quad, and what is beside it stays low"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			Fill.rect(-32, 40, 4, 4)
			Fill.rect(32, 40, 4, 4)
			Fill.rect(60, 40, 4, 4)
			-- A kite whose box runs from -32 to 32 and from 16 to 64.
			Fill.quad(0, 16, -32, 46, 0, 64, 32, 46)
			Fill.rect(-20, 20, 4, 4)
			Fill.rect(0, 12, 4, 4)
			Fill.rect(0, 68, 4, 4)
			Fill.rect(60, 40, 4, 4)
		end)
		local levels = {}
		for _, sprite in backend.visible() do
			if sprite.look.kind == "triangle" then
				levels[#levels + 1] = sprite.level
			end
		end
		assert.truthy(#levels >= 2)
		for _, level in levels do
			assert.equal(level, 2)
		end
		local function levelsAt(x: number, y: number): string
			local out = {}
			for _, sprite in backend.visible() do
				if sprite.look.kind == "rect" and math.abs(sprite.x - x) < 0.1 and math.abs(sprite.y - y) < 0.1 then
					table.insert(out, sprite.level)
				end
			end
			table.sort(out)
			return table.concat(out, " ")
		end
		-- The one at 32 starts at 30, under the kite.
		assert.equal(levelsAt(-32, 40), "1")
		assert.equal(levelsAt(32, 40), "1")
		assert.equal(levelsAt(-20, 20), "3")
		assert.equal(levelsAt(60, 40), "1 2")
		assert.equal(levelsAt(0, 12), "1")
		assert.equal(levelsAt(0, 68), "1")
		cleanup()
	end,

	["a nearly right quad is a rectangle, by its size, and over 1,024 cells is over everything"] = function()
		-- One corner off by 0.4: nothing on a side of 1,000, and a lot on one of 10.
		assert.truthy(Shapes.rect(0, 0, 0, 500, 1000, 500.4, 1000, 0) ~= nil)
		assert.truthy(Shapes.rect(0, 0, 0, 1000, 500, 1000.4, 500, 0) ~= nil)
		assert.equal(Shapes.rect(0, 0, 0, 10, 10, 10.4, 10, 0), nil)
		assert.equal(Shapes.rect(0, 0, 0, 500, 1000, 502, 1000, 0), nil)
		-- Sheared by a twentieth of a percent, and by half of one.
		assert.truthy(Shapes.rect(0, 0, 0.05, 100, 100.05, 100, 100, 0) ~= nil)
		assert.equal(Shapes.rect(0, 0, 0.5, 100, 100.5, 100, 100, 0), nil)

		local levels = Levels.new()
		assert.equal(levels:place(128, 128, 256, 256, 0), 1)
		assert.equal(levels:place(-500, 0, 8, 8, 0), 1)
		assert.equal(levels:place(132, 128, 264, 256, 0), 2)
		assert.equal(levels:place(-500, 0, 8, 8, 0), 3)
		levels:clear()
		-- Anywhere on the map, and 32 cells either way.
		assert.equal(levels:place(1128, 2128, 256, 248, 0), 1)
		assert.equal(levels:place(-1000, -2000, 256, 256, 0), 1)
		assert.equal(levels:place(-500, 0, 8, 8, 0), 1)
		-- One that starts over: what is over everything keeps its level from frame to frame.
		levels = Levels.new()
		assert.equal(levels:place(128, 132, 256, 264, 0), 1)
		assert.equal(levels:place(-500, 0, 8, 8, 0), 2)
	end,

	["a scissor cuts sprites, in pixels"] = function()
		local list, sprites, backend = setup()
		function backend.setCut(_self: any, sprite: any, left: number, bottom: number, right: number, top: number)
			sprite.cut = { left, bottom, right, top }
		end
		local region = Core.atlas:find("wide")
		list:begin()
		Draw.reset()
		-- Two pixels to a unit, from the list's (-10, -20): the box from (0, 0) to (20, 10).
		list:call({ name = "scissor", x = 20, y = 40, width = 40, height = 20 })
		Fill.rect(0, 5, 10, 4) -- half of it
		Fill.rect(10, 5, 2, 2) -- inside
		Fill.rect(-6, 5, 10, 4) -- left of it
		Draw.rect(region, 18, 8, 8, 8)
		Draw.rect(region, 30, 5, 8, 8)
		Draw.rect(region, 19, 5, 8, 8, 45) -- turned, with its middle inside
		Draw.rect(region, 21, 5, 8, 8, 45)
		Fill.tri(1, 1, 5, 1, 5, 3)
		Fill.tri(-5, 1, -1, 1, -1, 3) -- left of it
		list:call({ name = "scissor" })
		Fill.rect(-6, 5, 10, 4)
		list:finish()
		sprites:show(list, -10, -20, 100, 100, 2)

		local shown, triangles = {}, 0
		for _, s in backend.visible() do
			local cut = if s.cut ~= nil then table.concat(s.cut, " ") else ""
			if s.look.kind == "triangle" then
				triangles += 1
				assert.truthy(s.x > 0)
			else
				table.insert(shown, `{s.look.kind} {s.x} {s.y} {s.width} {s.height} {s.rotation} {cut}`)
			end
		end
		table.sort(shown)
		local want = {
			"image 18 8 8 8 0 0 0 0.25 0.25",
			"image 19 5 8 8 45 ",
			"rect -6 5 10 4 0 ",
			"rect 10 5 2 2 0 ",
			"rect 2.5 5 5 4 0 ",
		}
		assert.equal(table.concat(shown, "\n"), table.concat(want, "\n"))
		assert.truthy(triangles > 0)

		-- The next frame has no scissor of this one's, and takes the cut back.
		frame(list, sprites, function()
			Draw.rect(region, 18, 8, 8, 8)
		end)
		assert.equal(table.concat(backend.visible()[1].cut, " "), "0 0 0 0")
		cleanup()
	end,

	["a scissor cuts a turned line by its length"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			-- The box from (0, 0) to (20, 10).
			list:call({ name = "scissor", x = 1000, y = 1000, width = 20, height = 10 })
			Lines.stroke(1)
			Lines.line(-5, 0, 15, 20) -- through the left side, at (0, 5), and the top, at (5, 10)
			Lines.line(12, 5, 16, 8) -- inside
			Lines.line(2, 40, 2.001, -40) -- through the top and the bottom, its middle outside or not
			Lines.line(2, 41, 2.001, 4)
			Lines.line(-20, 0, 0, 20) -- past a corner
			Lines.line(30, 40, 30.001, -40) -- beside it
		end)
		local shown = {}
		for _, s in backend.visible() do
			local angle = math.rad(s.rotation)
			local dx, dy = math.cos(angle) * s.width / 2, math.sin(angle) * s.width / 2
			local ends =
				{ `{math.round(s.x - dx)},{math.round(s.y - dy)}`, `{math.round(s.x + dx)},{math.round(s.y + dy)}` }
			table.sort(ends)
			assert.near(s.height, 1, 1e-3)
			table.insert(shown, table.concat(ends, " "))
		end
		table.sort(shown)
		assert.equal(shown, { "0,5 5,10", "12,5 16,8", "2,0 2,10", "2,10 2,4" })
		cleanup()
	end,

	["a scissor cuts a rectangle that's turned by a quarter"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			list:call({ name = "scissor", x = 1000, y = 1000, width = 20, height = 10 })
			Fill.quad(4, 4, 4, 30, 16, 30, 16, 4)
			Fill.quad(16, -30, 4, -30, 4, 2, 16, 2)
		end)
		local shown = {}
		for _, s in backend.visible() do
			local over = math.round(s.rotation / 90) % 2 == 1
			local width, height = if over then s.height else s.width, if over then s.width else s.height
			table.insert(shown, `{s.look.kind} {s.x} {s.y} {width} {height}`)
		end
		table.sort(shown)
		assert.equal(shown, { "rect 10 1 12 2", "rect 10 7 12 6" })
		cleanup()
	end,

	["a line's segment between two bends is a rectangle and its ends"] = function()
		local list, sprites, backend = setup()
		frame(list, sprites, function()
			-- Upright, 4 thick and 100 long on one side, less on the other.
			Fill.quad(0, 0, 0, 100, 4, 97, 4, 5)
			Fill.quad(50, 0, 90, 0, 93, 2, 48, 2)
		end)
		local kinds, area = {}, 0
		for _, s in backend.visible() do
			kinds[s.look.kind] = (kinds[s.look.kind] or 0) + 1
			area += s.width * s.height / (if s.look.kind == "rect" then 1 else 2)
		end
		assert.equal(kinds.rect, 2)
		assert.near(area, (100 + 92) / 2 * 4 + (40 + 45) / 2 * 2, 1e-3)
		cleanup()
	end,

	["a ring that is still a dot is one circle, and any other keeps its sides"] = function()
		local list, sprites, backend = setup()
		local circle = TextureRegion.new(Texture.new("circle", 64, 64))
		local known = SpriteFrame.new(backend, {
			circle = function(): any
				return circle
			end,
		})
		-- What a ring shows: how many images and other parts, and the last image.
		local function ring(on: any, radius: number, stroke: number, alpha: number): (number, number, any)
			frame(list, on, function()
				Draw.color(1, 0, 0, alpha)
				Lines.stroke(stroke)
				Lines.circle(30, 40, radius)
				Lines.line(0, 0, 0, 10, false)
			end)
			local images, others, last = 0, 0, nil :: any
			for _, sprite in backend.visible() do
				if sprite.look.kind == "image" then
					images, last = images + 1, sprite
				else
					others += 1
				end
			end
			on:hide()
			return images, others, last
		end
		-- The line after it shows in each.
		for _, radius in { 0, 0.2, 0.7 } do
			local images, others, dot = ring(known, radius, 1.5, 1)
			assert.equal({ images, others }, { 1, 1 }, `radius {radius}`)
			assert.near(dot.x, 30, 1e-4)
			assert.near(dot.y, 40, 1e-4)
			-- Its line's outer edge, between the polygon's corners and its sides.
			assert.near(dot.width, 2 * (radius + 0.75), 0.05 * (radius + 0.75))
			assert.equal(dot.width, dot.height)
			assert.equal({ dot.r, dot.g, dot.b }, { 1, 0, 0 })
		end
		-- One with a hole, one that is a little clear, and one where no circle is known.
		assert.equal({ ring(known, 3, 1.5, 1) }, { 0, 13 } :: { any })
		for _, case in { { known, 0.2, 0.5 }, { sprites, 0.2, 1 } } :: { any } do
			local images, others = ring(case[1], case[2], 1.5, case[3])
			assert.equal(images, 0)
			assert.truthy(others > 12, `{others}`)
		end
		-- Two of them, and sides that don't go all of the way around.
		frame(list, known, function()
			Lines.stroke(2)
			Lines.circle(0, 0, 0.1)
			Lines.circle(9, 0, 0.1)
		end)
		assert.equal(#backend.visible(), 2)
		frame(list, known, function()
			Lines.stroke(2)
			Lines.poly(0, 0, 12, 0.1, 0, 300)
		end)
		assert.truthy(#backend.visible() > 12)
		cleanup()
	end,

	["a scissor cuts a shape that isn't a rectangle"] = function()
		local list, sprites, backend = setup()
		local function area(draw: () -> ()): number
			frame(list, sprites, function()
				list:call({ name = "scissor", x = 1000, y = 1000, width = 20, height = 10 })
				draw()
			end)
			local sum = 0
			for _, s in backend.visible() do
				assert.equal(s.look.kind, "triangle")
				assert.truthy(
					s.x >= 0 and s.x <= 20 and s.y >= 0 and s.y <= 10,
					`{s.x} {s.y} {s.width} {s.height} {s.rotation}`
				)
				sum += s.width * s.height / 2
			end
			return sum
		end
		assert.near(
			area(function()
				Fill.tri(2, 2, 8, 2, 5, 6)
			end),
			12,
			1e-3
		)
		-- Of a triangle from (0, -10) and (20, -10) to (10, 10), what is above the bottom.
		assert.near(
			area(function()
				Fill.tri(0, -10, 20, -10, 10, 10)
			end),
			50,
			1e-3
		)
		-- One that holds the whole box, and one whose middle is inside only of its bounds.
		assert.near(
			area(function()
				Fill.tri(-100, -50, 120, -50, 10, 200)
			end),
			200,
			1e-3
		)
		assert.near(
			area(function()
				Fill.tri(-20, 2, -20, 30, 18, 30)
			end),
			0,
			1e-3
		)
		cleanup()
	end,

	["a stencil's mask doesn't show, and cuts what follows to its box"] = function()
		local list, sprites, backend = setup()
		local function boxes(draw: () -> ()): string
			frame(list, sprites, draw)
			local out = {}
			for _, s in backend.visible() do
				table.insert(out, `{s.x} {s.y} {s.width} {s.height}`)
			end
			table.sort(out)
			return table.concat(out, ", ")
		end
		local function masked()
			Draw.beginStencil()
			Fill.rect(10, 10, 10, 4)
			Fill.tri(12, 0, 20, 5, 12, 10)
			-- Turned a quarter: from 2 to 4 across, and 5 to 15 up.
			Draw.rect(Core.atlas:find("wide"), 3, 10, 10, 2, 90)
			Draw.beginStenciled()
			Fill.rect(0, 0, 60, 60)
			Draw.endStencil()
		end
		-- The mask is from (2, 0) to (20, 15).
		assert.equal(
			boxes(function()
				Fill.rect(50, 50, 1, 1)
				masked()
				Fill.rect(40, 40, 2, 2)
			end),
			"11 7.5 18 15, 40 40 2 2, 50 50 1 1"
		)
		-- A scissor cuts it too, and is there again afterwards.
		assert.equal(
			boxes(function()
				list:call({ name = "scissor", x = 1006, y = 1003, width = 10, height = 8 })
				masked()
				Fill.rect(5, 5, 60, 60)
				list:call({ name = "scissor" })
				Fill.rect(40, 40, 2, 2)
			end),
			boxes(function()
				list:call({ name = "scissor", x = 1006, y = 1003, width = 10, height = 8 })
				Fill.rect(11, 7.5, 18, 15)
				Fill.rect(5, 5, 60, 60)
				list:call({ name = "scissor" })
				Fill.rect(40, 40, 2, 2)
			end)
		)
		assert.equal(#backend.visible(), 3)
		-- One that is moved, by a transform.
		assert.equal(
			boxes(function()
				Draw.trans(Mat.new():setToTranslation(5, 1))
				Draw.beginStencil()
				Fill.rect(10, 10, 4, 4)
				Draw.beginStenciled()
				Draw.trans()
				Fill.rect(0, 0, 60, 60)
				Draw.endStencil()
			end),
			"15 11 4 4"
		)
		cleanup()
	end,

	["a viewport is where a projection's box goes"] = function()
		local list, sprites, backend = setup()
		list:begin()
		Draw.reset()
		Gl.viewport(20, 40, 100, 50)
		Draw.proj(0, 0, 10, 10)
		Fill.rect(5, 5, 2, 2)
		Gl.viewport(0, 0, 200, 200)
		Draw.proj(0, 0, 100, 100)
		Fill.rect(50, 50, 10, 10)
		list:finish()
		-- Two pixels to a unit.
		sprites:show(list, 0, 0, 100, 100, 2)
		local out = {}
		for _, s in backend.visible() do
			table.insert(out, string.format("%.3f %.3f %.3f %.3f", s.x, s.y, s.width, s.height))
		end
		table.sort(out)
		assert.equal(out, { "35.000 32.500 10.000 5.000", "50.000 50.000 10.000 10.000" })
		cleanup()
	end,

	["without a cut, what a scissor's edge crosses shows whole or not at all"] = function()
		local list, sprites, backend = setup()
		local region = Core.atlas:find("wide")
		frame(list, sprites, function()
			list:call({ name = "scissor", x = 1000, y = 1000, width = 20, height = 20 })
			Draw.rect(region, 19, 5, 8, 8)
			Draw.rect(region, 21, 5, 8, 8)
		end)
		local shown = backend.visible()
		assert.equal(#shown, 1)
		assert.equal(shown[1].x, 19)
		cleanup()
	end,

	["a transform moves, turns and scales what follows it"] = function()
		local list, sprites, backend = setup()
		local region = Core.atlas:find("wide")
		local steps = 0
		sprites.onStep = function()
			steps += 1
		end
		local function one(draw: () -> ()): any
			frame(list, sprites, draw)
			local shown = backend.visible()
			assert.equal(#shown, 1)
			return shown[1]
		end
		local function is(s: any, x: number, y: number, width: number, height: number, rotation: number)
			assert.near(s.x, x, 1e-3)
			assert.near(s.y, y, 1e-3)
			assert.near(s.width, width, 1e-3)
			assert.near(s.height, height, 1e-3)
			assert.near(s.rotation, rotation, 1e-3)
		end
		local mat = Mat.new():translate(100, 50):rotate(90):scale(2, 2)
		is(
			one(function()
				Draw.trans(mat)
				Draw.rect(region, 10, 1, 4, 6)
				Draw.trans()
			end),
			98,
			70,
			8,
			12,
			90
		)
		is(
			one(function()
				Draw.trans(mat)
				Fill.quad(8, -2, 8, 4, 12, 4, 12, -2)
				Draw.trans()
			end),
			98,
			70,
			8,
			12,
			90
		)
		-- A mirror flips it.
		local flipped = one(function()
			Draw.trans(Mat.new():scale(1, -3))
			Draw.rect(region, 10, 1, 4, 6)
			Draw.trans()
		end)
		is(flipped, 10, -3, 4, 18, 0)
		assert.equal(flipped.flipX, false)
		assert.equal(flipped.flipY, true)
		-- It ends with its frame, and with the plain one.
		is(
			one(function()
				Draw.trans(mat)
				Draw.trans(Mat.new())
				Draw.rect(region, 10, 1, 4, 6)
				Draw.trans(mat)
			end),
			10,
			1,
			4,
			6,
			0
		)
		is(
			one(function()
				Draw.rect(region, 10, 1, 4, 6)
			end),
			10,
			1,
			4,
			6,
			0
		)
		assert.equal(steps, 0)
		cleanup()
	end,

	["a font's page shows characters and images"] = function()
		local list = drawn.setup()
		local backend = newBackend()
		local region = Core.atlas:find("wide")
		local page, other = { font = { file = "a" } }, { font = { file = "b" } }
		local sprites = SpriteFrame.new(backend, {
			find = function(texture: any, u: number): (number?, any)
				if texture ~= page and texture ~= other then
					return nil, nil
				elseif u == 0.75 then
					return nil, region
				end
				return u * 128, nil
			end,
		})
		local letter = TextureRegion.new()
		local function draw(texture: any, u: number, x: number)
			letter.texture = texture
			letter.u, letter.u2, letter.v, letter.v2 = u, u + 0.01, 0, 0.5
			Draw.rect(letter, x, 0, 5, 9)
		end
		frame(list, sprites, function()
			draw(page, 0.5, 0) -- @
			draw(page, 0.25, 10) -- a space, which nobody sees
			draw(other, 0.5, 20)
			draw(page, 0.5, 30)
			draw(page, 0.75, 40)
		end)
		local shown = backend.visible()
		assert.equal(#shown, 4)
		assert.equal(shown[1].look.kind, "glyph")
		assert.equal(shown[1].look.code, 64)
		assert.equal(shown[1].look.font.file, "a")
		assert.equal(shown[2].look.font.file, "b")
		assert.equal(shown[3].look, shown[1].look)
		assert.equal(shown[4].look.kind, "image")
		assert.equal(shown[4].look.image, "wide")
		assert.equal(shown[4].look.u2, region.u2)
		cleanup()
	end,

	["a sprite shows in its look's skin, also in a list that is kept, and a letter in its name style"] = function()
		local list = drawn.setup()
		local backend = newBackend()
		local page = { font = { file = "a" } }
		local gold: any = { name = "wide@gold" }
		local sprites = SpriteFrame.new(backend, {
			find = function(texture: any): (number?, any)
				return if texture == page then 64 else nil, nil
			end,
			skinned = function(texture: any, skin: string): any?
				return if texture.name == "wide" and skin == "gold" then gold else nil
			end,
			nameColor = function(nameStyle: string): number?
				return if nameStyle == "royal" then 0xff8040 else nil
			end,
		})
		local red = Color.new(1, 0, 0, 0.5):toFloatBits()
		local function quad(texture: any, x: number)
			-- stylua: ignore
			Core.batch:drawVertices(texture, {
				x, 20, red, 0.75, 0.6, 0,
				x, 28, red, 0.75, 0.5, 0,
				x + 8, 28, red, 0.8, 0.5, 0,
				x + 8, 20, red, 0.8, 0.6, 0,
			}, 0, 24)
		end
		local function all()
			for i, look in
				{ false, { skin = "gold", nameStyle = "royal" }, { skin = "none", nameStyle = "none" } } :: { any }
			do
				DrawList.who = look or nil
				Draw.rect(Core.atlas:find("wide"), i * 40, 0)
				Draw.rect(Core.atlas:find("plain"), i * 40, 50)
				quad(page, i * 40)
				quad(Core.atlas:find("half").texture, i * 40)
			end
			DrawList.who = nil
		end
		local function check()
			local images, letters = {}, {}
			for _, sprite in backend.visible() do
				if sprite.look.kind == "glyph" then
					table.insert(letters, { sprite.r, sprite.g, sprite.b })
					assert.near(sprite.a, 0.5, 0.01)
				else
					table.insert(images, sprite.look.image)
					if sprite.look.image == "half" then
						-- Colored, but no letter.
						assert.equal({ sprite.r, sprite.g, sprite.b }, { 1, 0, 0 })
					end
				end
			end
			table.sort(images)
			assert.equal(images, { "half", "half", "half", "plain", "plain", "plain", "wide", "wide", "wide@gold" })
			table.sort(letters, function(a: any, b: any)
				return a[3] < b[3]
			end)
			assert.equal(#letters, 3)
			assert.equal(letters[1], letters[2])
			assert.near(letters[3][1] * 255, 0x40, 0.6)
			assert.near(letters[3][2] * 255, 0x80, 0.6)
			assert.near(letters[3][3] * 255, 0xff, 0.6)
		end
		frame(list, sprites, all)
		check()
		-- What nobody has a look in after it shows as it is.
		frame(list, sprites, function()
			Draw.rect(Core.atlas:find("wide"), 40, 0)
		end)
		assert.equal(backend.visible()[1].look.image, "wide")
		assert.equal(#backend.visible(), 1)
		-- One that repeats has the skin's image repeat.
		local whole, texture = Core.atlas:find("wide"), Core.atlas:find("wide").texture
		local wrap = texture.uWrap
		texture.uWrap, gold.uWrap = { name = "repeat" }, { name = "repeat" } :: any
		frame(list, sprites, function()
			DrawList.who = { skin = "gold" }
			local twice = TextureRegion.new(whole)
			twice.u2 = 2
			Draw.rect(twice, 40, 0)
			DrawList.who = nil
		end)
		texture.uWrap, gold.uWrap = wrap, nil
		assert.equal(#backend.visible(), 1)
		assert.equal(backend.visible()[1].look.image, "wide@gold")
		assert.truthy(backend.visible()[1].look.repeats)
		-- As the blocks that are drawn once and kept.
		local cache = list:newList()
		Core.batch = cache
		all()
		cache:finish()
		Core.batch = list
		frame(list, sprites, function()
			list:call({ name = "list", list = cache })
		end)
		check()
		cleanup()
	end,

	["an image on a font's page, its clear edges cut off, shows in a text"] = function()
		local list = drawn.setup()
		local backend = newBackend()
		local region = Core.atlas:find("half")
		local page = { font = { file = "a" } }
		local sprites = SpriteFrame.new(backend, {
			find = function(texture: any): (number?, any)
				return nil, if texture == page then region else nil
			end,
			cropped = function(): (number, number, number, number)
				return region.u, region.v, region.u2, region.v2
			end,
		})
		-- As a font's cache draws: the corners, each with its color and where it is on the page.
		local white = Color.white:toFloatBits()
		frame(list, sprites, function()
			Core.batch:drawVertices(page, {
				-- stylua: ignore start
				10, 20, white, 0.75, 0.6, 0,
				10, 28, white, 0.75, 0.5, 0,
				18, 28, white, 0.8, 0.5, 0,
				18, 20, white, 0.8, 0.6, 0,
				-- stylua: ignore end
			}, 0, 24)
		end)
		local shown = backend.visible()
		assert.equal(#shown, 1)
		local look = shown[1].look
		assert.equal({ look.kind, look.image }, { "image", region.texture.name })
		assert.equal({ look.u, look.v, look.u2, look.v2 }, { region.u, region.v, region.u2, region.v2 })
		assert.equal({ shown[1].x, shown[1].y, shown[1].width, shown[1].height }, { 14, 24, 8, 8 })
		assert.equal({ shown[1].flipX, shown[1].flipY }, { false, false })
		cleanup()
	end,

	["in a frame without a list, what an entity drew goes where it went, and nothing else moves"] = function()
		local list, sprites, backend = setup()
		local one: any, two: any = { x = 10, y = 20 }, { x = -40, y = 0 }
		list:setSort(true)
		frame(list, sprites, function()
			Draw.z(1)
			Fill.rect(0, 0, 4, 4)
			list:own(one)
			Fill.rect(one.x, one.y, 8, 6)
			-- Over what the second draws, and in a runnable, a triangle.
			Draw.z(3)
			Fill.rect(one.x + 3, one.y - 1, 2, 2)
			Draw.draw(2, function()
				Fill.tri(one.x, one.y, one.x + 6, one.y, one.x, one.y + 6)
			end)
			list:own(two)
			Draw.z(2)
			Fill.rect(two.x, two.y, 5, 5)
			list:own(nil)
			Fill.rect(50, 50, 7, 7)
		end)
		local function places(): { [number]: { number } }
			local out = {}
			for i, sprite in backend.sprites do
				out[i] = { sprite.x, sprite.y, sprite.level, sprite.rotation, sprite.width }
			end
			return out
		end
		local before = places()
		-- The triangle is two.
		assert.equal(#before, 7)
		local function gone(dx: number, dy: number, moved: number)
			local calls = backend.calls.moved
			sprites:glide()
			assert.equal(backend.calls.moved - calls, moved)
			local after, own = places(), 0
			for i, was in before do
				-- What the first drew is near it.
				local near = math.abs(was[1] - 10) < 8 and math.abs(was[2] - 20) < 8
				own += if near then 1 else 0
				local x, y = if near then dx else 0, if near then dy else 0
				assert.equal(after[i], { was[1] + x, was[2] + y, was[3], was[4], was[5] })
			end
			assert.equal(own, 4)
		end
		gone(0, 0, 0)
		one.x, one.y = 12, 21
		gone(2, 1, 4)
		gone(2, 1, 0)
		one.x = 13
		gone(3, 1, 4)
		-- One that is nowhere stays.
		two.x = 0 / 0
		gone(3, 1, 0)
		-- The next frame draws them where they are, and tells only what is news.
		two.x = -40
		local calls = backend.calls.moved
		frame(list, sprites, function()
			list:own(one)
			Draw.z(1)
			Fill.rect(one.x, one.y, 8, 6)
			list:own(nil)
		end)
		assert.equal(#backend.visible(), 1)
		assert.equal({ backend.visible()[1].x, backend.visible()[1].y }, { 13, 21 })
		assert.truthy(backend.calls.moved - calls <= 1)
		-- What isn't in the last frame isn't moved.
		one.x = 20
		calls = backend.calls.moved
		sprites:glide()
		assert.equal(backend.calls.moved - calls, 1)
		cleanup()
	end,

	["beyond some number of units half of them glide in each frame, by turns, and all else and the player's own unit in every one"] = function()
		local list, sprites, backend = setup()
		local units: { any } = {}
		for i = 1, 20 do
			units[i] = { id = i, x = i * 20, y = 0, mounts = {} }
		end
		local own, bullet = units[7], { id = 100, x = 0, y = 90 }
		local function draw()
			for _, thing in { table.unpack(units), bullet } :: any do
				list:own(thing)
				Fill.rect(thing.x, thing.y, 8, 6)
			end
			for i = 2, 20 do
				list:own(units[i])
				Fill.rect(units[i].x, units[i].y, 8, 6)
			end
			list:own(bullet)
			Fill.rect(bullet.x, bullet.y, 8, 6)
			list:own(nil)
		end
		frame(list, sprites, draw)
		local function go(): number
			for _, unit in units do
				unit.x += 1
			end
			bullet.x += 4
			local calls = backend.calls.moved
			sprites:glide(nil, nil, own)
			return backend.calls.moved - calls
		end
		sprites.turns = 1
		local all = sprites.ownedCount
		assert.equal(go(), all)
		sprites.turns = 2
		for n = 1, 6 do
			local moved = go()
			assert.truthy(moved <= all * 0.65 and moved >= all * 0.45, `frame {n}: {moved} of {all}`)
			for i = 1, sprites.ownedCount do
				local thing, sprite = sprites.entities[sprites.ownedBy[i]], sprites.ownedSlots[i].sprite
				local late = thing.x - sprite.x
				if thing == own or thing == bullet then
					assert.equal(late, 0)
				else
					assert.truthy(late == 0 or late == 1, `{late} late`)
				end
			end
		end
		cleanup()
	end,

	["what lies a little outside the view is shown if it is asked for"] = function()
		local list, sprites, backend = setup()
		local function draw()
			Fill.rect(-108, 0, 4, 4)
			Fill.rect(0, 0, 4, 4)
			Fill.rect(120, 0, 4, 4)
		end
		local function count(beside: number?): number
			list:begin()
			Draw.reset()
			draw()
			list:finish()
			sprites:show(list, -100, -100, 100, 100, 1, beside)
			return #backend.visible()
		end
		assert.equal({ count(nil), count(10), count(30), count(0) }, { 1, 2, 3, 1 })
		cleanup()
	end,

	["a nine patch is one sprite where the backend slices, and nine where one can't show it"] = function()
		local list, sprites, backend = setup()
		local texture = Texture.new(40, 20)
		texture.name = "button"
		-- The corners are 6 and 8 wide, and 3 (above) and 5 high. The image has a pixel around them that isn't shown.
		local patch = NinePatch.new(TextureRegion.newInt(texture, 1, 1, 38, 18), 6, 8, 3, 5)
		local function draw(x: number, y: number, width: number, height: number, scale: number?, turn: number?)
			frame(list, sprites, function()
				Draw.color(1, 0.5, 0, 0.5)
				if scale ~= nil then
					patch:draw(x, y, 0, 0, width / scale, height / scale, scale, scale, turn or 0)
				else
					patch:draw(x, y, width, height)
				end
			end, 500)
			return backend.visible()
		end
		-- A backend that doesn't say that it slices gets the pieces, as before.
		assert.equal(#draw(10, 20, 100, 60), 9)
		sprites:destroy()
		backend.slices = true
		function backend.setCut() end
		sprites = SpriteFrame.new(backend)

		for _, scale in { 1, 2.5 } do
			local seen = draw(10, 20, 100, 60, scale)
			assert.equal(#seen, 1)
			local one = seen[1]
			assert.equal({ one.x, one.y, one.width, one.height, one.rotation }, { 60, 50, 100, 60, 0 })
			assert.equal(one.look.image, "button")
			for i, value in { one.look.u, one.look.v, one.look.u2, one.look.v2 } do
				assert.near(value, ({ 1 / 40, 1 / 20, 39 / 40, 19 / 20 })[i], 1e-6)
			end
			-- Where the middle begins, from the left, the top, the right and the bottom.
			for i, value in one.look.slice do
				assert.near(value, ({ 6 / 40, 3 / 20, 8 / 40, 5 / 20 })[i], 1e-6)
			end
			assert.near(one.u, 40 * scale, 1e-3)
			assert.near(one.a, 0.5, 0.01)
			assert.near(one.g, 0.5, 0.01)
		end

		-- Too small for its corners, turned, and one that a scissor cuts.
		assert.truthy(#draw(10, 20, 12, 60) > 1)
		assert.equal(#draw(10, 20, 100, 60, 1, 30), 9)
		local function cut(x: number, width: number): number
			frame(list, sprites, function()
				list:call({ name = "scissor", x = x, y = 0, width = width, height = 1000 })
				patch:draw(10, 20, 100, 60)
				list:call({ name = "scissor" })
			end, 500)
			return #backend.visible()
		end
		-- To its left edge and beyond, through its middle, and beside it.
		assert.equal({ cut(500, 200), cut(500, 50), cut(700, 100) }, { 1, 6, 0 })

		-- Nine quads that are others aren't one: in any place, of any part, of another color.
		local function changed(at: number, by: number): number
			frame(list, sprites, function()
				local vertices = table.create(9 * 24, 0)
				patch:draw(10, 20, 100, 60)
				list:begin()
				for i, value in patch.vertices do
					vertices[i] = value
				end
				vertices[at] += by
				Draw.vert(texture, vertices, 0, 9 * 24)
			end, 500)
			return #backend.visible()
		end
		assert.equal(changed(1, 0), 1)
		-- The fifth's right side, the last's top, and the image of the second.
		assert.truthy(changed(4 * 24 + 13, 3) > 1)
		assert.truthy(changed(8 * 24 + 8, 3) > 1)
		assert.truthy(changed(24 + 4, 0.1) > 1)
		cleanup()
	end,
}
