--!strict
-- Rodustry: original file (GPL-3.0).
-- The corners of what lines and boxes are drawn with, as pixels: what upstream's batch gives for a draw list, beside what the parts show that
-- the client's own SpriteFrame and PartBackend make of it, seen by its own camera, which is a perspective one (roblox/shared/Space).
--
--   local look = Look.new({ "block-select" })        with images of these names, made up (Look.images)
--   look:draw(view, under, draw)                     a frame: under draws what lies beneath, which isn't compared
--   for _, fault in look:faults(view) do             where a corner has less than upstream's, or more
--   look:picture(x, y, side, times)                 both around a pixel, for paint.png
--   look:seen(x, y)                                 how solid the client's own is at a pixel, from 0 to 1
--
-- Only what is near a corner is looked at, each pixel by 8 by 8 samples. One counts if all of it is of one color in upstream's: what is half
-- covered is an edge, whose place may be off by the eighth of a pixel that a sprite may stay away from its own (WorldView's STILL).
-- The whole shape may lie elsewhere, for what lies high is drawn further out. How its parts lie to each other may not.
local roblox: any = require("@lune/roblox")

local Assets = require("../../roblox/client/render/Assets")
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Space = require("../../roblox/shared/Space")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local drawn = require("../../tests/drawn")
local host = require("../../tests/roblox/host")
local paint = require("../sight/paint")

local Look = {}
Look.__index = Look

-- x and y: the camera's place in the world. width and height are pixels, and scale how many of them go to a world unit.
export type View = paint.View

-- A convex shape on the screen, in pixels, y down, its corners in order. An image is on it from the first corner to the second (u) and from
-- the first to the last (v). high is how high the client has it.
export type Shape = {
	high: number?,
	at: { number },
	r: number,
	g: number,
	b: number,
	alpha: number,
	image: string?,
	uv: { number }?,
}

-- Where it is on the screen, how much of the pixel is missing, or too much if it is below 0, and what upstream has there.
export type Fault = { x: number, y: number, much: number, atX: number, atY: number }

-- Samples to a pixel each way, and the pixels to look at around a corner.
local SAMPLES, AROUND = 8, 8
local SIDE = AROUND * SAMPLES
-- A sample is no corner's: what lies right on the line between two shapes would be a matter of rounding.
local OFF = 0.0137
-- As WorldView has them.
local HALF_TILE, STILL, AHEAD = 4, 1 / 8, 30

-- False shows them as they were before the parts of a shape lay on one level, to compare.
Look.together = true

-- An image's alpha at u, v, by its name: triangles in their lower left corner, as block-select's.
Look.images = {
	["block-select"] = function(u: number, v: number): number
		local x, y = u * 32, (1 - v) * 32
		return if x < 12 and y < 12 and x // 1 + y // 1 < 14 then 1 else 0
	end,
	under = function(): number
		return 1
	end,
} :: { [string]: (u: number, v: number) -> number }

-- options are more of SpriteFrame's.
function Look.new(names: { string }?, still: number?, options: { [string]: any }?): any
	local world = host.new()
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	local list = drawn.setupRenderer()
	local assets = Assets.new()
	local all = { "under", "block-select" }
	for _, name in names or {} do
		table.insert(all, name)
	end
	for _, name in all do
		assets:add({ [name] = { image = name, width = 32, height = 32 } })
		Core.atlas:addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
	end
	local folder = roblox.Instance.new("Folder")
	local self: any = setmetatable({
		folder = folder,
		list = list,
		backend = world.load("roblox/client/render/PartBackend").new(assets, folder),
		want = {},
		got = {},
		corners = {},
		sprites = 0,
	}, Look)
	local given: { [string]: any } =
		{ shift = HALF_TILE, still = still or STILL, ahead = AHEAD, together = Look.together }
	for name, value in options or {} do
		given[name] = value
	end
	self.frame = SpriteFrame.new(self.backend, given)
	return self
end

function Look.close(_self: any)
	drawn.teardownRenderer()
end

-- What upstream's batch draws of a command: its corners in the world, y up.
local function shapeOf(list: any, i: number, toX: (number) -> number, toY: (number) -> number): Shape?
	local kind = list:kind(i)
	local function color(packed: number): (number, number, number, number)
		return bit32.extract(packed, 0, 8) / 255,
			bit32.extract(packed, 8, 8) / 255,
			bit32.extract(packed, 16, 8) / 255,
			math.min(1, bit32.extract(packed, 24, 8) / 254)
	end
	if kind == list.QUAD then
		local at, packed = {}, 0
		for n = 0, 3 do
			local x, y, c = list:corner(i, n)
			table.insert(at, toX(x))
			table.insert(at, toY(y))
			packed = c
		end
		local r, g, b, alpha = color(packed)
		return { at = at, r = r, g = g, b = b, alpha = alpha }
	elseif kind == list.SPRITE then
		local x, y, width, height, rotation = list:rect(i)
		local angle = math.rad(rotation)
		local cos, sin = math.cos(angle), math.sin(angle)
		local at = {}
		-- From the image's top left: to its top right, and around it.
		for _, c in { { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } } do
			local dx, dy = c[1] * width / 2, c[2] * height / 2
			table.insert(at, toX(x + dx * cos - dy * sin))
			table.insert(at, toY(y + dx * sin + dy * cos))
		end
		local r, g, b, alpha = color(list:color(i))
		local name = list:source(i).name
		return { at = at, r = r, g = g, b = b, alpha = alpha, image = if name == "white" then nil else name }
	end
	return nil
end

-- A frame. under and draw draw with Draw and Lines.
function Look.draw(self: any, view: View, under: (() -> ())?, draw: () -> ())
	local list = self.list
	local halfX, halfY = view.width / view.scale / 2, view.height / view.scale / 2
	list:begin()
	Draw.reset()
	if under ~= nil then
		under()
		Draw.reset()
	end
	local before = list.count
	draw()
	Draw.reset()
	list:finish()
	self.frame:show(list, view.x - halfX, view.y - halfY, view.x + halfX, view.y + halfY, view.scale)

	local things = paint.read(self.folder, function()
		return { width = 32, height = 32, data = buffer.create(0) }
	end)
	local mine: { paint.Thing } = {}
	for _, thing in things do
		if thing.uri ~= "under" then
			table.insert(mine, thing)
		end
	end
	self.sprites = #mine
	local up = Space.camera(view.height / view.scale)
	local low = if #mine > 0 then mine[1].high else 0
	self.low, self.high = low, if #mine > 0 then mine[#mine].high else 0
	local function scaleOf(high: number): number
		return view.scale * (up - low) / (up - high)
	end

	table.clear(self.want)
	table.clear(self.got)
	table.clear(self.corners)
	for i = before, list.count - 1 do
		local shape = shapeOf(list, i, function(x)
			return (x - view.x) * view.scale + view.width / 2
		end, function(y)
			return (view.y - y) * view.scale + view.height / 2
		end)
		if shape ~= nil then
			table.insert(self.want, shape)
			for n = 1, 8, 2 do
				table.insert(self.corners, { shape.at[n], shape.at[n + 1] })
			end
		end
	end
	for _, thing in mine do
		local scale = scaleOf(thing.high)
		local x, y = (thing.x - view.x) * scale + view.width / 2, (view.y - thing.y) * scale + view.height / 2
		local ax, ay = thing.alongX * thing.width * scale / 2, thing.alongY * thing.width * scale / 2
		local dx, dy = -thing.alongY * thing.height * scale / 2, thing.alongX * thing.height * scale / 2
		local at =
			{ x - ax - dx, y - ay - dy, x + ax - dx, y + ay - dy, x + ax + dx, y + ay + dy, x - ax + dx, y - ay + dy }
		if thing.kind == "wedge" then
			-- paint.within: the right angle is on the right, at the bottom, or at the top if it is turned.
			at = if thing.turned
				then { at[1], at[2], at[3], at[4], at[5], at[6] }
				else { at[7], at[8], at[5], at[6], at[3], at[4] }
		end
		table.insert(
			self.got,
			{
				at = at,
				r = thing.r,
				g = thing.g,
				b = thing.b,
				alpha = thing.alpha,
				high = thing.high,
				image = if thing.uri ~= "" then thing.uri else nil,
				uv = { thing.u, thing.v, thing.across, thing.down },
			} :: Shape
		)
	end
end

local writef32, readf32 = buffer.writef32, buffer.readf32

-- Paints shapes into a square of samples whose left top pixel is at left, top: red, green, blue and alpha.
local function render(shapes: { Shape }, left: number, top: number, side: number, samples: number): buffer
	local count = side * samples
	local out = buffer.create(count * count * 16)
	for _, shape in shapes do
		local at = shape.at
		local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
		for n = 1, #at, 2 do
			minX, maxX = math.min(minX, at[n]), math.max(maxX, at[n])
			minY, maxY = math.min(minY, at[n + 1]), math.max(maxY, at[n + 1])
		end
		if maxX <= left or minX >= left + side or maxY <= top or minY >= top + side then
			continue
		end
		local image = if shape.image ~= nil then Look.images[shape.image] else nil
		local ox, oy = at[1], at[2]
		local ux, uy = at[3] - ox, at[4] - oy
		local vx, vy = (at[7] or ox) - ox, (at[8] or oy) - oy
		local uu, vv = ux * ux + uy * uy, vx * vx + vy * vy
		local uv = shape.uv
		-- An edge is crossed by a row where the row's y is between its ends: two shapes that share one share no sample and leave none.
		for row = 0, count - 1 do
			local y = top + (row + 0.5 + OFF) / samples
			if y < minY or y > maxY then
				continue
			end
			local from, to = math.huge, -math.huge
			-- One that crosses itself, as a line of no length, is all between its outermost sides.
			local x1, y1 = at[#at - 1], at[#at]
			for n = 1, #at, 2 do
				local x2, y2 = at[n], at[n + 1]
				if (y1 <= y) ~= (y2 <= y) then
					local x = x1 + (x2 - x1) * (y - y1) / (y2 - y1)
					from, to = math.min(from, x), math.max(to, x)
				end
				x1, y1 = x2, y2
			end
			local first = math.max(0, math.ceil((from - left) * samples - 0.5 - OFF))
			local last = math.min(count - 1, math.ceil((to - left) * samples - 0.5 - OFF) - 1)
			for column = first, last do
				local alpha = shape.alpha
				if image ~= nil then
					local x = left + (column + 0.5 + OFF) / samples
					local u, v = ((x - ox) * ux + (y - oy) * uy) / uu, ((x - ox) * vx + (y - oy) * vy) / vv
					if uv ~= nil then
						u, v = uv[1] + u * uv[3], uv[2] + v * uv[4]
					end
					alpha *= image(math.clamp(u, 0, 0.9999), math.clamp(v, 0, 0.9999))
				end
				if alpha > 0 then
					local o, rest = (row * count + column) * 16, 1 - alpha
					writef32(out, o, readf32(out, o) * rest + shape.r * alpha)
					writef32(out, o + 4, readf32(out, o + 4) * rest + shape.g * alpha)
					writef32(out, o + 8, readf32(out, o + 8) * rest + shape.b * alpha)
					writef32(out, o + 12, readf32(out, o + 12) * rest + alpha)
				end
			end
		end
	end
	return out
end

-- The pixels near a corner of which at least `least` is otherwise than upstream's.
function Look.faults(self: any, view: View, least: number?): { Fault }
	local limit = least or 0.25
	local out: { Fault } = {}
	local seen: { [number]: boolean } = {}
	for _, corner in self.corners do
		local left, top = math.floor(corner[1]) - AROUND // 2, math.floor(corner[2]) - AROUND // 2
		local key = (left // 4) * 65536 + top // 4
		if seen[key] or left < -AROUND or top < -AROUND or left > view.width or top > view.height then
			continue
		end
		seen[key] = true
		local want = render(self.want, left, top, AROUND, SAMPLES)
		local got = render(self.got, left, top, AROUND, SAMPLES)
		for y = 0, AROUND - 1 do
			for x = 0, AROUND - 1 do
				local first = (y * SAMPLES * SIDE + x * SAMPLES) * 16
				local even, off = true, 0
				for row = 0, SAMPLES - 1 do
					for column = 0, SAMPLES - 1 do
						local o = ((y * SAMPLES + row) * SIDE + x * SAMPLES + column) * 16
						local far = 0
						for n = 0, 12, 4 do
							local own = readf32(want, o + n)
							if math.abs(own - readf32(want, first + n)) > 1e-3 then
								even = false
							end
							local apart = own - readf32(got, o + n)
							if math.abs(apart) > math.abs(far) then
								far = apart
							end
						end
						off += far
					end
				end
				off /= SAMPLES * SAMPLES
				if even and math.abs(off) >= limit then
					table.insert(out, { x = left + x, y = top + y, much = off, atX = corner[1], atY = corner[2] })
				end
			end
		end
	end
	return out
end

-- How solid what the client shows is around a place on the screen, over a pixel.
function Look.seen(self: any, x: number, y: number): number
	local from, sum = render(self.got, x - 0.5, y - 0.5, 1, SAMPLES), 0
	for i = 0, SAMPLES * SAMPLES - 1 do
		sum += readf32(from, i * 16 + 12)
	end
	return sum / (SAMPLES * SAMPLES)
end

-- Both around a pixel, upstream's on the left, each pixel so many times as large.
function Look.picture(self: any, x: number, y: number, side: number, times: number): (paint.Picture, paint.Picture)
	local function one(shapes: { Shape }): paint.Picture
		local from = render(shapes, x - side // 2, y - side // 2, side, times)
		local count = side * times
		local data = buffer.create(count * count * 12)
		for i = 0, count * count - 1 do
			for n = 0, 2 do
				writef32(data, i * 12 + n * 4, readf32(from, i * 16 + n * 4) * 255)
			end
		end
		return { width = count, height = count, data = data }
	end
	return one(self.want), one(self.got)
end

return Look
