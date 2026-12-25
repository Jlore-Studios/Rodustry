--!strict
-- Rodustry: original file (GPL-3.0).
-- What was drawn into the frame buffers that keep a pixel for each tile: the shadows, the darkness and the fog. It is read from each
-- finished list (src/view/DrawList), as a host paints them, and holds the color of each pixel.
local DrawList = require("../../src/view/DrawList") :: any
local Vars = require("../../src/core/Vars") :: any

type Painted = { width: number, height: number, pixels: buffer }

local painted = {}
painted.__index = painted

function painted.new(): any
	-- By buffer, for as long as there is one.
	return setmetatable({ known = setmetatable({}, { __mode = "k" }) :: any }, painted)
end

-- Whether a buffer has a pixel for each tile, and is no picture of the screen.
local function ofWorld(to: any): boolean
	local world = Vars.world
	return to:getWidth() == math.max(world:width(), 2) and to:getHeight() == math.max(world:height(), 2)
end

local function pack(color: any): number
	local function byte(value: number): number
		return math.clamp(math.floor(value * 255 + 0.5), 0, 255)
	end
	return byte(color.r) + byte(color.g) * 256 + byte(color.b) * 65536
end

local function put(to: Painted, x: number, y: number, color: number)
	if x >= 0 and y >= 0 and x < to.width and y < to.height then
		buffer.writeu32(to.pixels, (y * to.width + x) * 4, color)
	end
end

-- A convex shape of four corners, two of which may be one: row by row, the pixels whose middles are in it.
local function fill(to: Painted, xs: { number }, ys: { number }, color: number)
	local area = 0
	for n = 1, 4 do
		local m = n % 4 + 1
		area += xs[n] * ys[m] - xs[m] * ys[n]
	end
	if math.abs(area) < 1e-6 then
		return
	end
	local turn = if area > 0 then 1 else -1
	local first, last = math.floor(math.min(table.unpack(ys))), math.ceil(math.max(table.unpack(ys)))
	for py = math.max(first, 0), math.min(last, to.height - 1) do
		local left, right = 0, to.width - 1
		for n = 1, 4 do
			local m = n % 4 + 1
			local dx, dy = (xs[m] - xs[n]) * turn, (ys[m] - ys[n]) * turn
			local up = dx * (py + 0.5 - ys[n])
			if dy > 1e-9 then
				right = math.min(right, math.floor(xs[n] + up / dy - 0.5 + 1e-6))
			elseif dy < -1e-9 then
				left = math.max(left, math.ceil(xs[n] + up / dy - 0.5 - 1e-6))
			elseif up < -1e-6 then
				right = -1
			end
		end
		for px = left, right do
			buffer.writeu32(to.pixels, (py * to.width + px) * 4, color)
		end
	end
end

function painted.read(self: any, list: any)
	local stack: { Painted | false } = {}
	local depth = 0
	for i = 0, list.count - 1 do
		local kind = list:kind(i)
		if kind == DrawList.CALL then
			local step = list:source(i)
			if step.name == "bufferBegin" then
				depth += 1
				local one: Painted? = nil
				if ofWorld(step.buffer) then
					one = self.known[step.buffer]
					local width, height = step.buffer:getWidth(), step.buffer:getHeight()
					if one == nil or one.width ~= width or one.height ~= height then
						one = { width = width, height = height, pixels = buffer.create(width * height * 4) }
						self.known[step.buffer] = one
					end
					if step.clear ~= nil then
						local color = pack(step.clear)
						for n = 0, width * height - 1 do
							buffer.writeu32((one :: Painted).pixels, n * 4, color)
						end
					end
				end
				stack[depth] = one or false
			elseif step.name == "bufferEnd" then
				depth -= 1
			end
			continue
		end
		local to = if depth > 0 then stack[depth] else nil
		if not to then
			continue
		end
		if kind == DrawList.SPRITE then
			local x, y, width, height = list:rect(i)
			local color = bit32.band(list:color(i), 0xffffff)
			for px = math.floor(x - width / 2 + 0.5), math.ceil(x + width / 2 - 0.5) - 1 do
				for py = math.floor(y - height / 2 + 0.5), math.ceil(y + height / 2 - 0.5) - 1 do
					put(to, px, py, color)
				end
			end
		elseif kind == DrawList.QUAD then
			local xs, ys = {}, {}
			local color = 0
			for n = 0, 3 do
				xs[n + 1], ys[n + 1], color = list:corner(i, n)
			end
			color = bit32.band(color, 0xffffff)
			fill(to, xs, ys, color)
		end
	end
