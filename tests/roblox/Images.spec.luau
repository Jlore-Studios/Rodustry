--!strict
-- Rodustry: original file (GPL-3.0).
-- The images made as the game runs (roblox/client/render/Images): what a buffer's steps leave in one, pixel by pixel.
-- pixels.luau has the images.
local assert = require("../assert")
local drawn = require("../drawn")
local host = require("./host")
local keep = require("../keep")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local FrameBuffer = require("../../src/core/arc/graphics/gl/FrameBuffer")
local Lines = require("../../src/core/arc/graphics/g2d/Lines") :: any
local Mat = require("../../src/core/arc/math/Mat") :: any
local Pixmap = require("../../src/core/arc/graphics/Pixmap") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion") :: any

type Setup = {
	images: any,
	service: any,
	world: any,
	masks: { [any]: any },
	-- Draws a frame, and gives it to the images. Returns what begin() said of each buffer.
	frame: (draw: () -> ()) -> { string },
}

local function setup(): Setup
	local world = host.new()
	local service = pixels.service()
	world.services.AssetService = service
	local list = drawn.setup()
	local masks = {}
	local images = world.load("roblox/client/render/Images").new(function(buffer: any): any
		return masks[buffer]
	end, function(): (number, number)
		return 200, 100
	end)
	return {
		images = images,
		service = service,
		world = world,
		masks = masks,
		frame = function(draw: () -> ()): { string }
			list:begin()
			Draw.reset()
			draw()
			list:finish()
			images:next()
			local said: { string } = {}
			local mode, projection = "", nil
			for i = 0, list.count - 1 do
				local source = list:source(i)
				local call = list:kind(i) == list.CALL
				if call and source.name == "bufferBegin" then
					mode = images:begin(source.buffer, source.clear, projection)
					table.insert(said, mode)
				elseif call and source.name == "bufferEnd" then
					if mode == "draw" then
						images:finish(source.buffer)
					end
					mode = ""
				else
					if list:kind(i) == list.PROJECTION then
						projection = source.val
					end
					if mode == "draw" then
						images:draw(list, i)
					end
				end
			end
			return said
		end,
	}
end

