--!strict
-- Rodustry: original file (GPL-3.0).
-- The things (items.luau) that upstream's sprite batch draws of a draw list on the screen: each sprite and quad through the projection and the
-- transform that are set, cut to the scissor, its texture's color toward the mix color and times its own (SpriteBatch.createShader).
--
-- Two things are as the client has them, and nobody sees them: what is thinner than a pixel is a pixel wide, where OpenGL shows such a line or
-- not, as it happens to lie, and what isn't turned has its edges on whole pixels, where OpenGL shows an image between two of them softer.
-- What is drawn into a buffer isn't looked at: its image is the client's own.
--
--   listed.items(list, width, height, find)     and the names of the steps that it knows nothing of
local HostFonts = require("../../src/view/HostFonts") :: any
local items = require("./items")
local paint = require("./paint")

local listed = {}

export type Find = {
	-- A texture's pixels, and where in them its own left top corner is and how large it is.
	texture: (texture: any) -> (paint.Pixels?, number, number, number, number),
	letter: (text: string) -> paint.Pixels?,
}

type Transform = { number }

local SAME: Transform = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }

type State = {
	width: number,
	height: number,
	projection: Transform,
	clip: { number }?,
	find: Find,
	out: { items.Item },
	unknown: { [string]: number },
	-- How deep in a buffer that isn't the screen.
	buffers: number,
}

local function unlike(a: number, b: number): boolean
	return math.abs(a - b) > 1e-4
end

-- One corner of a quad: its place, its color from 0 to 1, and the pixel of its image.
type Corner = { x: number, y: number, r: number, g: number, b: number, a: number, u: number, v: number }

local function add(state: State, item: any, a: Corner, b: Corner, c: Corner, half: boolean)
	local new = table.clone(item)
	new.x, new.y, new.half = a.x, a.y, half
	new.sx, new.sy, new.tx, new.ty = b.x - a.x, b.y - a.y, c.x - a.x, c.y - a.y
	new.u, new.v = a.u, a.v
	new.us, new.vs, new.ut, new.vt = b.u - a.u, b.v - a.v, c.u - a.u, c.v - a.v
	new.r, new.g, new.b, new.a = a.r, a.g, a.b, a.a
	if half then
		new.shades = {
			b.r - a.r,
			b.g - a.g,
			b.b - a.b,
			b.a - a.a,
			c.r - a.r,
			c.g - a.g,
			c.b - a.b,
			c.a - a.a,
		}
	end
	table.insert(state.out, new)
end

-- Makes a side that is shorter than a pixel one long, around its middle.
local function widen(a: Corner, b: Corner, c: Corner, d: Corner)
	for _, pair in { { a, b, c, d }, { a, d, b, c } } do
		local one, two, three, four = pair[1], pair[2], pair[3], pair[4]
		local dx, dy = (two.x - one.x + three.x - four.x) / 2, (two.y - one.y + three.y - four.y) / 2
		if pair[2] == d then
			-- From a to d, and from b to c.
			dx, dy = (d.x - a.x + c.x - b.x) / 2, (d.y - a.y + c.y - b.y) / 2
		end
		local size = math.sqrt(dx * dx + dy * dy)
		if size < 1 and size > 1e-3 then
			local more = (1 / size - 1) / 2
			local wide, high = dx * more, dy * more
			local near, far = if pair[2] == d then { a, b } else { a, d }, if pair[2] == d then { d, c } else { b, c }
			for _, corner in near do
				corner.x -= wide
				corner.y -= high
			end
			for _, corner in far do
				corner.x += wide
				corner.y += high
			end
		end
	end
end