end

local function differs(one: number, two: number): boolean
	return math.abs(bit32.band(one, 255) - bit32.band(two, 255)) > 3
end

local function text(of: any, x: number, y: number, one: number, two: number): string
	local tile = Vars.world:tile(x, y)
	local build = tile.build
	return `{of}: {x}, {y} ({tile:block().name}{if build ~= nil and not build.wasVisible then " unseen" else ""}): {bit32.band(
		one,
		255
	)}, from nothing {bit32.band(two, 255)}`
end

-- Holds one of this one's buffers to one of another's, but for the tiles that skip has.
function painted.compare(
	self: any,
	what: string,
	mine: any,
	others: any,
	theirs: any,
	out: { string },
	skip: (x: number, y: number) -> boolean
)
	local one: Painted, two: Painted = self.known[mine], others.known[theirs]
	if one == nil or two == nil or one.width ~= two.width or one.height ~= two.height then
		table.insert(out, `{what}: {if one == nil then "never drawn" else "of another size"}`)
		return
	end
	local wrong, first = 0, ""
	for n = 0, one.width * one.height - 1 do
		local a, b = buffer.readu32(one.pixels, n * 4), buffer.readu32(two.pixels, n * 4)
		if differs(a, b) and not skip(n % one.width, n // one.width) then
			wrong += 1
			if wrong == 1 then
				first = text(`{what}`, n % one.width, n // one.width, a, b)
			end
		end
	end
	if wrong > 0 then
		table.insert(out, `{first}, and {wrong - 1} more`)
	end
end

-- A patch of this many pixels is no work of edges: a circle that wasn't painted leaves a larger one.
local PATCH = 6

-- The same, but for a pixel at an edge: the fog is painted as circles, and what is known of it goes by tiles, as upstream. Where the edges of
-- several circles meet, a pixel or two are off within them, and in a long game there are many such places: so it goes by the largest patch.
function painted.blurred(self: any, what: string, mine: any, others: any, theirs: any, out: { string })
	local one: Painted, two: Painted = self.known[mine], others.known[theirs]
	if one == nil or two == nil then
		if one ~= two then
			table.insert(out, `{what}: never drawn`)
		end
		return
	end
	local wrong: { [number]: boolean }, all = {}, {}
	for x = 2, one.width - 3 do
		for y = 2, one.height - 3 do
			local a = buffer.readu32(one.pixels, (y * one.width + x) * 4)
			local b = buffer.readu32(two.pixels, (y * two.width + x) * 4)
			if not differs(a, b) then
				continue
			end
			local alike = true
			for dx = -1, 1 do
				for dy = -1, 1 do
					alike = alike and not differs(b, buffer.readu32(two.pixels, ((y + dy) * two.width + x + dx) * 4))
				end
			end
			if alike then
				wrong[y * one.width + x] = true
				table.insert(all, y * one.width + x)
			end
		end
	end
	local largest, first = 0, 0
	for _, at in all do
		if not wrong[at] then
			continue
		end
		wrong[at] = nil
		local patch = { at }
		for n = 1, math.huge do
			local from = patch[n]
			if from == nil then
				break
			end
			for dx = -1, 1 do
				for dy = -1, 1 do
					local to = from + dx + dy * one.width
					if wrong[to] then
						wrong[to] = nil
						table.insert(patch, to)
					end
				end
			end
		end
		if #patch > largest then
			largest, first = #patch, at
		end
	end
	if largest >= PATCH then
		local a, b = buffer.readu32(one.pixels, first * 4), buffer.readu32(two.pixels, first * 4)
		table.insert(
			out,
			`{text(what, first % one.width, first // one.width, a, b)}, and {largest - 1} more in one patch, {#all} in all`
		)
	end
end

return painted