-- A mask's alphas, a character to a pixel: "." for 0, "#" for 255, and any other as a digit of ten.
local function picture(image: any): { string }
	local rows = {}
	for y = 0, image.Size.Y - 1 do
		local row = {}
		for x = 0, image.Size.X - 1 do
			local r, g, b, alpha = pixels.at(image, x, y)
			assert.truthy(r == alpha and g == alpha and b == alpha, "a mask's bytes are its alpha")
			row[x + 1] = if alpha == 0 then "." elseif alpha == 255 then "#" else tostring(alpha // 26)
		end
		rows[y + 1] = table.concat(row)
	end
	return rows
end

local function gray(value: number)
	Draw.color(value, value, value, 1)
end

local tests = {
	["a mask is dark where it is drawn black, a pixel to a unit, and starts at the bottom left"] = function()
		local set = setup()
		local buffer = FrameBuffer.new(6, 4)
		set.masks[buffer] = { black = true, every = 0 }
		assert.equal(
			set.frame(function()
				buffer:begin(Color.white)
				Draw.proj(0, 0, 6, 4)
				gray(0)
				Fill.crect(0, 0, 1, 1)
				Fill.crect(1, 0, 1, 1)
				gray(0.5)
				Fill.crect(3, 1, 2, 2)
				buffer:end_()
			end),
			{ "draw" }
		)
		local image, map, black = set.images:find(buffer:getTexture())
		assert.equal({ map, black }, { true, true })
		assert.equal(picture(image), { "......", "...44.", "...44.", "##...." })
		assert.equal(image.writes, 1)
		-- What isn't cleared stays, and only the rows that change are written.
		image.written = 0
		set.frame(function()
			buffer:begin()
			Draw.proj(0, 0, 6, 4)
			gray(1)
			Fill.crect(3, 2, 1, 1)
			gray(0)
			Fill.crect(5, 2, 1, 1)
			buffer:end_()
		end)
		assert.equal(picture(image), { "......", "....4#", "...44.", "##...." })
		assert.equal(image.written, 6)
		-- A frame that draws nothing in it writes nothing.
		set.frame(function()
			buffer:begin()
			buffer:end_()
		end)
		assert.equal(image.writes, 2)
	end,

	["a projection, a transform and a scissor say where it goes"] = function()
		local set = setup()
		local buffer = FrameBuffer.new(8, 4)
		set.masks[buffer] = { black = true, every = 0 }
		set.frame(function()
			-- 8 by 4 pixels show 80 by 40 units from 100, 200. It is set before the buffer, as the fog's is.
			Draw.proj(100, 200, 80, 40)
			buffer:begin(Color.white)
			gray(0)
			Fill.crect(110, 200, 20, 10)
			Core.batch:call({ name = "scissor", x = 4, y = 1, width = 3, height = 2 })
			Fill.crect(100, 200, 80, 40)
			Core.batch:call({ name = "scissor" })
			Fill.crect(100, 230, 10, 10)
			buffer:end_()
		end)
		local image = set.images:find(buffer:getTexture())
		assert.equal(picture(image), { "#.......", "....###.", "....###.", ".##....." })
	end,

	["any shape without images fills the pixels whose middles are in it"] = function()
		local set = setup()
		local buffer = FrameBuffer.new(40, 30)
		set.masks[buffer] = { black = true, every = 0 }
		local corners = { 5, 4, 12, 24, 30, 27, 36, 8 }
		set.frame(function()
			Draw.proj(0, 0, 40, 30)
			buffer:begin(Color.white)
			gray(0)
			Fill.quad(table.unpack(corners))
			buffer:end_()
		end)
		local image = set.images:find(buffer:getTexture())
		local inside = 0
		for x = 0, 39 do
			for y = 0, 29 do
				-- To the right of all four sides, which run clockwise.
				local within = true
				for i = 1, 7, 2 do
					local x1, y1 = corners[i], corners[i + 1]
					local x2, y2 = corners[(i + 1) % 8 + 1], corners[(i + 2) % 8 + 1]
					within = within and (x2 - x1) * (y + 0.5 - y1) - (y2 - y1) * (x + 0.5 - x1) <= 0
				end
				inside += if within then 1 else 0
				assert.equal(select(4, pixels.at(image, x, 29 - y)), if within then 255 else 0, `{x}, {y}`)
			end
		end
		assert.truthy(inside > 400)
	end,

	["whatever is drawn, turned, moved and cut, a mask has it where the draw list does"] = function()
		local rand = Rand.new(23)
		for round = 1, 25 do
			local set = setup()
			local wide, high = 24, 16
			local buffer = FrameBuffer.new(wide, high)
			set.masks[buffer] = { black = true, every = 0 }
			-- What each pixel is to be: its color's red.
			local want = table.create(wide * high, 1)
			-- The shape drawn next, by its corners in order around it, in the units of the drawing.
			local moved: { number }? = nil
			local clip = { -math.huge, -math.huge, math.huge, math.huge }
			local function expect(value: number, corners: { number })
				if moved ~= nil then
					local m = moved
					for i = 1, 7, 2 do
						local x, y = corners[i], corners[i + 1]
						corners[i], corners[i + 1] = m[1] * x + m[4] * y + m[7], m[2] * x + m[5] * y + m[8]
					end
				end
				for x = 0, wide - 1 do
					for y = 0, high - 1 do
						-- Two units to a pixel.
						local px, py = x * 2 + 1, y * 2 + 1
						local left, right = true, true
						for i = 1, 7, 2 do
							local x1, y1 = corners[i], corners[i + 1]
							local x2, y2 = corners[(i + 1) % 8 + 1], corners[(i + 2) % 8 + 1]
							local side = (x2 - x1) * (py - y1) - (y2 - y1) * (px - x1)
							left, right = left and side > 0, right and side < 0
						end
						if (left or right) and x >= clip[1] and x < clip[3] and y >= clip[2] and y < clip[4] then
							want[y * wide + x + 1] = value
						end
					end
				end
			end
			set.frame(function()
				Draw.proj(0, 0, wide * 2, high * 2)
				buffer:begin(Color.white)
				for _ = 1, 12 do
					local value = rand:random(0, 5.99) // 1 / 5
					gray(value)
					local x, y = rand:random(-4, wide * 2) // 1 + 0.25, rand:random(-4, high * 2) // 1 + 0.25
					local w, h = rand:random(2, 20) // 1, rand:random(2, 14) // 1
					local what = rand:random(0, 6.99) // 1
					if what == 0 then
						-- Rectangles in a row, some of one color, that touch or don't.
						for i = 0, 3 do
							local shade = if i < 2 then value else 1 - value
							gray(shade)
							local at, over = x + i * w, if i == 3 then 3 else 0
							Fill.crect(at, y + over, w, h)
							expect(shade, { at, y + over, at, y + h + over, at + w, y + h + over, at + w, y + over })
						end
					elseif what == 1 then
						for i = 0, 3 do
							Fill.crect(x, y - i * h, w, h)
							expect(value, { x, y - i * h, x, y - i * h + h, x + w, y - i * h + h, x + w, y - i * h })
						end
					elseif what == 2 then
						local turn = rand:random(0, 360)
						Fill.rect(x, y, w, h, turn)
						local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
						local corners = {}
						for _, c in { { -1, -1 }, { -1, 1 }, { 1, 1 }, { 1, -1 } } do
							local lx, ly = c[1] * w / 2, c[2] * h / 2
							table.insert(corners, x + lx * cos - ly * sin)
							table.insert(corners, y + lx * sin + ly * cos)
						end
						expect(value, corners)
					elseif what == 3 then
						local corners = { x, y, x - 3.33, y + h, x + w, y + h + 4.13, x + w + 2.71, y - 1.87 }
						Fill.quad(table.unpack(corners))
						expect(value, corners)
					elseif what == 4 then
						local mat = Mat.new()
						mat:translate(rand:random(-6, 6) // 1, rand:random(-6, 6) // 1)
						mat:rotate(rand:random(0, 3.99) // 1 * 90 + rand:random(0, 1.99) // 1 * 17.3)
						mat:scale(1.5, 0.5)
						moved = table.clone(mat.val)
						Core.batch:setTransform(mat)
					elseif what == 5 then
						clip = { rand:random(-5, 8) // 1, rand:random(-5, 6) // 1, 0, 0 }
						local cw, ch = rand:random(8, 40) // 1, rand:random(8, 30) // 1
						clip[3], clip[4] = clip[1] + cw, clip[2] + ch
						Core.batch:call({ name = "scissor", x = clip[1], y = clip[2], width = cw, height = ch })
					else
						-- An image, and what is clear: neither shows.
						Draw.rect("plain", x, y, 20, 20)
						Draw.color(0, 0, 0, 0)
						Fill.crect(x, y, w, h)
					end
				end
				Core.batch:setTransform(Mat.new())
				buffer:end_()
			end)
			local image = set.images:find(buffer:getTexture())
			for x = 0, wide - 1 do
				for y = 0, high - 1 do
					local got = select(4, pixels.at(image, x, high - 1 - y))
					local value = 255 - want[y * wide + x + 1] * 255
					if math.abs(got - value) > 1 then
						error(`round {round}: the pixel at {x}, {y} is {got}, not {value}`)
					end
				end
			end
		end
	end,

	["a mask that starts over each time is drawn now and then"] = function()
		local set = setup()
		local buffer = FrameBuffer.new(4, 4)
		set.masks[buffer] = { black = false, every = 3 }
		local said = {}
		for _ = 1, 7 do
			table.insert(
				said,
				set.frame(function()
					buffer:begin(Color.black)
					buffer:end_()
				end)[1]
			)
		end
		assert.equal(said, { "draw", "skip", "skip", "draw", "skip", "skip", "draw" })
		-- One that goes on from what was there can't be left out.
		assert.equal(
			set.frame(function()
				buffer:begin()
				buffer:end_()
			end),
			{ "draw" }
		)
	end,

	["a buffer as large as the screen is the screen, and one too large for an image is nothing"] = function()
		local set = setup()
		local screen, large = FrameBuffer.new(200, 100), FrameBuffer.new(1025, 4)
		local function both()
			screen:begin()
			screen:end_()
			large:begin()
			large:end_()
		end
		assert.equal(set.frame(both), { "screen", "skip" })
		assert.equal(set.frame(both), { "screen", "skip" })
		assert.equal(set.service.made, 0)
		assert.equal(#set.world.warnings, 1, "it says so once")
	end,

	["any other buffer has its shapes drawn, in color, and no images"] = function()
		local set = setup()
		local buffer = FrameBuffer.new(20, 10)
		set.frame(function()
			Draw.proj(0, 0, 20, 10)
			buffer:begin()
			Draw.color(1, 1, 1, 1)
			Fill.crect(0, 0, 20, 10)
			Core.batch:call({ name = "clear", clear = Color.new(0, 0, 1, 1) })
			Draw.color(1, 0, 0, 1)
			Fill.crect(2, 1, 4, 3)
			Draw.color(0, 1, 0, 0.5)
			Fill.crect(4, 1, 4, 3)
			Draw.color(1, 1, 0, 1)
			Fill.tri(10, 0, 14, 0, 12, 8)
			Draw.rect("plain", 16, 5, 4, 4)
			buffer:end_()
		end)
		local image, map = set.images:find(buffer:getTexture())
		assert.equal(map, false)
		assert.equal({ pixels.at(image, 0, 0) }, { 0, 0, 255, 255 })
		assert.equal({ pixels.at(image, 2, 8) }, { 255, 0, 0, 255 })
		assert.equal({ pixels.at(image, 2, 9) }, { 0, 0, 255, 255 })
		local r, g, b = pixels.at(image, 5, 7)
		assert.truthy(math.abs(r - 127) <= 2 and math.abs(g - 127) <= 2 and b == 0, `{r} {g} {b}`)
		local triangles = {}
		for _, shape in image.drawn do
			assert.truthy(shape[1] ~= "image")
			if shape[1] == "triangle" then
				table.insert(triangles, shape)
			end
		end
		assert.equal(#triangles, 1, "corners that meet make one")
		for i, want in { { 10, 10 }, { 14, 10 }, { 12, 2 } } do
			assert.near(triangles[1][i + 1].X, want[1], 1e-3)
			assert.near(triangles[1][i + 1].Y, want[2], 1e-3)
		end
		assert.near(triangles[1][5].G, 1, 0.01)
		assert.near(triangles[1][6], 0, 0.01)
	end,

	["an image goes into a buffer with each corner where the draw list has it"] = function()
		local rand = Rand.new(3)
		local set = setup()
		local assets = require("../../roblox/client/render/Assets").new()
		assets:add({ plain = { image = "rbxassetid://1", width = 32, height = 32 } })
		set.images.sources = set.world.load("roblox/client/render/Sources").new(assets)
		-- A pixel of its own in each corner, from the top left by rows.
		local create = set.service.CreateEditableImageAsync
		set.service.CreateEditableImageAsync = function(self: any, content: any): any
			local image = create(self, content)
			for i, at in { 0, 31, 31 * 32, 32 * 32 - 1 } do
				buffer.writeu8(image.data, at * 4, i)
			end
			return image
		end
		local texture = Texture.new("plain", 32, 32)
		for case = 1, 40 do
			local target = FrameBuffer.new(64, 48)
			local region = TextureRegion.new(texture)
			region:flip(rand:chance(0.5), rand:chance(0.5))
			local list = set.frame(function()
				Draw.proj(0, 0, 64, 48)
				target:begin()
				if rand:chance(0.5) then
					local mat = Mat.new()
					mat:translate(rand:random(20), rand:random(20))
					mat:rotate(rand:random(360))
					mat:scale(if rand:chance(0.5) then -1.5 else 1.5, 1.5)
					Core.batch:setTransform(mat)
				end
				local w, h = rand:random(4, 30), rand:random(4, 30)
				Draw.rect(
					region,
					rand:random(64),
					rand:random(48),
					if rand:chance(0.3) then -w else w,
					h,
					rand:random(360)
				)
				Core.batch:setTransform(Mat.new())
				target:end_()
			end)
			assert.equal(#list, 1)
			local shape = set.images:find(target:getTexture()).drawn
			local drawing = shape[#shape]
			assert.equal(drawing[1], "image")
			local at, scale, turn, source = drawing[2], drawing[3], math.rad(drawing[4]), drawing[5]
			assert.truthy(scale.X > 0 and scale.Y > 0)
			local m, i = Mat.new().val, 0
			while Core.batch:kind(i) ~= Core.batch.SPRITE do
				if Core.batch:kind(i) == Core.batch.TRANSFORM then
					m = Core.batch:source(i).val
				end
				i += 1
			end
			for n = 0, 3 do
				local x, y, _, u, v = Core.batch:corner(i, n)
				x, y = m[1] * x + m[4] * y + m[7], m[2] * x + m[5] * y + m[8]
				-- Which of the image's corners the list has there, and where that one is in what was drawn.
				local mark = 1 + u + v * 2
				local found = 0
				for c, corner in { { 0, 0 }, { 31, 0 }, { 0, 31 }, { 31, 31 } } do
					if pixels.at(source, corner[1], corner[2]) == mark then
						found += 1
						local dx, dy = ((c - 1) % 2 - 0.5) * 32 * scale.X, ((c - 1) // 2 - 0.5) * 32 * scale.Y
						local px = at.X + dx * math.cos(turn) - dy * math.sin(turn)
						local py = at.Y + dx * math.sin(turn) + dy * math.cos(turn)
						assert.near(px, x, 0.01, `case {case}, corner {n}`)
						assert.near(py, 48 - y, 0.01, `case {case}, corner {n}`)
					end
				end
				assert.equal(found, 1)
			end
		end
	end,

	["an image that comes late is drawn when it does, unless its buffer is gone"] = function()
		local set = setup()
		local waiting: { (any) -> () } = {}
		set.images.sources = {
			ask = function(
				_self: any,
				_name: string,
				_u: number,
				_v: number,
				_u2: number,
				_v2: number,
				done: (any) -> ()
			)
				table.insert(waiting, done)
			end,
		}
		local target = FrameBuffer.new(20, 10)
		local function draw()
			set.frame(function()
				Draw.proj(0, 0, 20, 10)
				target:begin()
				Draw.rect("plain", 10, 5, 4, 4)
				target:end_()
			end)
		end
		draw()
		draw()
		local image = set.images:find(target:getTexture())
		assert.equal(#image.drawn, 0)
		local source = set.service:CreateEditableImage({ Size = roblox.Vector2.new(8, 8) })
		waiting[1](nil)
		assert.equal(#image.drawn, 0)
		waiting[1](source)
		assert.equal(#image.drawn, 1)
		assert.equal(image.drawn[1][3].X, 0.5)
		target:resize(30, 10)
		draw()
		-- The image it was for is destroyed, which drawing into it would tell.
		waiting[2](source)
		assert.equal(#set.images:find(target:getTexture()).drawn, 0)
	end,

	["a buffer shows in another, the right way up, and mirrored if it is"] = function()
		local set = setup()
		local one, two = FrameBuffer.new(8, 8), FrameBuffer.new(20, 10)
		for _, mirrored in { false, true } do
			set.frame(function()
				Draw.proj(0, 0, 8, 8)
				one:begin(Color.black)
				Draw.color(1, 0, 0, 1)
				Fill.crect(0, 0, 4, 2)
				one:end_()
				Draw.proj(0, 0, 20, 10)
				two:begin()
				local region = TextureRegion.new()
				local texture = one:getTexture()
				region:set(texture, 0, texture.height, texture.width, -texture.height)
				region:flip(mirrored, false)
				Draw.color()
				Draw.rect(region, 10, 5, 8, 8)
				two:end_()
			end)
			local drawings = set.images:find(two:getTexture()).drawn
			local drawing = drawings[#drawings]
			assert.equal(drawing[1], "image")
			local source = drawing[5]
			assert.equal(source ~= set.images:find(one:getTexture()), mirrored)
			-- Red is at the bottom left, or the bottom right.
			assert.equal((pixels.at(source, 0, 7)), if mirrored then 0 else 255)
			assert.equal((pixels.at(source, 7, 7)), if mirrored then 255 else 0)
			assert.equal((pixels.at(source, 0, 0)), 0)
		end
		assert.equal(set.service.count(), 2, "the mirrored one is let go")
	end,

	["a part of a buffer shows in another, in the color it is drawn in"] = function()
		-- As a schematic's preview has its shadow: the corner of a larger buffer, in black.
		local set = setup()
		local one, two = FrameBuffer.new(16, 16), FrameBuffer.new(20, 10)
		for _, color in { Color.black, Color.new(0.5, 1, 0, 0.5) } do
			set.frame(function()
				Draw.proj(0, 0, 16, 16)
				one:begin(Color.clear)
				Draw.color()
				Fill.crect(1, 0, 2, 3)
				one:end_()
				Draw.proj(0, 10, 20, -10)
				two:begin(Color.clear)
				local region = TextureRegion.new()
				region:set(one:getTexture(), 0, 0, 4, 5)
				Draw.color(color)
				Draw.rect(region, 10, 5, 20, -10)
				two:end_()
			end)
			local drawings = set.images:find(two:getTexture()).drawn
			local drawing = drawings[#drawings]
			assert.equal(drawing[1], "image")
			local source = drawing[5]
			assert.equal(source.Size, roblox.Vector2.new(4, 5))
			assert.equal(drawing[2], roblox.Vector2.new(10, 5))
			assert.equal(drawing[3], roblox.Vector2.new(5, 2))
			for x = 0, 3 do
				-- The other buffer's projection has 0 at its top, so the corner is upside down.
				for y = 0, 4 do
					local r, g, b, a = pixels.at(source, x, y)
					if (x == 1 or x == 2) and y <= 2 then
						assert.near(r, color.r * 255, 1.5)
						assert.near(g, color.g * 255, 1.5)
						assert.near(b, color.b * 255, 1.5)
						assert.near(a, color.a * 255, 1.5)
					else
						assert.equal(a, 0, `{x} {y}`)
					end
				end
			end
		end
		assert.equal(set.service.count(), 2, "the copies are let go")
	end,

	["a sprite is drawn into a buffer in its color, and its pixels stay as they are"] = function()
		local set = setup()
		local read = set.service.CreateEditableImageAsync
		function set.service.CreateEditableImageAsync(self: any, content: any): any
			local image = read(self, content)
			buffer.fill(image.data, 0, 200)
			return image
		end
		local assets = Assets.new()
		assets:add({ plain = { image = "rbxassetid://1", width = 32, height = 32 } })
		set.images.sources = set.world.load("roblox/client/render/Sources").new(assets)
		local target = FrameBuffer.new(40, 40)
		set.frame(function()
			Draw.proj(0, 0, 40, 40)
			target:begin()
			Draw.color(1, 0.5, 0, 1)
			Draw.rect("plain", 20, 20, 32, 32)
			Draw.color()
			Draw.rect("plain", 20, 20, 32, 32)
			target:end_()
		end)
		local drawings = set.images:find(target:getTexture()).drawn
		assert.equal(#drawings, 2)
		local r, g, b = pixels.at(drawings[1][5], 3, 3)
		assert.near(r, 200, 1)
		assert.near(g, 100, 1.5)
		assert.equal(b, 0)
		assert.equal({ pixels.at(drawings[2][5], 3, 3) }, { 200, 200, 200, 200 })
		assert.equal(set.service.count(), 2, "the copy is let go")
	end,

	["a line of an image and a tinted sprite have its pixels, in their colors"] = function()
		local set = setup()
		local assets = require("../../roblox/client/render/Assets").new()
		assets:add({ plain = { image = "rbxassetid://1", width = 32, height = 32 } })
		set.images.sources = set.world.load("roblox/client/render/Sources").new(assets)
		local create = set.service.CreateEditableImageAsync
		set.service.CreateEditableImageAsync = function(self: any, content: any): any
			local image = create(self, content)
			buffer.fill(image.data, 0, 200)
			return image
		end
		local target = FrameBuffer.new(64, 48)
		set.frame(function()
			Draw.proj(0, 0, 64, 48)
			target:begin()
			Draw.color(1, 0.5, 0, 1)
			-- As Drawf.laser draws one between two nodes of a schematic.
			Lines.stroke(8)
			Lines.line(Core.atlas:find("plain"), 10, 10, 40, 34, false)
			Draw.color(0, 1, 0, 1)
			Draw.rect("plain", 50, 10, 16, 16)
			-- Too far from a rectangle to show an image.
			Fill.quad(Core.atlas:find("plain"), 0, 0, 0, 40, 10, 10, 10, 0)
			target:end_()
		end)
		local images, triangles = {}, 0
		for _, shape in set.images:find(target:getTexture()).drawn do
			if shape[1] == "image" then
				table.insert(images, shape)
			elseif shape[1] == "triangle" then
				triangles += 1
			end
		end
		assert.equal(#images, 2)
		assert.equal(triangles, 2)
		local line = images[1]
		assert.near(line[2].X, 25, 1e-3)
		assert.near(line[2].Y, 48 - 22, 1e-3)
		assert.near(line[3].X * 32, math.sqrt(30 ^ 2 + 24 ^ 2), 1e-3)
		assert.near(line[3].Y * 32, 8, 1e-3)
		assert.near(math.tan(math.rad(line[4])), -24 / 30, 1e-3)
		assert.equal({ pixels.at(line[5], 3, 3) }, { 200, 100, 0, 200 })
		assert.equal({ pixels.at(images[2][5], 3, 3) }, { 0, 200, 0, 200 })
	end,

	["a texture's pixels are an image until it has others, and go with it"] = function()
		local set = setup()
		local texture = Texture.new("made", 4, 2)
		local first = Pixmap.new(4, 2)
		first:fill(Color.red:rgba())
		local image = set.images:find(texture, first)
		assert.equal(image.Size, roblox.Vector2.new(4, 2))
		assert.equal({ pixels.at(image, 3, 1) }, { 255, 0, 0, 255 })
		assert.equal(set.images:find(texture, first), image)
		assert.equal(image.writes, 1)
		local second = Pixmap.new(4, 2)
		assert.equal(set.images:find(texture, second), image)
		assert.equal({ pixels.at(image, 3, 1) }, { 0, 0, 0, 0 })
		local wide = set.images:find(texture, Pixmap.new(8, 2))
		assert.equal(wide.Size.X, 8)
		assert.equal(set.service.count(), 1, "the old size's image is gone")
		assert.equal(set.images:find(Texture.new("other", 2, 2), nil), nil)
		texture:dispose()
		for _ = 1, 120 do
			set.images:next()
		end
		assert.equal(set.service.count(), 0)
	end,

	["a buffer that takes another size has another image, and the old one goes"] = function()
		local set = setup()
		local buffer = FrameBuffer.new(4, 4)
		local function draw()
			buffer:begin(Color.black)
			buffer:end_()
		end
		set.frame(draw)
		buffer:resize(6, 6)
		set.frame(draw)
		assert.equal(set.images:find(buffer:getTexture()).Size.X, 6)
		for _ = 1, 120 do
			set.frame(draw)
		end
		assert.equal(set.service.count(), 1)
	end,

	["a buffer's pixels are read bottom row first, and what is outside of it is 0"] = function()
		local s = setup()
		local buffer_ = FrameBuffer.new(6, 4)
		s.frame(function()
			buffer_:begin(Color.clear)
			Draw.proj(0, 0, 6, 4)
			-- Red from (1, 0) to (3, 1), and green from (4, 2) to (6, 4).
			Draw.color(Color.new(1, 0, 0, 1))
			Fill.crect(1, 0, 2, 1)
			Draw.color(Color.new(0, 1, 0, 1))
			Fill.crect(4, 2, 2, 2)
			buffer_:end_()
		end)
		local function rows(x: number, y: number, width: number, height: number): { string }
			local data = s.images:read(buffer_, x, y, width, height)
			assert.equal(buffer.len(data), width * height * 4)
			local out = {}
			for row = 0, height - 1 do
				local text = ""
				for column = 0, width - 1 do
					local at = (row * width + column) * 4
					local r, g, a = buffer.readu8(data, at), buffer.readu8(data, at + 1), buffer.readu8(data, at + 3)
					text ..= if a == 0 then "." elseif r == 255 and g == 0 then "r" elseif g == 255 then "g" else "?"
				end
				out[row + 1] = text
			end
			return out
		end
		assert.equal(rows(0, 0, 6, 4), { ".rr...", "......", "....gg", "....gg" })
		assert.equal(rows(2, 0, 3, 3), { "r..", "...", "..g" })
		assert.equal(rows(-2, -1, 5, 3), { ".....", "...rr", "....." })
		assert.equal(rows(5, 3, 3, 2), { "g..", "..." })
		assert.equal(rows(6, 0, 2, 1), { ".." })

		-- What there are no pixels of.
		assert.errors(function()
			s.images:read(nil, 0, 0, 1, 1)
		end, "the screen's pixels")
		assert.errors(function()
			s.images:read(FrameBuffer.new(8, 8), 0, 0, 1, 1)
		end, "no pixels of a buffer of 8 by 8")
		local mask = FrameBuffer.new(5, 5)
		s.masks[mask] = { black = false, every = 0 }
		s.frame(function()
			mask:begin(Color.white)
			mask:end_()
		end)
		assert.errors(function()
			s.images:read(mask, 0, 0, 1, 1)
		end, "no pixels of a buffer of 5 by 5")
	end,
}

return keep({ Core }, tests)
