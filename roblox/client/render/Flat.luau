--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- What is drawn over the planets in their 3D space, as draws on the flat screen: the lines between sectors, the shapes of
-- VertexBatch3D and the sprites of PlaneBatch3D. It goes into a draw list (src/view/DrawList), which SpriteFrame shows as
-- it does any other.
--
-- What a planet hides, by its size as a ball, is left out whole, by its middle. A sprite on a plane in space is turned and
-- sized as it is on the screen, but not sheared.
local Eye = require("./Eye")
local Shapes = require("./Shapes")

local Flat = {}

-- A body that hides what is behind it.
export type Ball = { x: number, y: number, z: number, radius: number }

-- How what is seen goes on the screen.
export type View = {
	eye: Eye.Eye,
	balls: { Ball },
	-- The box of the screen, in the list's units.
	left: number,
	bottom: number,
	width: number,
	height: number,
	-- Whether only the triangles that face the camera are drawn.
	culls: boolean,
	-- What the meshes with texture coordinates show.
	texture: any,
	-- Whether the camera goes by so much from frame to frame that nobody sees how a short line fades.
	moves: boolean?,
	-- What takes the sectors that are filled (Fills), if anything does.
	fills: Fills?,
	-- The sides of sectors (Planet.drawBorders), which are down from what is filled, until Flat.walls: for each
	-- of a triangle's corners, its place and its color.
	walls: { number }?,
}

export type Fills = {
	add: (
		self: any,
		ax: number,
		ay: number,
		bx: number,
		by: number,
		cx: number,
		cy: number,
		color: number,
		under: boolean?
	) -> (),
	covers: (self: any, x: number, y: number) -> boolean,
}

-- OpenGL's.
local LINES, LINE_LOOP, LINE_STRIP, TRIANGLES, TRIANGLE_STRIP = 1, 2, 3, 4, 5
-- How wide a line is, in the list's units.
local LINE = 1
-- What is nearer to the camera than this isn't drawn.
local NEAR = 0.01
-- Below this alpha, of 255, nothing shows.
local FAINT = 2
-- By how much two distances from the middle of a planet, squared, differ if one is below another, and along a side of a
-- sector.
local LOWER, STEEP = 1e-3, 0.1

local abs, sqrt = math.abs, math.sqrt
local readf32, readu32, readu8 = buffer.readf32, buffer.readu32, buffer.readu8

local WHITE = { name = "white" }
local word = buffer.create(4)

local function float(color: number): number
	-- As upstream packs one: with every bit of its alpha it could be no number at all.
	buffer.writeu32(word, 0, bit32.band(color, 0xfeffffff))
	return readf32(word, 0)
end

-- A point, where it is on the screen. Reused.
type Point = { sx: number, sy: number, w: number, x: number, y: number, z: number, color: number }

local function point(): Point
	return { sx = 0, sy = 0, w = 0, x = 0, y = 0, z = 0, color = 0 }
end

local points: { Point } = {}
for _ = 1, 6 do
	table.insert(points, point())
end

local quad = table.create(24, 0)

-- An element of a mesh's step, from 0, into a point: through u_trans, if there is one, and u_proj.
local function read(step: any, view: View, n: number, into: Point)
	local data, indices = step.vertices, step.indices
	local i = step.offset + n
	local at = (if indices ~= nil then buffer.readu16(indices, i * 2) else i) * step.mesh.vertexSize
	local x, y, z = readf32(data, at), readf32(data, at + 4), readf32(data, at + 8)
	local uniforms = step.shader.uniforms
	local sx, sy, w = Eye.project(uniforms.u_proj, x, y, z)
	into.sx = view.left + (sx + 1) / 2 * view.width
	into.sy = view.bottom + (sy + 1) / 2 * view.height
	into.w = w
	into.x, into.y, into.z = Eye.point(view.eye, sx, sy, w)
	into.color = readu32(data, at + 12)
end

