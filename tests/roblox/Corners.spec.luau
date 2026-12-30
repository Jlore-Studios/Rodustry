--!strict
-- Rodustry: original file (GPL-3.0).
-- The corners of what marks something with lines: that the parts of a box, a ring or a frame meet there as upstream's do, as pixels
-- (tools/corners), in a world under its perspective camera and in the interface on whole pixels.
local roblox: any = require("@lune/roblox")

local Assets = require("../../roblox/client/render/Assets")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local FrameBuffer = require("../../src/core/arc/graphics/gl/FrameBuffer") :: any
local Lines = require("../../src/core/arc/graphics/g2d/Lines") :: any
local Look = require("../../tools/corners/look") :: any
local NinePatch = require("../../src/core/arc/graphics/g2d/NinePatch") :: any
local Shaders = require("../../src/core/graphics/Shaders") :: any
local SpriteFrame = require("../../roblox/client/render/SpriteFrame") :: any
local assert = require("../assert")
local drawn = require("../drawn")
local host = require("./host")
local shapes = require("../../tools/corners/shapes")
local sweep = require("../../tools/corners/sweep")

-- tools/corners looks at more of them.
local WAYS: sweep.Ways = {
	heaps = { 0, 12 },
	strokes = { 1, 3 },
	angles = { 0, 17 },
	alphas = { 1, 0.5 },
	scales = { 1.5, 6 },
	sizes = { 20 },
	offs = { 0, 0.37 },
}
-- Of a pixel. The width of an edge that a sample can be off, and no more.
local LEAST = 0.13

