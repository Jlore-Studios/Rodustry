--!strict
-- Rodustry: original file (GPL-3.0).
-- A draw list as upstream's sprite batch would draw it: each sprite and quad as two triangles, a texture that is read as its wrap says, and
-- the default shader (SpriteBatch.createShader): the texture's color goes toward the mix color, and is multiplied by the sprite's. The
-- client shows the same list with parts (SpriteFrame), and paint.draw has those.
--
--   batch.draw(list, view, pixelsOf)     its picture. pixelsOf gives a texture's pixels by its name
local paint = require("./paint")

local batch = {}

local readu8, readf32, writef32 = buffer.readu8, buffer.readf32, buffer.writef32

local function wrapped(value: number, wrap: any): number
	if wrap ~= nil and wrap.name == "repeat" then
		return value - math.floor(value)
	elseif wrap ~= nil and wrap.name == "mirroredRepeat" then
		local two = value % 2
		return if two > 1 then 2 - two else two
	end
	return value
end

type Corner = { x: number, y: number, u: number, v: number, r: number, g: number, b: number, a: number }

local function triangle(
	picture: paint.Picture,
	corners: { Corner },
	texture: any,
	pixels: paint.Pixels?,
	smooth: boolean,
	mix: { number },
	adds: boolean,
	second: boolean
)
	local a, b, c = corners[1], corners[2], corners[3]
	local area = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
	if math.abs(area) < 1e-9 then
		return
	end
	local width, height, data = picture.width, picture.height, picture.data
	local fromX = math.max(0, math.floor(math.min(a.x, b.x, c.x)))
	local toX = math.min(width - 1, math.ceil(math.max(a.x, b.x, c.x)))
	local fromY = math.max(0, math.floor(math.min(a.y, b.y, c.y)))
	local toY = math.min(height - 1, math.ceil(math.max(a.y, b.y, c.y)))
	for row = fromY, toY do
		for column = fromX, toX do
			local x, y = column + 0.5, row + 0.5
			local p = ((b.x - x) * (c.y - y) - (c.x - x) * (b.y - y)) / area
			local q = ((c.x - x) * (a.y - y) - (a.x - x) * (c.y - y)) / area
			local s = 1 - p - q
			-- The edge that a quad's two share is the first one's.
			if p < 0 or s < 0 or q < 0 or (second and q == 0) then
				continue
			end
			local r, g, blue, alpha = 255, 255, 255, 255
			if pixels ~= nil then
				local u = wrapped(p * a.u + q * b.u + s * c.u, texture.uWrap)
				local v = wrapped(p * a.v + q * b.v + s * c.v, texture.vWrap)
				if smooth then
					r, g, blue, alpha = paint.between(pixels, u * pixels.width, v * pixels.height)
				else
					local px = math.clamp(math.floor(u * pixels.width), 0, pixels.width - 1)
					local py = math.clamp(math.floor(v * pixels.height), 0, pixels.height - 1)
					local at = (py * pixels.width + px) * 4
					r, g = readu8(pixels.data, at), readu8(pixels.data, at + 1)
					blue, alpha = readu8(pixels.data, at + 2), readu8(pixels.data, at + 3)
				end
			end
			local much = mix[4]
			r = (r + (mix[1] - r) * much) * (p * a.r + q * b.r + s * c.r)
			g = (g + (mix[2] - g) * much) * (p * a.g + q * b.g + s * c.g)
			blue = (blue + (mix[3] - blue) * much) * (p * a.b + q * b.b + s * c.b)
			local own = alpha / 255 * (p * a.a + q * b.a + s * c.a)
			local at, rest = (row * width + column) * 12, if adds then 1 else 1 - own
			writef32(data, at, math.min(255, readf32(data, at) * rest + r * own))
			writef32(data, at + 4, math.min(255, readf32(data, at + 4) * rest + g * own))
			writef32(data, at + 8, math.min(255, readf32(data, at + 8) * rest + blue * own))
		end
	end
end

function batch.draw(list: any, view: paint.View, pixelsOf: (name: string) -> paint.Pixels?): paint.Picture
	local picture = { width = view.width, height = view.height, data = buffer.create(view.width * view.height * 12) }
	local scale = view.scale
	local left, top = view.x - view.width / scale / 2, view.y + view.height / scale / 2
	for i = 0, list.count - 1 do
		local kind = list:kind(i)
		assert(kind == list.SPRITE or kind == list.QUAD, "batch: only sprites and quads")
		local texture = list:source(i)
		local white = texture == nil or texture.name == "white"
		local pixels = if white then nil else pixelsOf(texture.name)
		assert(white or pixels ~= nil, `batch: no picture of {if white then "" else texture.name}`)
		local corners: { Corner } = {}
		for n = 0, 3 do
			local x, y, color, u, v = list:corner(i, n)
			local r, g, b, a = list.components(color)
			corners[n + 1] = {
				x = (x - left) * scale,
				y = (top - y) * scale,
				u = u,
				v = v,
				r = r / 255,
				g = g / 255,
				b = b / 255,
				a = math.min(1, a / 255),
			}
		end
		-- What is thinner than a pixel covers a part of one, as paint has it, and not only those whose middle is on it.
		for _, side in { { 1, 2, 4, 3 }, { 1, 4, 2, 3 } } do
			local a, b, c, d = corners[side[1]], corners[side[2]], corners[side[3]], corners[side[4]]
			local dx, dy = b.x - a.x, b.y - a.y
			local size = math.sqrt(dx * dx + dy * dy)
			if size < 1 and size > 1e-6 then
				local more = (1 / size - 1) / 2
				for _, pair in { { a, b }, { c, d } } do
					local one, two = pair[1], pair[2]
					local wide, high = (two.x - one.x) * more, (two.y - one.y) * more
					one.x -= wide
					one.y -= high
					two.x += wide
					two.y += high
				end
				for _, corner in corners do
					corner.a *= size
				end
			end
		end
		local mr, mg, mb, ma = list.components(list:mixColor(i))
		local mix = { mr, mg, mb, math.min(1, ma / 255) }
		-- Smoothed where it is shown larger than it is, as paint has it.
		local smooth = false
		if pixels ~= nil then
			local one, two = corners[2], corners[3]
			local wide = math.abs(two.u - one.u) + math.abs(two.v - one.v)
			smooth = math.sqrt((two.x - one.x) ^ 2 + (two.y - one.y) ^ 2) > wide * pixels.width * 1.4
		end
		local blend = list:blend(i)
		local adds = blend ~= nil and blend.name == "additive"
		triangle(picture, { corners[1], corners[2], corners[3] }, texture, pixels, smooth, mix, adds, false)
		triangle(picture, { corners[3], corners[4], corners[1] }, texture, pixels, smooth, mix, adds, true)
	end
	return picture
end

return batch