local function draw(state: State, list: any, i: number, m: Transform)
	local texture, pixmap = list:source(i), list:image(i)
	local corners: { Corner } = {}
	local mr, mg, mb, ma = list.components(list:mixColor(i))
	local blend = list:blend(i)
	local seen = false
	local us, vs = {}, {}
	for n = 0, 3 do
		local x, y, color, u, v = list:corner(i, n)
		x, y = m[1] * x + m[4] * y + m[7], m[2] * x + m[5] * y + m[8]
		if x ~= x or y ~= y or math.abs(x) == math.huge or math.abs(y) == math.huge then
			return
		end
		local r, g, b, a = list.components(color)
		seen = seen or a > 0
		us[n + 1], vs[n + 1] = u, v
		corners[n + 1] = { x = x, y = y, r = r / 255, g = g / 255, b = b / 255, a = math.min(1, a / 255), u = u, v = v }
	end
	if not seen then
		return
	end
	local item: any = {
		name = "",
		pixels = nil,
		repeats = false,
		mix = if ma > 0 then { mr / 255, mg / 255, mb / 255, math.min(1, ma / 255) } else nil,
		adds = blend ~= nil and blend.name == "additive",
		clip = state.clip,
	}
	local one, two, three, four = corners[1], corners[2], corners[3], corners[4]
	local plain = us[1] == us[3] or vs[1] == vs[3]
	if texture ~= nil and texture.name == "white" then
		plain = true
	end
	if not plain then
		local minU, maxU = math.min(us[1], us[3]), math.max(us[1], us[3])
		local minV, maxV = math.min(vs[1], vs[3]), math.max(vs[1], vs[3])
		local code, region = HostFonts.find(texture, minU, minV, maxU, maxV)
		if code == 32 then
			return
		elseif code ~= nil then
			local images = texture.font.face.images
			local image = if images ~= nil then images(code) else nil
			if image == nil then
				local text = if code == 0 then "□" else utf8.char(code)
				item.name, item.pixels = `"{text}"`, state.find.letter(text)
			else
				item.name = image
				local pixels, left, top, wide, high = state.find.texture({ name = image })
				item.pixels = pixels
				-- As high as it is wide, in the middle of the line, and whole.
				local width, height = math.abs(three.x - one.x), math.abs(three.y - one.y)
				local less = math.max(0, height - width) / 2
				one.y -= less
				four.y -= less
				two.y += less
				three.y += less
				if pixels ~= nil then
					local size = math.min(width / wide, (height - less * 2) / high)
					local overX, overY = (width - wide * size) / 2, (height - less * 2 - high * size) / 2
					one.x += overX
					two.x += overX
					three.x -= overX
					four.x -= overX
					one.y -= overY
					four.y -= overY
					two.y += overY
					three.y += overY
				end
				for _, corner in corners do
					corner.u = left + (corner.u - minU) / (maxU - minU) * wide
					corner.v = top + (corner.v - minV) / (maxV - minV) * high
				end
			end
			if image == nil and item.pixels ~= nil then
				local pixels = item.pixels :: paint.Pixels
				for _, corner in corners do
					corner.u = (corner.u - minU) / (maxU - minU) * pixels.width
					corner.v = (corner.v - minV) / (maxV - minV) * pixels.height
				end
			end
		else
			local source = texture
			if region ~= nil then
				source = region.texture
				for _, corner in corners do
					corner.u = region.u + (corner.u - minU) / (maxU - minU) * (region.u2 - region.u)
					corner.v = region.v + (corner.v - minV) / (maxV - minV) * (region.v2 - region.v)
				end
			end
			if source == nil then
				source = { name = "error" }
			end
			item.name = source.name or "a texture"
			local pixels, left, top, wide, high
			if pixmap ~= nil then
				pixels = { width = pixmap.width, height = pixmap.height, data = pixmap.pixels }
				left, top, wide, high = 0, 0, pixmap.width, pixmap.height
			else
				pixels, left, top, wide, high = state.find.texture(source)
			end
			if source.name == "framebuffer" then
				-- Its texture coordinates go up.
				for _, corner in corners do
					corner.v = 1 - corner.v
				end
			end
			if pixels == nil then
				local key = `no picture of {source.name}`
				state.unknown[key] = (state.unknown[key] or 0) + 1
				return
			end
			item.pixels = pixels
			local across = source.uWrap
			item.repeats = across ~= nil
				and across.name ~= "clampToEdge"
				and (minU < -1e-6 or maxU > 1 + 1e-6 or minV < -1e-6 or maxV > 1 + 1e-6)
			for _, corner in corners do
				corner.u, corner.v = left + corner.u * wide, top + corner.v * high
			end
		end
	else
		item.name = "Frame"
	end
	widen(one, two, three, four)
	if
		math.abs(one.x - two.x) < 1e-3
		and math.abs(three.x - four.x) < 1e-3
		and math.abs(one.y - four.y) < 1e-3
		and math.abs(two.y - three.y) < 1e-3
	then
		for _, corner in corners do
			corner.x = math.round(corner.x)
			-- The client counts from the bottom.
			corner.y = math.round(corner.y - state.height) + state.height
		end
	end
	local same = true
	for n = 2, 4 do
		local corner = corners[n]
		same = same
			and not (
				unlike(corner.r, one.r)
				or unlike(corner.g, one.g)
				or unlike(corner.b, one.b)
				or unlike(corner.a, one.a)
			)
	end
	-- Its corners are the bottom left, the top left, the top right and the bottom right.
	local straight = math.abs(one.x + three.x - two.x - four.x) < 0.01
		and math.abs(one.y + three.y - two.y - four.y) < 0.01
	if same and straight then
		add(state, item, two, three, one, false)
	else
		add(state, item, two, three, one, true)
		add(state, item, four, one, three, true)
	end