-- Seen through and with nine sides or more, each side is one rectangle, and two of them cover each other a bit at a corner (SpriteFrame's COVERS).
local COVERED = { ["Lines.circle"] = true }

local function with(names: { string }?, still: number, options: { [string]: any }?, run: (any) -> ())
	local look = Look.new(names, still, options)
	local fine, message = pcall(run, look)
	look:close()
	if not fine then
		error(message, 0)
	end
end

-- A camera with 0, 0 near a corner of the screen.
local function viewOf(scale: number): any
	return { width = 1600, height = 900, scale = scale, x = -600 / scale, y = 300 / scale }
end

-- Where a place in the world is on the screen.
local function at(view: any, x: number, y: number): (number, number)
	return (x - view.x) * view.scale + view.width / 2, (view.y - y) * view.scale + view.height / 2
end

return {
	["no corner of a line, a box or a ring has a hole, and none is there twice"] = function()
		with(nil, 0, nil, function(look)
			for _, shape in shapes do
				local found = sweep(look, shape, WAYS, LEAST)
				assert.truthy(found.sprites > 0, shape.name)
				assert.equal(found.holes, 0, `{shape.name}: {found.where}`)
				if not COVERED[shape.name] then
					assert.equal(found.doubles, 0, `{shape.name}: {found.where}`)
				end
			end
		end)
	end,

	["a large box is closed where one side goes over a base and the others don't"] = function()
		local ways: sweep.Ways = {
			heaps = { 60 },
			strokes = { 1, 2 },
			angles = { 0, 17 },
			alphas = { 1 },
			-- All of it is in view: what the screen's edge parts isn't one shape any more.
			scales = { 1.5, 2.25 },
			sizes = { 60 },
			offs = { 0, 0.37 },
		}
		-- Sixty levels are some a pixel and a half there. The two colors of a ring are one level apart, which a corner of a sample or two may show.
		with(nil, 0, nil, function(look)
			local count = 0
			for _, shape in shapes do
				if shape.name ~= "Drawf.selected" and shape.name ~= "Drawf.cross" then
					local found = sweep(look, shape, ways, 0.2)
					assert.equal(found.holes, 0, `{shape.name}: {found.where}`)
					assert.equal(found.doubles, 0, `{shape.name}: {found.where}`)
					count += 1
				end
			end
			assert.truthy(count >= 16)
		end)
	end,

	["with a level for each of its parts a box is open at its corners, for as many sprites"] = function()
		local ways: sweep.Ways = table.clone(WAYS)
		ways.alphas = { 1 }
		local before, now = {}, {}
		local ok, message = pcall(function()
			for _, together in { false, true } do
				Look.together = together
				with(nil, 0, nil, function(look)
					for _, shape in shapes do
						if shape.name ~= "Drawf.square, half clear" then
							(if together then now else before)[shape.name] = sweep(look, shape, ways, LEAST)
						end
					end
				end)
			end
		end)
		Look.together = true
		assert.truthy(ok, message)
		for name, own in now do
			assert.equal(own.sprites, before[name].sprites, name)
		end
		for _, name in
			{
				"Lines.square",
				"Lines.poly of 6",
				"Lines.circle",
				"Drawf.square",
				"Drawf.dashRect",
				"Drawf.circles",
				"Drawf.target",
			}
		do
			assert.truthy(before[name].holes > 0, name)
			assert.equal(now[name].holes, 0, name)
		end
	end,

	["what is drawn between two boxes lies between them, and a box of another color over the first"] = function()
		with(nil, 0, nil, function(look)
			local view = viewOf(4)
			look:draw(view, nil, function()
				Lines.stroke(2, Color.red)
				Lines.rect(-10, -10, 20, 20)
				Draw.color(Color.green)
				Lines.rect(-10, -10, 20, 20)
				Draw.color()
				Draw.rect("block-select", 0, -10, 4, 4)
				Lines.stroke(2, Color.blue)
				Lines.rect(-10, -10, 20, 20)
			end)
			local levels: { [string]: { [number]: boolean } } = {}
			for _, part in look.got do
				local name = if part.image ~= nil
					then "image"
					elseif part.r > 0.9 then "red"
					elseif part.g > 0.9 then "green"
					else "blue"
				levels[name] = levels[name] or {}
				levels[name][part.high] = true
			end
			local function range(name: string): (number, number, number)
				local low, high, count = math.huge, -math.huge, 0
				for level in levels[name] or {} do
					low, high, count = math.min(low, level), math.max(high, level), count + 1
				end
				return low, high, count
			end
			local _, redHigh, reds = range("red")
			local greenLow, greenHigh, greens = range("green")
			local imageLow, imageHigh = range("image")
			local blueLow, _, blues = range("blue")
			assert.equal(reds, 1)
			assert.equal(greens, 1)
			assert.equal(blues, 1)
			assert.truthy(redHigh < greenLow, "green over red")
			assert.truthy(greenHigh < imageLow, "the image over green")
			assert.truthy(imageHigh < blueLow, "blue over the image")
		end)
	end,

	["the frame of a block that is being built is whole, and as clear at its corners as along it"] = function()
		with({ "duo" }, 0, {
			whites = {
				get = function(): any
					return nil
				end,
			},
		}, function(look)
			local region = Core.atlas:find("duo")
			for _, rotation in { 0, 90, 30 } do
				for _, scale in { 2.25, 4, 6 } do
					local view = viewOf(scale)
					look:draw(view, function()
						for _ = 1, 12 do
							Draw.rect("under", -8, 0, 6, 20)
						end
					end, function()
						local shader = Shaders.blockbuild
						shader.region, shader.progress, shader.alpha, shader.time = region, 0, 1, 0
						Draw.shader(shader, true)
						Draw.color(Color.valueOf("ff8000"))
						Draw.rect(region, 0, 0, 16, 16, rotation)
						Draw.shader()
						Draw.reset()
					end)
					assert.equal(look.sprites, 4)
					local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
					-- Along the middle of the border, 3.5 of a sprite's pixels wide, all the way around.
					local middle = 8 - 3.5 / 8
					for along = -middle, middle, middle / 40 do
						for _, place in { { along, middle }, { along, -middle }, { middle, along }, { -middle, along } } do
							local dx, dy = place[1], place[2]
							local x, y = at(view, dx * cos - dy * sin, dx * sin + dy * cos)
							local seen = look:seen(x, y)
							if math.abs(seen - 0.75) > 0.08 then
								error(`turned {rotation} at zoom {scale}: {seen} at {dx}, {dy}`)
							end
						end
					end
				end
			end
		end)
	end,

	["the edge of a force field goes around each of its corners"] = function()
		local shield, buffer = { name = "shield" }, FrameBuffer.new(8, 8)
		with(nil, 0, {
			images = {
				begin = function(): any
					return "screen"
				end,
				finish = function() end,
				look = function(): any
					return nil
				end,
			},
			fades = { [shield] = 0.18 },
			edges = { [shield] = 2 },
		}, function(look)
			for _, sides in { 4, 6, 24 } do
				for _, scale in { 1.5, 2.25, 4, 6 } do
					local view = viewOf(scale)
					look:draw(view, function()
						for _ = 1, 12 do
							Draw.rect("under", -20, 0, 6, 40)
						end
					end, function()
						buffer:begin()
						Draw.color(Color.red)
						Fill.poly(0, 0, sides, 20)
						buffer:end_()
						buffer:blit(shield)
					end)
					assert.truthy(look.sprites >= sides + 1)
					-- The middle of the line, a pixel out from the shape, all around and at the corners themselves.
					local half = math.pi / sides
					for n = 0, sides * 16 - 1 do
						local angle = n / 16 * half * 2
						local from = angle % (half * 2) - half
						local out = (20 * math.cos(half) + 1 / scale) / math.cos(from)
						local x, y = at(view, math.cos(angle) * out, math.sin(angle) * out)
						local seen = look:seen(x, y)
						if seen < 0.85 then
							error(`{sides} sides at zoom {scale}: {seen} at {math.deg(angle)} degrees`)
						end
					end
				end
			end
		end)
	end,

	["the pieces of a nine patch touch at every scale, wherever it is, and cover no pixel twice"] = function()
		local world = host.new()
		world.services.TextService = {}
		world.services.AssetService = {
			CreateEditableImage = function(): any
				return { WritePixelsBuffer = function() end }
			end,
		}
		local list = drawn.setup()
		local assets = Assets.new()
		assets:add({ button = { image = "rbxassetid://1", width = 32, height = 32 } })
		local backend = world.load("roblox/client/render/ScreenBackend").new(assets, roblox.Instance.new("Folder"))
		local sprites = SpriteFrame.new(backend)
		-- The nine pieces are for what one sliced image can't show, and for a backend without those. Beside it one that has them.
		backend.slices = false
		local whole = world.load("roblox/client/render/ScreenBackend").new(assets, roblox.Instance.new("Folder"))
		local slices = SpriteFrame.new(whole)
		local region = Core.atlas:find("button")
		for _, scale in { 0.5, 0.8, 1, 1.25, 1.33, 1.5, 1.75, 2, 2.5, 3 } do
			for _, split in { { 12, 12, 12, 12 }, { 7, 9, 10, 13 } } do
				local patch = NinePatch.new(region, split[1], split[2], split[3], split[4])
				patch:scale(scale, scale)
				for n = 0, 39 do
					list:begin()
					Draw.reset()
					patch:draw(20 + n * 0.37, 31 + n * 0.25, 60 * scale + n * 0.5, 48 * scale + n * 0.125)
					Draw.reset()
					list:finish()
					sprites:show(list, 0, 0, 400, 400, 1)
					local where = `scale {scale}, number {n}`
					-- Three columns and three rows, each beginning where the one before it ends, and all of it nine pieces.
					local rows: { [number]: number }, columns: { [number]: number } = {}, {}
					local count = 0
					for _, object in backend.gui:GetChildren() do
						if object.Visible then
							count += 1
							local position, size = object.Position, object.Size
							local left, top = position.X.Offset, position.Y.Offset
							assert.equal(columns[left] or size.X.Offset, size.X.Offset, where)
							assert.equal(rows[top] or size.Y.Offset, size.Y.Offset, where)
							columns[left], rows[top] = size.X.Offset, size.Y.Offset
						end
					end
					assert.equal(count, 9, where)
					for _, lines in { rows, columns } do
						local starts = {}
						for start in lines do
							table.insert(starts, start)
						end
						table.sort(starts)
						assert.equal(#starts, 3, where)
						assert.equal(starts[1] + lines[starts[1]], starts[2], where)
						assert.equal(starts[2] + lines[starts[2]], starts[3], where)
					end
					-- The one image is where they are.
					slices:show(list, 0, 0, 400, 400, 1)
					local one = nil :: any
					for _, object in whole.gui:GetChildren() do
						if object.Visible then
							assert.equal(one, nil, where)
							one = object
						end
					end
					for lines, side in { [columns] = "X", [rows] = "Y" } :: { [any]: string } do
						local first, last = math.huge, -math.huge
						for start, size in lines do
							first, last = math.min(first, start), math.max(last, start + size)
						end
						assert.equal(one.Position[side].Offset, first, where)
						assert.equal(one.Size[side].Offset, last - first, where)
					end
				end
			end
		end
	end,
} :: { [string]: () -> () }