-- The same as it was read into another point.
local function copy(from: Point, into: Point)
	into.sx, into.sy, into.w, into.color = from.sx, from.sy, from.w, from.color
	into.x, into.y, into.z = from.x, from.y, from.z
end

-- Whether two of a mesh's elements, from 0, are the same vertex by all they have.
local function alike(step: any, n: number, other: number): boolean
	local data, indices, size = step.vertices, step.indices, step.mesh.vertexSize
	local i, j = step.offset + n, step.offset + other
	if indices ~= nil then
		i, j = buffer.readu16(indices, i * 2), buffer.readu16(indices, j * 2)
	end
	for byte = 0, 12, 4 do
		if readu32(data, i * size + byte) ~= readu32(data, j * size + byte) then
			return false
		end
	end
	return true
end

-- Whether the middle of the first count points is on the screen and nothing hides it.
local function seen(view: View, count: number): boolean
	local x, y, z = 0, 0, 0
	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for n = 1, count do
		local p = points[n]
		if p.w < NEAR then
			return false
		end
		x += p.x / count
		y += p.y / count
		z += p.z / count
		minX, maxX = math.min(minX, p.sx), math.max(maxX, p.sx)
		minY, maxY = math.min(minY, p.sy), math.max(maxY, p.sy)
	end
	if maxX < view.left or minX > view.left + view.width or maxY < view.bottom or minY > view.bottom + view.height then
		return false
	end
	for _, ball in view.balls do
		if Eye.hidden(view.eye, x, y, z, ball.x, ball.y, ball.z, ball.radius) then
			return false
		end
	end
	return true
end

local function corner(n: number, x: number, y: number, color: number)
	local at = (n - 1) * 6
	quad[at + 1], quad[at + 2], quad[at + 3] = x, y, color
	-- One place of the texture, everywhere: a plain color. And no mix color.
	quad[at + 4], quad[at + 5], quad[at + 6] = 0.5, 0.5, 0
end

local function line(list: any, a: Point, b: Point, width: number)
	local dx, dy = b.sx - a.sx, b.sy - a.sy
	local length = sqrt(dx * dx + dy * dy)
	if length < 1e-3 then
		return
	end
	local px, py = -dy / length * width / 2, dx / length * width / 2
	local first, second = float(a.color), float(b.color)
	corner(1, a.sx - px, a.sy - py, first)
	corner(2, a.sx + px, a.sy + py, first)
	corner(3, b.sx + px, b.sy + py, second)
	corner(4, b.sx - px, b.sy - py, second)
	list:drawVertices(WHITE, quad, 0, 24)
end

-- The color between two.
local function middle(a: number, b: number): number
	return bit32.band(bit32.rshift(a, 1), 0x7f7f7f7f) + bit32.band(bit32.rshift(b, 1), 0x7f7f7f7f)
end

