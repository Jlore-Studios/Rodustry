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
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local FrameBuffer = require("../../src/core/arc/graphics/gl/FrameBuffer")
local Pixmap = require("../../src/core/arc/graphics/Pixmap") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any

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
			buffer:begin(Color.new(0, 0, 1, 1))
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
		assert.equal(#triangles, 1)
		for i, want in { { 10, 10 }, { 14, 10 }, { 12, 2 } } do
			assert.near(triangles[1][i + 1].X, want[1], 1e-3)
			assert.near(triangles[1][i + 1].Y, want[2], 1e-3)
		end
		assert.near(triangles[1][5].G, 1, 0.01)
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
}

return keep({ Core }, tests)