end

local function after(a: Transform, b: Transform): Transform
	local out = {}
	for column = 0, 2 do
		for row = 0, 2 do
			out[column * 3 + row + 1] = a[row + 1] * b[column * 3 + 1]
				+ a[row + 4] * b[column * 3 + 2]
				+ a[row + 7] * b[column * 3 + 3]
		end
	end
	return out
end

-- From a projection's -1 to 1 to pixels, y down.
local function project(state: State, val: Transform): Transform
	local wide, high = state.width / 2, state.height / 2
	return after({ wide, 0, 0, 0, -high, 0, wide, high, 1 }, val)
end

local function run(state: State, list: any, outer: Transform)
	local inner = SAME
	local projection = outer
	local all = after(projection, inner)
	for i = 0, list.count - 1 do
		local kind, source = list:kind(i), list:source(i)
		if kind == list.SPRITE or kind == list.QUAD then
			if state.buffers == 0 then
				draw(state, list, i, all)
			end
		elseif kind == list.PROJECTION then
			projection = project(state, source.val)
			all = after(projection, inner)
		elseif kind == list.TRANSFORM then
			inner = source.val
			all = after(projection, inner)
		elseif kind == list.CALL and source.name == "scissor" then
			state.clip = if source.x == nil
				then nil
				else {
					source.x,
					state.height - source.y - source.height,
					source.x + source.width,
					state.height - source.y,
				}
		elseif kind == list.CALL and source.name == "bufferBegin" then
			state.buffers += 1
		elseif kind == list.CALL and source.name == "bufferEnd" then
			state.buffers -= 1
		elseif state.buffers > 0 then
			continue
		elseif kind == list.CALL and source.name == "list" then
			run(state, source.list, all)
		else
			local key = if kind == list.CALL then `step {source.name}` else `kind {kind}`
			state.unknown[key] = (state.unknown[key] or 0) + 1
		end
	end
end

function listed.items(list: any, width: number, height: number, find: Find): ({ items.Item }, { [string]: number })
	local state: State = {
		width = width,
		height = height,
		projection = SAME,
		clip = nil,
		find = find,
		out = {},
		unknown = {},
		buffers = 0,
	}
	run(state, list, { 1, 0, 0, 0, -1, 0, 0, height, 1 })
	return state.out, state.unknown
end

return listed
