--!strict
-- Rodustry: original file (GPL-3.0).
-- Chunks of buildings that become an image once they have stood for a while (roblox/client/render/Plates, Standing.cede): the sprites go, the
-- picture stays the same in every frame, and whatever changes is seen in that same frame. What paints them here only notes what it is given.
local assert = require("../assert")
local drawn = require("../drawn")
local host = require("./host")
local keep = require("../keep")
local newBackend = require("./backend")
local pixels = require("./pixels")
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../src/view/DrawList")
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any

-- What the camera sees, to each side of where it is.
local HALF = 60
-- How long a frame of these is, in seconds: ten are three seconds and more.
local STEP = 0.35

type Square = { x: number, y: number, size: number, shade: number, turn: number? }

local function draws(squares: { Square })
	for _, one in squares do
		Draw.color(one.shade, one.shade, one.shade)
		if one.turn ~= nil then
			Draw.rect("white", one.x, one.y, one.size, one.size, one.turn)
		else
			Fill.rect(one.x, one.y, one.size, one.size)
		end
	end
	Draw.color()
end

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

-- So many in rows of ten, 10 apart, each of its own shade.
local function rows(count: number): { Square }
	local out = {}
	for i = 0, count - 1 do
		table.insert(out, { x = i // 10 * 10 - 40, y = i % 10 * 10 - 45, size = 8, shade = (i + 1) / 255 })
	end
	return out
end

local function setup(plated: boolean, limit: number?): any
	local world = host.new()
	world.services.AssetService = pixels.service()
	local list = drawn.setup()
	local self: any = { backend = newBackend(), images = {}, bakes = 0, clock = 0, sharp = 0 }
	local baker: any = {}
	function baker.bake(_self: any, key: any, lists: { any }, _pause: any, sharp: number): (boolean, boolean)
		self.bakes += 1
		self.sharp = sharp
		if self.full then
			return false, false
		end
		local image: any = { level = 0, sprites = {}, sharp = sharp }
		local from = lists[1]
		for i = 0, from.count - 1 do
			local x, y, width, height, rotation = from:rect(i)
			local red = from.components(from:color(i))
			table.insert(
				image.sprites,
				{ x = x, y = y, width = width, height = height, rotation = rotation, r = red / 255 }
			)
		end
		if self.slow then
			self.slow = coroutine.running()
			coroutine.yield()
		end
		self.images[key] = image
		return true, self.lost == true
	end
	function baker.place(_self: any, key: any, level: number)
		if self.images[key] ~= nil then
			self.images[key].level = level
		end
	end
	function baker.drop(_self: any, key: any)
		self.images[key] = nil
	end
	local Plates = world.load("roblox/client/render/Plates")
	self.plates = Plates.new(baker, {
		limit = limit or 8,
		now = function(): number
			return self.clock
		end,
	})
	self.sprites = world.load("roblox/client/render/SpriteFrame").new(self.backend, {
		ahead = 6,
		waiting = 60,
		plates = if plated then self.plates else nil,
	})
	function self.frame(x: number, y: number, draw: () -> (), pixelsToUnit: number?)
		Core.batch = list
		list:begin()
		Draw.reset()
		self.backend.calls = {}
		draw()
		list:finish()
		self.sprites:show(list, x - HALF, y - HALF, x + HALF, y + HALF)
		self.plates:finish(pixelsToUnit or 4, true)
		self.clock += STEP
	end
	-- What there is to see, by its place, size and shade, each with its level: that of an image, and in it by its order.
	function self.seen(x: number, y: number): { any }
		local out, known = {}, {}
		local function add(sprite: any, level: number)
			if
				math.abs(sprite.x - x) < HALF + sprite.width / 2
				and math.abs(sprite.y - y) < HALF + sprite.height / 2
			then
				local name = string.format("%.2f %.2f %.1f %.4f", sprite.x, sprite.y, sprite.width, sprite.r)
				if known[name] == nil then
					known[name] = true
					table.insert(out, { name = name, level = level, sprite = sprite })
				end
			end
		end
		for _, sprite in self.backend.visible() do
			add(sprite, sprite.level)
		end
		for _, image in self.images do
			if image.level > -1000 then
				for n, sprite in image.sprites do
					add(sprite, image.level + n / 10000)
				end
			end
		end
		table.sort(out, function(a, b)
			return a.name < b.name
		end)
		return out
	end
	function self.shown(): number
		local count = 0
		for _, image in self.images do
			count += if image.level > -1000 then 1 else 0
		end
		return count
	end
	return self
end

local function names(seen: { any }): { string }
	local out = {}
	for n, one in seen do
		out[n] = one.name
	end
	return out
end

local function touch(a: any, b: any): boolean
	return math.abs(a.x - b.x) < (a.width + b.width) / 2 - 0.01
		and math.abs(a.y - b.y) < (a.height + b.height) / 2 - 0.01
end

-- Shows one chunk for so many frames.
local function stand(set: any, step: any, frames: number, pixelsToUnit: number?)
	for _ = 1, frames do
		set.frame(0, 0, function()
			Core.batch:call(step)
		end, pixelsToUnit)
	end
end

return keep({ Core }, {
	["a chunk that has stood for some seconds is one image, and no sprite"] = function()
		local set = setup(true)
		local step = chunk("a", rows(40))
		stand(set, step, 8)
		assert.equal({ #set.backend.visible(), set.bakes }, { 40, 0 }, "not yet")
		stand(set, step, 5)
		assert.equal({ #set.backend.visible(), set.bakes, set.shown() }, { 40, 1, 1 }, "both, while the image loads")
		stand(set, step, 12)
		assert.equal({ #set.backend.visible(), set.bakes, set.shown() }, { 0, 1, 1 })
		stand(set, step, 5)
		assert.equal(set.backend.calls, {}, "and nothing is told of it")
		-- The chunk isn't there any more, though the camera is.
		set.frame(0, 0, function() end)
		assert.equal({ #set.backend.visible(), set.shown() }, { 0, 0 })
		stand(set, step, 1)
		assert.equal({ #set.backend.visible(), set.shown() }, { 0, 1 }, "it is there again")
		set.sprites:destroy()
		assert.equal(next(set.images), nil)
	end,

	["one that goes or looks otherwise is seen to in that frame, and the chunk is an image again later"] = function()
		for _, change in { "goes", "changes" } do
			local set = setup(true)
			local squares = rows(40)
			stand(set, chunk("a", squares), 25)
			assert.equal({ #set.backend.visible(), set.shown() }, { 0, 1 })
			if change == "goes" then
				table.remove(squares, 7)
			else
				squares[7].shade = 200 / 255
			end
			local step = chunk("a", squares)
			stand(set, step, 1)
			assert.equal({ #set.backend.visible(), set.shown() }, { #squares, 0 }, change)
			stand(set, step, 25)
			assert.equal({ #set.backend.visible(), set.shown(), set.bakes }, { 0, 1, 2 }, change)
			set.sprites:destroy()
		end
	end,

	["one that is new stands over the image, unless it lies under what that shows"] = function()
		local set = setup(true)
		local squares = rows(40)
		stand(set, chunk("a", squares), 25)
		table.insert(squares, 1, { x = 30, y = 30, size = 8, shade = 0.9 })
		stand(set, chunk("a", squares), 1)
		assert.equal({ #set.backend.visible(), set.shown() }, { 1, 1 })
		-- Over one of the image's.
		table.insert(squares, { x = squares[2].x, y = squares[2].y, size = 4, shade = 0.8 })
		stand(set, chunk("a", squares), 1)
		assert.equal({ #set.backend.visible(), set.shown() }, { 2, 1 })
		-- Two more sprites are too few for another image.
		stand(set, chunk("a", squares), 25)
		assert.equal({ #set.backend.visible(), set.bakes }, { 2, 1 })
		-- Under one.
		table.insert(squares, 1, { x = squares[5].x, y = squares[5].y, size = 10, shade = 0.7 })
		stand(set, chunk("a", squares), 1)
		assert.equal({ #set.backend.visible(), set.shown() }, { 43, 0 })
		set.sprites:destroy()
	end,

	["what an image can't show stays a sprite, and so does what lies over it"] = function()
		local set = setup(true)
		local squares = rows(40)
		table.insert(squares, { x = 40, y = 30, size = 8, shade = 0.9, turn = 30 })
		table.insert(squares, { x = 42, y = 30, size = 4, shade = 0.8 })
		table.insert(squares, { x = 50, y = 50, size = 8, shade = 0.7, turn = 90 })
		stand(set, chunk("a", squares), 25)
		local shades = {}
		for _, sprite in set.backend.visible() do
			table.insert(shades, math.round(sprite.r * 10))
		end
		table.sort(shades)
		assert.equal(shades, { 8, 9 })
		set.sprites:destroy()
		-- What sticks out of 240 units.
		set = setup(true)
		squares = rows(40)
		table.insert(squares, { x = 230, y = 0, size = 8, shade = 0.9 })
		stand(set, chunk("a", squares), 25)
		assert.equal(set.shown(), 1)
		assert.equal(#set.backend.visible(), 1 + 20, "it, and the first two rows, which are as far to the left")
		set.sprites:destroy()
	end,

	["one that changes all the time, has little in it or can't be read is never an image"] = function()
		local set = setup(true)
		local squares = rows(40)
		for n = 1, 60 do
			squares[1].shade = n / 255
			stand(set, chunk("a", squares), 5)
			assert.equal({ #set.backend.visible(), set.bakes }, { 40, 0 })
		end
		stand(set, chunk("b", rows(11)), 30)
		assert.equal(set.bakes, 0)
		set.lost = true
		stand(set, chunk("c", rows(40)), 60)
		assert.equal({ #set.backend.visible(), set.bakes, set.shown() }, { 40, 1, 0 })
		set.sprites:destroy()
		-- Without memory it is tried again now and then.
		set = setup(true)
		set.full = true
		stand(set, chunk("a", rows(40)), 60)
		assert.truthy(set.bakes >= 2 and set.bakes <= 5, tostring(set.bakes))
		set.sprites:destroy()
	end,

	["what changes while its image is made or loads never shows the old one"] = function()
		local set = setup(true)
		local squares = rows(40)
		set.slow = true
		local step = chunk("a", squares)
		stand(set, step, 12)
		assert.equal(set.bakes, 1)
		table.remove(squares, 3)
		stand(set, chunk("a", squares), 1)
		local thread = set.slow
		set.slow = nil
		coroutine.resume(thread)
		assert.equal(next(set.images), nil)
		assert.equal(#set.backend.visible(), 39)
		step = chunk("a", squares)
		stand(set, step, 12)
		assert.equal({ set.bakes, set.shown() }, { 2, 1 })
		table.remove(squares, 3)
		stand(set, chunk("a", squares), 1)
		assert.equal({ set.shown(), #set.backend.visible() }, { 0, 38 }, "while it loads")
		set.sprites:destroy()
	end,

	["images are as sharp as the screen has use for, and no more than the limit"] = function()
		local set = setup(true, 1)
		local steps = {}
		for n = 1, 4 do
			steps[n] = chunk(`c{n}`, rows(40))
		end
		local function show(count: number, pixelsToUnit: number, frames: number)
			for _ = 1, frames do
				set.frame(0, 0, function()
					for n = 1, count do
						Core.batch:call(steps[n])
					end
				end, pixelsToUnit)
			end
		end
		local function sharps(): { number }
			local out = {}
			for _, image in set.images do
				table.insert(out, image.sharp)
			end
			table.sort(out)
			return out
		end
		show(1, 1, 40)
		assert.equal(sharps(), { 4 }, "there is room for it")
		show(4, 1, 120)
		assert.equal(sharps(), { 2, 2, 2, 2 }, "from afar, and what was sharper made room")
		assert.near(set.plates.weight, 1, 1e-9)
		show(1, 4, 60)
		assert.equal(sharps(), { 4 }, "nearer again, and those that aren't seen made room")
		assert.near(set.plates.weight, 1, 1e-9)
		show(4, 4, 120)
		assert.equal(sharps(), { 4 }, "there is no room for others that are as sharp as they have to be")
		set.plates:forget(0, 0)
		assert.equal({ sharps(), set.plates.weight }, { {}, 0 } :: any)
		show(4, 4, 1)
		assert.equal(#set.backend.visible(), 160)
		set.sprites:destroy()
	end,

	["a flight over chunks that change sees in each frame what it would without images"] = function()
		local rand = Rand.new(5)
		local shade = 0
		local function some(x: number, y: number, count: number): { Square }
			local out = {}
			for _ = 1, count do
				shade = (shade + 1) % 251
				table.insert(out, {
					x = x + rand:random(-45, 45),
					y = y + rand:random(-45, 45),
					size = rand:random(2, 14),
					shade = shade / 255,
				})
			end
			return out
		end
		local with, without = setup(true, 6), setup(false)
		local contents, steps = {}, {}
		for cx = -2, 2 do
			for cy = -2, 2 do
				local spot = `{cx} {cy}`
				contents[spot] = some(cx * 100, cy * 100, 30)
				steps[spot] = chunk(spot, contents[spot])
			end
		end
		local x, y, toX, toY = 0, 0, 0, 0
		local fewer, most, images = 0, 0, 0
		for round = 1, 500 do
			if round % 50 == 1 then
				toX, toY = rand:random(-200, 200), rand:random(-200, 200)
			end
			x += math.clamp(toX - x, -9, 9)
			y += math.clamp(toY - y, -9, 9)
			local calls = {}
			for cx = -2, 2 do
				for cy = -2, 2 do
					local spot = `{cx} {cy}`
					local all = contents[spot]
					if rand:chance(0.02) then
						if rand:chance(0.5) and #all > 5 then
							table.remove(all, rand:random(1, #all) // 1)
						else
							table.insert(all, rand:random(1, #all) // 1, some(cx * 100, cy * 100, 1)[1])
						end
						steps[spot] = chunk(spot, all)
					end
					if math.abs(cx * 100 - x) < 115 and math.abs(cy * 100 - y) < 115 then
						table.insert(calls, steps[spot])
					end
				end
			end
			local over = some(x, y, 6)
			local shown = {}
			for n, set in { with, without } do
				set.frame(x, y, function()
					for _, call in calls do
						Core.batch:call(call)
					end
					draws(over)
				end)
				shown[n] = set.seen(x, y)
			end
			assert.equal(names(shown[1]), names(shown[2]), `frame {round}`)
			for a, first in shown[2] do
				for b = a + 1, #shown[2] do
					local second = shown[2][b]
					if touch(first.sprite, second.sprite) and first.level ~= second.level then
						assert.equal(
							shown[1][a].level < shown[1][b].level,
							first.level < second.level,
							`frame {round}: {first.name} and {second.name}`
						)
					end
				end
			end
			fewer += #with.backend.visible()
			most += #without.backend.visible()
			images += with.shown()
		end
		assert.truthy(images > 500, `{images} images in 500 frames`)
		assert.truthy(fewer < most * 0.6, `{fewer} sprites of {most}`)
		for _, set in { with, without } do
			set.plates:forget(x, y)
			set.sprites:destroy()
			for _, sprite in set.backend.sprites do
				assert.equal(sprite.alive, false)
			end
		end
		assert.equal(next(with.images), nil)
		assert.near(with.plates.weight, 0, 1e-9)
	end,

	["an image has what its sprites show: mirrored, turned and colored ones, and plain rectangles"] = function()
		local world = host.new()
		local service = pixels.service()
		world.services.AssetService = service
		local FloorBaker = world.load("roblox/client/render/FloorBaker")
		local Assets = world.load("roblox/client/render/Assets")
		local assets = Assets.new()
		local asked = {}
		local source = service:CreateEditableImage({ Size = { X = 32, Y = 32 } })
		local sources: any = {}
		function sources.get(_self: any, name: string, u: number, v: number, u2: number, v2: number): any
			table.insert(asked, `{name} {u} {v} {u2} {v2}`)
			return source
		end
		function sources.tinted(
			_self: any,
			name: string,
			u: number,
			v: number,
			u2: number,
			v2: number,
			r: number,
			g: number,
			b: number,
			a: number
		): any
			table.insert(asked, `{name} {u} {v} {u2} {v2} in {r} {g} {b} {a}`)
			return source
		end
		local made: any
		local bake = {}
		function bake.bake(_self: any, _key: any, lists: { any }, _pause: any, sharp: number): (boolean, boolean)
			made = service:CreateEditableImage({ Size = { X = 960, Y = 960 } })
			FloorBaker.paint(made, lists, 0, 240, sharp, assets, sources)
			return false, false
		end
		local plates = world.load("roblox/client/render/Plates").new(bake, {
			limit = 8,
			now = function(): number
				return 0
			end,
		})
		local standing = world.load("roblox/client/render/Standing").new(newBackend())
		standing:lay(0, 0, 0, function(): number
			local wall = { kind = "image", image = "wall", u = 0, v = 0, u2 = 1, v2 = 1 }
			local plain = { kind = "rect", u = 0, v = 0, u2 = 1, v2 = 1 }
			standing:say(wall, 8, 8, 1, 90, 8, 8, true, false, 0xffffff, 1)
			standing:say(wall, 16, 8, 1, 0, 8, 8, false, true, 0x0000ff, 0.5)
			standing:say(plain, 100, 60, 2, 90, 4, 8, false, false, 0x00ff00, 1)
			for n = 1, 12 do
				standing:say(wall, 8 * n, 100, 1, 0, 8, 8, false, false, 0xffffff, 1)
			end
			return 2
		end)
		plates.now = function(): number
			return plates.frame * 4
		end
		for _ = 1, 4 do
			plates:see(standing)
			plates:finish(4, true)
		end
		assert.equal({ asked[1], asked[2] }, { "wall 1 0 0 1", "wall 0 1 1 0 in 255 0 0 128" })
		assert.equal(made.drawn[2][4], -90)
		local rectangle = made.drawn[4]
		assert.equal(rectangle[1], "rectangle")
		-- From 96 to 104 and 58 to 62 of the world.
		assert.equal({ rectangle[2].X, rectangle[2].Y, rectangle[3].X, rectangle[3].Y }, { 384, 712, 32, 16 })
		assert.equal({ pixels.at(made, 400, 720) }, { 0, 255, 0, 255 })
	end,
})