-- The lines between a planet's sectors: planetgrid.frag shows them near the mouse, and fainter the farther they are.
function Flat.grid(list: any, view: View, step: any)
	local data, size, uniforms = step.vertices, step.mesh.vertexSize, step.shader.uniforms
	local mouse, proj, trans = uniforms.u_mouse, uniforms.u_proj, uniforms.u_trans
	local mx, my, mz = mouse[1], mouse[2], mouse[3]
	local a, b = points[1], points[2]
	for i = step.offset, step.offset + step.count - 2, 2 do
		local at = i * size
		local dx, dy, dz = readf32(data, at) - mx, readf32(data, at + 4) - my, readf32(data, at + 8) - mz
		if dx * dx + dy * dy + dz * dz >= 1 then
			continue
		end
		for n = 0, 1 do
			local from, into = at + n * size, if n == 0 then a else b
			local x, y, z = readf32(data, from), readf32(data, from + 4), readf32(data, from + 8)
			local left = math.max(0, 1 - sqrt((x - mx) ^ 2 + (y - my) ^ 2 + (z - mz) ^ 2))
			local color = 0
			for byte = 0, 3 do
				color += bit32.lshift(readu8(data, from + 12 + byte) * left // 1, byte * 8)
			end
			into.color = color
			into.x = trans[1] * x + trans[5] * y + trans[9] * z + trans[13]
			into.y = trans[2] * x + trans[6] * y + trans[10] * z + trans[14]
			into.z = trans[3] * x + trans[7] * y + trans[11] * z + trans[15]
			local sx, sy, w = Eye.project(proj, into.x, into.y, into.z)
			into.sx = view.left + (sx + 1) / 2 * view.width
			into.sy = view.bottom + (sy + 1) / 2 * view.height
			into.w = w
		end
		if bit32.rshift(a.color, 24) + bit32.rshift(b.color, 24) > FAINT * 2 and seen(view, 2) then
			if view.moves then
				-- Its ends differ by a tenth at most. A line that runs from one color to another is a UIGradient on the screen, and there are
				-- 300 of them, which would all be told another in each frame.
				a.color = middle(a.color, b.color)
				b.color = a.color
			end
			line(list, a, b, LINE)
		end
	end
end

local function facing(a: Point, b: Point, c: Point): number
	return (b.sx - a.sx) * (c.sy - a.sy) - (b.sy - a.sy) * (c.sx - a.sx)
end

local function same(a: Point, b: Point): boolean
	return abs(a.sx - b.sx) < 1e-3 and abs(a.sy - b.sy) < 1e-3 and a.color == b.color
end

-- Which of the second triangle's points (4 to 6) isn't in the first, if only one isn't, and which of the first's isn't in
-- the second.
local function apart(): (number?, number?)
	local other: number?, own: number? = nil, nil
	for n = 4, 6 do
		if not (same(points[n], points[1]) or same(points[n], points[2]) or same(points[n], points[3])) then
			if other ~= nil then
				return nil, nil
			end
			other = n
		end
	end
	for n = 1, 3 do
		if not (same(points[n], points[4]) or same(points[n], points[5]) or same(points[n], points[6])) then
			if own ~= nil then
				return nil, nil
			end
			own = n
		end
	end
	return other, own
end

local function triangle(list: any, a: Point, b: Point, c: Point)
	corner(1, a.sx, a.sy, float(a.color))
	corner(2, b.sx, b.sy, float(b.color))
	corner(3, c.sx, c.sy, float(c.color))
	corner(4, c.sx, c.sy, float(c.color))
	list:drawVertices(WHITE, quad, 0, 24)
end

-- Whether two triangles of a step, by their first elements, end in the same point: as those of one fan do, whose last
-- one is its middle (Planet.fill).
local function fan(step: any, n: number, other: number): boolean
	return other >= 0 and other + 3 <= step.count and alike(step, n + 2, other + 2)
end

-- How far a triangle's element is from the middle of its planet, squared.
local function high(step: any, n: number): number
	local data, indices = step.vertices, step.indices
	local i = step.offset + n
	local at = (if indices ~= nil then buffer.readu16(indices, i * 2) else i) * step.mesh.vertexSize
	return readf32(data, at) ^ 2 + readf32(data, at + 4) ^ 2 + readf32(data, at + 8) ^ 2
end

local function triangles(list: any, view: View, step: any)
	local n, fills, highest = 0, view.fills, 0
	-- Of the last sector, where its middle is.
	local sx, w, under = nil :: number?, nil :: number?, false
	-- From which element on the three points were read last. In a fan, the next triangle has two of them too.
	local from = -1
	while n + 3 <= step.count do
		if from == n - 3 and from >= 0 and alike(step, n, n - 2) and alike(step, n + 2, n - 1) then
			copy(points[2], points[1])
			read(step, view, n + 1, points[2])
		else
			for k = 1, 3 do
				read(step, view, n + k - 1, points[k])
			end
		end
		from = n
		local a, b, c = points[1], points[2], points[3]
		if view.culls and facing(a, b, c) <= 0 then
			n += 3
			continue
		end
		if
			fills ~= nil
			and a.color == c.color
			and b.color == c.color
			and (fan(step, n, n + 3) or fan(step, n, n - 3))
		then
			-- What is nearer to the planet's middle comes last there, and OpenGL has it hidden: the sector under the mouse,
			-- if it is dark already (PlanetDialog.renderSectors).
			if c.sx ~= sx or c.w ~= w then
				local at = high(step, n + 2)
				sx, w, under, highest = c.sx, c.w, at < highest - LOWER, math.max(highest, at)
			end
			if seen(view, 3) then
				fills:add(a.sx, a.sy, b.sx, b.sy, c.sx, c.sy, c.color, under)
			end
			n += 3
			continue
		end
		local walls = view.walls
		if
			walls ~= nil
			and abs(high(step, n) - high(step, n + 2)) + abs(high(step, n + 1) - high(step, n + 2)) > STEEP
		then
			if seen(view, 3) then
				for k = 1, 3 do
					table.insert(walls, points[k].sx)
					table.insert(walls, points[k].sy)
					table.insert(walls, points[k].color)
				end
			end
			n += 3
			continue
		end
		-- Two that share a side may be one strip, which is a rectangle in place of four right triangles.
		if n + 6 <= step.count then
			for k = 4, 6 do
				read(step, view, n + k - 1, points[k])
			end
			local other, own = apart()
			if other ~= nil and own ~= nil and facing(points[4], points[5], points[6]) * facing(a, b, c) > 0 then
				local first, last = points[own % 3 + 1], points[(own + 1) % 3 + 1]
				local p, q = points[own], points[other]
				if
					p.w >= NEAR
					and (
						Shapes.rect(p.sx, p.sy, first.sx, first.sy, q.sx, q.sy, last.sx, last.sy) ~= nil
						or Shapes.strip(p.sx, p.sy, first.sx, first.sy, q.sx, q.sy, last.sx, last.sy) ~= nil
					)
				then
					if seen(view, 6) then
						corner(1, p.sx, p.sy, float(p.color))
						corner(2, first.sx, first.sy, float(first.color))
						corner(3, q.sx, q.sy, float(q.color))
						corner(4, last.sx, last.sy, float(last.color))
						list:drawVertices(WHITE, quad, 0, 24)
					end
					n += 6
					continue
				end
			end
		end
		if seen(view, 3) then
			triangle(list, a, b, c)
		end
		n += 3
	end
end

-- Draws the sides of sectors once the sectors are filled (Fills.finish): a filled one hides what is down from it.
function Flat.walls(list: any, view: View)
	local walls, fills = view.walls, view.fills
	if walls == nil or fills == nil then
		return
	end
	local a, b, c = points[1], points[2], points[3]
	for at = 0, #walls - 9, 9 do
		for k = 1, 3 do
			local p, from = points[k], at + k * 3 - 3
			p.sx, p.sy, p.color = walls[from + 1], walls[from + 2], walls[from + 3]
		end
		if not fills:covers((a.sx + b.sx + c.sx) / 3, (a.sy + b.sy + c.sy) / 3) then
			triangle(list, a, b, c)
		end
	end
end

-- PlaneBatch3D's: six points to a sprite.
local region: any = { texture = nil, u = 0, v = 0, u2 = 0, v2 = 0 }

local function sprites(list: any, view: View, step: any)
	local data, size, texture = step.vertices, step.mesh.vertexSize, view.texture
	for n = 0, step.count - 6, 6 do
		for k = 1, 6 do
			read(step, view, n + k - 1, points[k])
		end
		if (view.culls and facing(points[1], points[2], points[3]) <= 0) or not seen(view, 6) then
			continue
		end
		-- Its corners, as DrawList has them, from the order draw or drawVertices puts them in.
		local one, two, three, four = 2, 1, 3, 4
		if same(points[5], points[1]) then
			one, two, three, four = 1, 3, 2, 6
		end
		local a, b, c, d = points[one], points[two], points[three], points[four]
		local function coordinates(k: number): (number, number)
			local at = (step.offset + n + k - 1) * size + 16
			return readf32(data, at), readf32(data, at + 4)
		end
		local u, v = coordinates(one)
		local u2, v2 = coordinates(three)
		if texture == nil or u == u2 or v == v2 then
			corner(1, a.sx, a.sy, float(a.color))
			corner(2, b.sx, b.sy, float(b.color))
			corner(3, c.sx, c.sy, float(c.color))
			corner(4, d.sx, d.sy, float(d.color))
			list:drawVertices(WHITE, quad, 0, 24)
			continue
		end
		-- Along its bottom and top, and up its sides.
		local ax, ay = (d.sx - a.sx + c.sx - b.sx) / 2, (d.sy - a.sy + c.sy - b.sy) / 2
		local ux, uy = (b.sx - a.sx + c.sx - d.sx) / 2, (b.sy - a.sy + c.sy - d.sy) / 2
		local width = sqrt(ax * ax + ay * ay)
		if width < 1e-3 then
			continue
		end
		local height = (ax * uy - ay * ux) / width
		region.texture = texture
		region.u, region.v, region.u2, region.v2 = u, v2, u2, v
		list.colorPacked = float(a.color)
		local x, y = (a.sx + b.sx + c.sx + d.sx) / 4, (a.sy + b.sy + c.sy + d.sy) / 4
		list:draw(
			region,
			x - width / 2,
			y - height / 2,
			width / 2,
			height / 2,
			width,
			height,
			math.deg(math.atan2(ay, ax))
		)
	end
end

-- A ribbon in space (Planet.drawArcLine), two points of its edges after two: a line as wide as it is seen for each piece.
local function ribbon(list: any, view: View, step: any)
	local a, b, c, d = points[1], points[2], points[3], points[4]
	for n = 0, step.count - 4, 2 do
		for k = 1, 4 do
			read(step, view, n + k - 1, points[k])
		end
		if
			bit32.rshift(a.color, 24) + bit32.rshift(c.color, 24) <= FAINT * 2
			or (view.culls and facing(a, b, c) <= 0)
			or not seen(view, 4)
		then
			continue
		end
		local dx, dy = (c.sx + d.sx - a.sx - b.sx) / 2, (c.sy + d.sy - a.sy - b.sy) / 2
		local length = sqrt(dx * dx + dy * dy)
		if length < 1e-3 then
			continue
		end
		-- As far as its edges are apart, square to its way.
		local wide = abs((b.sx - a.sx + d.sx - c.sx) * dy - (b.sy - a.sy + d.sy - c.sy) * dx) / 2 / length
		a.sx, a.sy = (a.sx + b.sx) / 2, (a.sy + b.sy) / 2
		c.sx, c.sy = (c.sx + d.sx) / 2, (c.sy + d.sy) / 2
		line(list, a, c, wide)
	end
end

-- Any other mesh, of points with a color each.
function Flat.mesh(list: any, view: View, step: any)
	local kind, count = step.primitive, step.count
	if kind == TRIANGLES then
		if step.mesh.vertexSize > 16 then
			sprites(list, view, step)
		else
			triangles(list, view, step)
		end
		return
	elseif kind == TRIANGLE_STRIP then
		ribbon(list, view, step)
		return
	end
	if kind ~= LINES and kind ~= LINE_LOOP and kind ~= LINE_STRIP then
		return
	end
	local a, b = points[1], points[2]
	for n = 0, if kind == LINE_LOOP then count - 1 else count - 2, if kind == LINES then 2 else 1 do
		read(step, view, n, a)
		read(step, view, (n + 1) % count, b)
		if bit32.rshift(a.color, 24) + bit32.rshift(b.color, 24) > FAINT * 2 and seen(view, 2) then
			line(list, a, b, LINE)
		end
	end
end

return Flat
