--!strict
-- Rodustry: original file (GPL-3.0).
-- The renderer's pure half (roblox/client/render): quads as shapes, the levels that keep the drawing order, and
-- SpriteFrame, which draws real draw lists through a backend that notes what it is told.

local assert = require("../assert")
local drawn = require("../drawn")
local Core = require("../../src/core/arc/Core")
local Color = require("../../src/core/arc/graphics/Color")
local Draw = require("../../src/core/arc/graphics/g2d/Draw")
local Fill = require("../../src/core/arc/graphics/g2d/Fill")
local Levels = require("../../roblox/client/render/Levels")
local Lines = require("../../src/core/arc/graphics/g2d/Lines")
local Rand = require("../../src/core/arc/math/Rand")
local Shapes = require("../../roblox/client/render/Shapes")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")

-- A backend that keeps each sprite's state and counts the calls.
local function newBackend(): any
	local backend: any = { sprites = {}, calls = {} }
	local function count(name: string)
		backend.calls[name] = (backend.calls[name] or 0) + 1
	end
	function backend.create(_self: any, look: any): any
		count("create")
		local sprite = { look = look, shown = false, alive = true, flipX = false, flipY = false }
		table.insert(backend.sprites, sprite)
		return sprite
	end
	function backend.setSize(_self: any, sprite: any, width: number, height: number)
		count("size")
		sprite.width, sprite.height = width, height
	end
	function backend.setFlip(_self: any, sprite: any, x: boolean, y: boolean)
		count("flip")
		sprite.flipX, sprite.flipY = x, y
	end
	function backend.setColor(_self: any, sprite: any, r: number, g: number, b: number, a: number)
		count("color")
		sprite.r, sprite.g, sprite.b, sprite.a = r, g, b, a
	end
	function backend.move(_self: any, sprites: { any }, placements: { number }, n: number)
		count("move")
		backend.calls.moved = (backend.calls.moved or 0) + n
		for i = 1, n do
			local s, at = sprites[i], (i - 1) * 4
			s.shown = true
			s.x, s.y, s.level, s.rotation = table.unpack(placements, at + 1, at + 4)
		end
	end
	function backend.hide(_self: any, sprite: any)
		count("hide")
		sprite.shown = false
	end
	function backend.destroy(_self: any, sprite: any)
		count("destroy")
		assert.truthy(sprite.alive, "destroyed twice")
		sprite.alive, sprite.shown = false, false
	end
	function backend.visible(): { any }
		local out = {}
		for _, sprite in backend.sprites do
			if sprite.shown then
				table.insert(out, sprite)
			end
		end
		return out
	end
	return backend
end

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
			Lines.line(0 / 0, 0, 10, 0)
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
}
