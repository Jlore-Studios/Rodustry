--!strict
-- Rodustry: original file (GPL-3.0).
-- What lies on a planet and over it (PlanetMarks): the sectors that are filled, outlined or have sides, the lines between them, the arcs and
-- the orbits, as a few meshes in the ViewportFrame of the planets (Scene). They stay where they are as the camera turns, so a turn tells
-- Roblox nothing of any of them, where each was a frame of its own that was moved, sized and turned.
--
--   local surface = Surface.new(pause, later)      later has a function run beside the frames, one after another
--   surface:begin()
--   surface:marks(renderer, step, view)            false if there can be no meshes: then they are to be drawn flat
--   surface:grid(step, view)                       the same for the lines (planetgrid)
--   surface:finish(frame)                          shows what was given since begin, and hides the rest
--   surface:settled()                              whether all of it is as it should be
--
-- Meshes are made once, while frames go by, and there is nothing to see of one until then.
--
-- Roblox takes in all of a mesh again when one color or one place of it is told, and that takes as long as the mesh is large: some
-- 10 ms for these. So a large mesh is told nothing while the camera moves, and as it stands one of them in one frame out of some
-- (view.may), with all there is to tell it. What fades is a part's Transparency, as all of the marks have the interface's alpha (marks.alpha).
-- And what comes and goes with the pointer, or has a color of its own that changes, is in small meshes: a few blocks (few), fewer for the
-- outlines that pulse (live), the arcs, and one for each sector with sides (Board).
--
-- How it differs from OpenGL:
--   - What is clear hides nothing here. So what a filled sector would hide is left out: a second fill under it, and each side of a sector
--     that is seen through one that is filled.
--   - Clear parts are drawn from the farthest to the nearest by their middles, which are all in the planet's. So each lies nearer to the
--     camera by a little (APART) and is smaller by as much, which looks the same.
--   - A line of a pixel is a strip in space, as wide as a pixel is where it lies. It is widened anew when the camera has come nearer or
--     gone further and rests. The lines near the pointer and the arcs' colors stand while the camera moves, too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PlanetMarks = require(
	ReplicatedStorage:WaitForChild("Rodustry")
		:WaitForChild("core")
		:WaitForChild("graphics")
		:WaitForChild("g3d")
		:WaitForChild("PlanetMarks")
) :: any

local Solid = require("./Solid")

local Surface = {}
Surface.__index = Surface

-- Scene's.
local STUDS = 4
-- A part must be a little clear for the alpha of its mesh's colors to count.
local CLEAR = 0.02
-- By how much of the way to the camera one mesh is nearer than the one under it.
local APART = 0.002
-- How many blocks a mesh has more than are needed as it's made, and how many corners are made before a frame gets to go by.
local SPARE, FEW, CORNERS_AT_ONCE = 4, 16, 1000
-- And how many may be in the small one before the large one is made anew.
local MOST_FEW = 40
-- For how many outlines that pulse there is a mesh of their own, which is told their colors in every frame. More of them are in the small one.
local LIVE = 4
-- In how many frames those are told their colors once where there are more. They stand while the camera moves.
local PULSES = 3
-- How wide a line of a pixel is, in pixels, and by how much of it that may be off.
local LINE, OFF = 0.9, 0.12
-- By how much of 255 a line's color near the pointer may be off, or one that a block has told (its alpha as if the interface had all of its).
local LEVELS, SHADES = 3, 3
-- How many frames are between two meshes that are told, for what is late, and for the lines near a pointer that moves.
local SOON, POINTED = 2, 4
-- In how many frames the arcs are told their colors once.
local ARCS = 3
-- In how many frames a sector's sides are looked at once while the map is turned, and by how much of a pixel one of their
-- corners may be off then and at rest.
local SIDES_MOVED, SIDES_OFF_MOVED, SIDES_OFF = 8, 0.75, 0.025
-- How many of the lines and of an orbit's points have their widths worked out in a frame.
local WIDENED = 200
-- An arc's points (PlanetRenderer.drawArc).
local ARC = 26

-- The layer of the sectors' sides, among the pools': under the outlines, whose edges they end at.
local SIDES = 1.75

local STRIDE = PlanetMarks.STRIDE
local FILL, BORDERS = PlanetMarks.FILL, PlanetMarks.BORDERS

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local word = buffer.create(4)

export type View = {
	-- The camera from the planet's middle, by the planet's axes and by the space's, in its units.
	x: number,
	y: number,
	z: number,
	eyeX: number,
	eyeY: number,
	eyeZ: number,
	-- The planet's matrix (Mat3D.val), and where the ViewportFrame has its zero.
	transform: { number },
	originX: number,
	originY: number,
	originZ: number,
	-- How large a pixel is at a distance of 1.
	pixel: number,
	-- Whether the camera moves.
	moves: boolean,
	-- Whether a large mesh may be told something now, so many frames after the last one that was.
	may: (frames: number) -> boolean,
}

-- A color as a float, as red, green, blue and alpha from 0 to 255. A float has lost the lowest bit of its alpha.
local function parts(color: number): (number, number, number, number)
	buffer.writef32(word, 0, color)
	return buffer.readu8(word, 0),
		buffer.readu8(word, 1),
		buffer.readu8(word, 2),
		floor(buffer.readu8(word, 3) * (255 / 254) + 0.5)
end

-- One mesh of equal blocks, each a few corners and the triangles between them.
type Pool = {
	corners: number,
	faces: { number },
	-- How many colors a block has, and which of them each corner takes, from 1. Of a pool that is whole, all blocks share theirs.
	colors: number,
	colorOf: { number },
	whole: boolean,
	spare: number,
	-- 1 for the mesh that is nearest to the planet.
	layer: number,
	solid: Solid.Solid?,
	making: boolean,
	failed: boolean,
	room: number,
	reach: number,
	-- By block and corner or color, their numbers in the mesh, and what they were told.
	vertexIds: { number },
	spots: { Vector3 },
	colorIds: { number },
	told: { number },
	-- What is in each block, and the block of each of those.
	keys: { any },
	at: { [any]: number },
	free: { number },
	-- What is wanted: what it is, and what gives its corners in studs.
	want: { any },
	places: { [any]: () -> { number } },
	synced: boolean,
	used: boolean,
	-- What the mesh was made with, or is being made with.
	members: { [any]: boolean },
	renews: boolean,
	-- The part's Transparency.
	clear: number,
	cframe: { number },
}

export type Surface = typeof(setmetatable(
	{} :: {
		pause: () -> (),
		later: (run: () -> ()) -> (),
		gone: { [any]: boolean },
		dark: Pool,
		lines: Pool,
		few: Pool,
		live: Pool,
		-- What is filled and isn't dark, under the outlines: the sector under the pointer.
		glow: Pool,
		boards: { Board },
		-- What has had more than one color, and so doesn't go into the large mesh.
		lively: { [any]: boolean },
		-- How many of those there are now.
		pulsing: number,
		arcs: Pool,
		-- The marks of the last frame, and which of them has the color of all that is dark.
		last: any,
		darkAt: number,
		darks: { number },
		-- For each block that is wanted of the lines, its mark.
		of: { [any]: number },
		-- The sectors that are filled, and the sides that may be seen through one.
		filled: { [any]: number },
		sided: { Sided },
		-- Where the camera was as they were last looked at.
		sidedAt: Vector3?,
		sidedOff: number,
		-- The frame that has any.
		sidedIn: number,
		-- By sector, those around it.
		around: { [any]: { any } },
		-- Where an arc begins and ends, as a number.
		names: { [any]: number },
		named: number,
		turn: number,
		-- The interface's alpha as the arcs were told their colors.
		arcsAlpha: number,
		-- The outlines that are wanted, and whether they were shared between the two meshes.
		want: { any },
		places: { [any]: () -> { number } },
		shared: boolean,
		mesh: Grid?,
		orbits: { [any]: Orbit },
		count: number,
		-- How many meshes are being made or wait for it.
		makes: number,
		-- How many corners were made since a frame went by, of whatever meshes.
		since: number,
		whole: boolean,
	},
	Surface
))

-- The sides of a sector: their upper corners and the lower ones, from the planet's middle in its units, and where their mark is.
type Sided = { key: any, sector: any, at: number, high: { Vector3 }, low: { Vector3 }, board: Board? }

-- A small mesh of 12 four-sided pieces for what is seen of one sector's sides.
type Board = {
	solid: Solid.Solid?,
	making: boolean,
	failed: boolean,
	vertexIds: { number },
	spots: { Vector3 },
	color: number,
	told: number,
	clear: number,
	cframe: { number },
	of: Sided?,
}

type Grid = {
	vertices: buffer,
	solid: Solid.Solid?,
	making: boolean,
	failed: boolean,
	-- Three numbers for each end of a line, its color's, and how near the pointer is, of 255, as it was told.
	ends: { number },
	base: { number },
	colorIds: { number },
	levels: { number },
	-- Two ends for each line, and the four corners of its strip.
	lines: { number },
	vertexIds: { number },
	width: number,
	-- Whether the lines near the pointer are to be told their colors.
	late: boolean,
	mouse: { number },
	-- How many of the lines have their corners for another width, and those.
	widened: number,
	strips: { Vector3 },
	seen: number,
	cframe: { number },
}

type Orbit = {
	solid: Solid.Solid?,
	making: boolean,
	failed: boolean,
	radius: number,
	points: number,
	vertexIds: { number },
	widths: { number },
	-- The next point to look at, whether the camera went somewhere since all were, and the points that get another width.
	next: number,
	late: boolean,
	wider: { number },
	clear: number,
	seen: number,
	cframe: { number },
}

local function pool(
	layer: number,
	corners: number,
	faces: { number },
	colors: number,
	whole: boolean,
	spare: number
): Pool
	local colorOf = {}
	for corner = 1, corners do
		colorOf[corner] = if colors == 1 then 1 else (corner + 1) // 2
	end
	return {
		corners = corners,
		faces = faces,
		colors = colors,
		colorOf = colorOf,
		whole = whole,
		spare = spare,
		layer = layer,
		solid = nil,
		making = false,
		failed = false,
		room = 0,
		reach = 0,
		vertexIds = {},
		spots = {},
		colorIds = {},
		told = {},
		keys = {},
		at = {},
		free = {},
		want = {},
		places = {},
		synced = false,
		used = false,
		members = {},
		renews = false,
		clear = CLEAR,
		cframe = {},
	}
end

-- A fan of six triangles around the seventh corner.
local FAN = {}
for i = 0, 5 do
	table.move({ i, (i + 1) % 6, 6 }, 1, 3, i * 3 + 1, FAN)
end
-- Six sides of four corners each.
local QUADS = {}
for i = 0, 5 do
	table.move({ i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3 }, 1, 6, i * 6 + 1, QUADS)
end
-- A strip of pairs of corners, which is seen from both sides.
local STRIP = {}
for i = 0, ARC - 2 do
	local a, b, c, d = i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 3
	table.move({ a, b, c, b, d, c, a, c, b, b, c, d }, 1, 12, i * 12 + 1, STRIP)
end

function Surface.new(pause: () -> (), later: (run: () -> ()) -> ()): Surface
	return setmetatable({
		pause = pause,
		later = later,
		gone = {},
		dark = pool(1, 7, FAN, 1, true, SPARE),
		lines = pool(2, 24, QUADS, 1, false, 0),
		few = pool(2.5, 24, QUADS, 1, false, FEW),
		live = pool(2.25, 24, QUADS, 1, false, LIVE),
		glow = pool(1.5, 7, FAN, 1, false, 2),
		arcs = pool(4, ARC * 2, STRIP, ARC, false, SPARE),
		boards = {},
		lively = {},
		pulsing = 0,
		last = nil :: any,
		darkAt = -1,
		darks = {},
		of = {},
		filled = {},
		sided = {},
		sidedAt = nil :: Vector3?,
		sidedOff = 0,
		sidedIn = -1,
		around = setmetatable({}, { __mode = "k" }) :: any,
		names = setmetatable({}, { __mode = "k" }) :: any,
		named = 0,
		turn = 0,
		arcsAlpha = -1,
		want = {},
		places = {},
		shared = true,
		mesh = nil :: Grid?,
		orbits = {},
		count = 0,
		makes = 0,
		since = 0,
		whole = true,
	}, Surface)
end

local function vector(places: { number }, corner: number): Vector3
	local at = corner * 3
	return Vector3.new(places[at + 1], places[at + 2], places[at + 3])
end

local function drop(solid: Solid.Solid?)
	if solid ~= nil then
		solid.model:Destroy()
		solid.mesh:Destroy()
	end
end

-- Runs what makes a mesh beside the frames. holder is what gets it: a pool, the lines or an orbit.
local function making(self: Surface, holder: any, make: (rest: (corners: number) -> ()) -> ())
	holder.making = true
	self.makes += 1
	self.later(function()
		if self.gone[holder] then
			self.makes -= 1
			return
		end
		local ok, err = pcall(function()
			make(function(corners: number)
				self.since += corners
				if self.since >= CORNERS_AT_ONCE then
					self.since = 0
					self.pause()
				end
			end)
		end)
		holder.making = false
		self.makes -= 1
		if not ok and not self.gone[holder] then
			holder.failed = true
			warn(`Rodustry: what lies on a planet has no mesh: {err}`)
		end
	end)
end

-- Makes a pool's mesh, with what is wanted in it.
local function build(self: Surface, it: Pool, reach: number)
	making(self, it, function(rest)
		local room, want = #it.want + it.spare, it.want
		it.members = {}
		for _, key in want do
			it.members[key] = true
		end
		local mesh = Solid.mesh()
		local vertexIds, spots, colorIds, told, keys, at, free = {}, {}, {}, {}, {}, {}, {}
		if it.whole then
			colorIds[1], told[1] = mesh:AddColor(Color3.new(), 0), 0
		end
		for block = 1, room do
			local key = want[block]
			local places = if key ~= nil then it.places[key]() else nil
			if key ~= nil then
				keys[block], at[key] = key, block
			else
				table.insert(free, 1, block)
			end
			local first, tint = (block - 1) * it.corners, if it.whole then 0 else (block - 1) * it.colors
			for corner = 0, it.corners - 1 do
				local spot = if places ~= nil then vector(places, corner) else Vector3.zero
				vertexIds[first + corner + 1], spots[first + corner + 1] = mesh:AddVertex(spot), spot
			end
			if not it.whole then
				for n = 1, it.colors do
					colorIds[tint + n], told[tint + n] = mesh:AddColor(Color3.new(), 0), 0
				end
			end
			for n = 1, #it.faces, 3 do
				local a, b, c = it.faces[n], it.faces[n + 1], it.faces[n + 2]
				local face =
					mesh:AddTriangle(vertexIds[first + a + 1], vertexIds[first + b + 1], vertexIds[first + c + 1])
				mesh:SetFaceColors(face, {
					colorIds[tint + it.colorOf[a + 1]],
					colorIds[tint + it.colorOf[b + 1]],
					colorIds[tint + it.colorOf[c + 1]],
				})
			end
			-- A filled sector's places are worked out for it, which takes as long as its corners.
			rest(if it == self.dark and key ~= nil then it.corners * 2 else it.corners)
		end
		local solid = Solid.make(mesh, reach, function(): boolean
			return self.gone[it] == true
		end)
		if solid == nil then
			return
		end
		solid.part.Transparency = CLEAR
		drop(it.solid)
		it.solid, it.room, it.reach, it.clear, it.renews = solid, room, reach, CLEAR, false
		it.spots = spots
		it.vertexIds, it.colorIds, it.told, it.keys, it.at, it.free = vertexIds, colorIds, told, keys, at, free
		it.synced = false
		self.shared = false
		table.clear(it.cframe)
	end)
end

-- Tells a color if it isn't what it was. number: which of the pool's.
local function tint(it: Pool, number: number, red: number, green: number, blue: number, alpha: number)
	local mesh = (it.solid :: Solid.Solid).mesh
	local id, was = it.colorIds[number], it.told[number]
	local now = red + green * 256 + blue * 65536 + alpha * 16777216
	if now == was then
		return
	end
	it.told[number] = now
	-- What can't be seen may have any color.
	if alpha > 0 and now % 16777216 ~= was % 16777216 then
		mesh:SetColor(id, Color3.new(red / 255, green / 255, blue / 255))
	elseif alpha == 0 then
		it.told[number] = was % 16777216
	end
	if alpha ~= was // 16777216 then
		mesh:SetColorAlpha(id, min(1, alpha / 255 / (1 - CLEAR)))
	end
end

-- Puts one of a pool's corners elsewhere, if it isn't there.
local function move(it: Pool, number: number, spot: Vector3)
	if it.spots[number] ~= spot then
		it.spots[number] = spot;
		(it.solid :: Solid.Solid).mesh:SetPosition(it.vertexIds[number], spot)
	end
end

-- Puts what is wanted into blocks. Whether all of it is there.
local function sync(self: Surface, it: Pool, reach: number): boolean
	it.used = #it.want > 0
	if it.failed then
		return false
	end
	local solid = it.solid
	if solid == nil or #it.want > it.room or reach > it.reach or it.renews then
		-- The small ones are there before they are needed.
		if (it.used or it == self.few or it == self.live or it == self.glow) and not it.making then
			build(self, it, reach)
		end
		if solid == nil then
			return not it.used
		end
	end
	if it.synced then
		return not it.making
	end
	it.synced = true
	assert(solid, "Surface: no mesh")
	local wanted: { [any]: boolean } = {}
	for _, key in it.want do
		wanted[key] = true
	end
	for block = 1, it.room do
		local key = it.keys[block]
		if key ~= nil and not wanted[key] then
			it.keys[block], it.at[key], it.members[key] = nil, nil, nil
			table.insert(it.free, block)
			local first = (block - 1) * it.corners
			if it.whole then
				for corner = 1, it.corners do
					move(it, first + corner, Vector3.zero)
				end
			else
				for n = 1, it.colors do
					tint(it, (block - 1) * it.colors + n, 0, 0, 0, 0)
				end
			end
		end
	end
	for _, key in it.want do
		if it.at[key] == nil then
			local block = table.remove(it.free)
			if block == nil then
				-- Until the larger mesh is there.
				break
			end
			it.keys[block], it.at[key] = key, block
			local places, first = it.places[key](), (block - 1) * it.corners
			for corner = 0, it.corners - 1 do
				move(it, first + corner + 1, vector(places, corner))
			end
		end
	end
	return not it.making
end

-- A sector's triangles as upstream draws them, three numbers for each corner, as four-sided pieces of 12 numbers.
local function pieces(kind: number, from: { number }): { number }
	local out: { number } = {}
	local function piece(...: number)
		for n = 1, 4 do
			local at = (select(n, ...) - 1) * 3
			for k = 1, 3 do
				table.insert(out, from[at + k])
			end
		end
	end
	local corners = #from // 3
	if kind == FILL then
		for at = 1, corners, 3 do
			piece(at, at + 1, at + 2, at + 2)
		end
	else
		for at = 1, corners, 6 do
			piece(at, at + 1, at + 2, at + 5)
		end
	end
	return out
end

local function dot(a: Vector3, b: Vector3): number
	return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end

local function cross(a: Vector3, b: Vector3): Vector3
	return Vector3.new(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end

-- Whether two places are further apart than that.
local function apart(a: Vector3, b: Vector3, by: number): boolean
	local way = a - b
	return dot(way, way) > by * by
end

-- Whether a point of a sector's side is seen through a sector that is filled: the one where the way to the camera leaves the sphere that
-- all of them are on.
local function covered(self: Surface, eye: Vector3, sector: any, from: Vector3, radius: number): boolean
	local way = eye - from
	local a, b, c = dot(way, way), dot(way, from), dot(from, from) - radius * radius
	local out = from + way * ((-b + sqrt(max(0, b * b - a * c))) / a)
	-- From sector to sector towards it.
	local v = sector.tile.v
	local best = out.X * v.x + out.Y * v.y + out.Z * v.z
	local goes = true
	while goes do
		goes = false
		local around = self.around[sector]
		if around == nil then
			around = {}
			for _, tile in sector.tile.tiles do
				table.insert(around, sector.planet:getSector(tile))
			end
			self.around[sector] = around
		end
		for _, near in around do
			local w = near.tile.v
			local much = out.X * w.x + out.Y * w.y + out.Z * w.z
			if much > best + 1e-6 then
				best, sector, goes = much, near, true
			end
		end
	end
	return self.filled[sector] ~= nil
end

-- What is seen of a sector's sides, as four corners for each of 12 pieces. A side that is seen from inside, through the sector's own
-- opening, ends where the opening does if a filled sector is there.
local function seen(self: Surface, eye: Vector3, it: Sided, radius: number): { Vector3 }
	local out: { Vector3 } = {}
	local count = #it.high
	local middle = Vector3.zero
	for _, corner in it.high do
		middle += corner / count
	end
	local open = self.filled[it.sector] == nil
	for i = 1, count do
		local after = i % count + 1
		local a, b, c, d = it.high[i], it.high[after], it.low[after], it.low[i]
		local normal = cross(b - a, d - a)
		local front = dot(normal, eye - a) > 0
		local inside = front == (dot(normal, middle - a) > 0)
		local shape = { a, b, c, d }
		if not (inside and open) then
			if covered(self, eye, it.sector, (a + b) * 0.35 + (c + d) * 0.15, radius) then
				continue
			end
		elseif covered(self, eye, it.sector, (a + b) * 0.05 + (c + d) * 0.45, radius) then
			for edge = 1, count do
				local from = it.high[edge] - eye
				local plane = cross(from, it.high[edge % count + 1] - eye)
				local side = if dot(plane, middle - eye) < 0 then -1 else 1
				local cut: { Vector3 } = {}
				for n, corner in shape do
					local next = shape[n % #shape + 1]
					local here, there = dot(plane, corner - eye) * side, dot(plane, next - eye) * side
					if here >= -1e-9 then
						table.insert(cut, corner)
					end
					if (here > 1e-9 and there < -1e-9) or (here < -1e-9 and there > 1e-9) then
						table.insert(cut, corner + (next - corner) * (here / (here - there)))
					end
				end
				shape = cut
				if #shape < 3 then
					break
				end
			end
		end
		-- As the camera sees its front.
		for n = 2, #shape - 1, 2 do
			if #out >= 48 then
				break
			end
			local x, y, z = shape[n], shape[n + 1], shape[n + 2] or shape[n + 1]
			if front then
				table.move({ shape[1], x, y, z }, 1, 4, #out + 1, out)
			else
				table.move({ shape[1], z, y, x }, 1, 4, #out + 1, out)
			end
		end
	end
	for n = #out + 1, 48 do
		out[n] = Vector3.zero
	end
	return out
end

-- Whether numbers are within some of what they were. If not, they are those from here on.
local function near(by: { number }, most: number, now: { number }): boolean
	for n, value in now do
		if by[n] == nil or math.abs(by[n] - value) > most then
			table.move(now, 1, #now, 1, by)
			return false
		end
	end
	return true
end

-- Puts a mesh on the planet, or around another place, nearer to the camera by its layer.
local function put(solid: Solid.Solid, was: { number }, view: View, layer: number)
	local m = view.transform
	local much = APART * layer
	-- A hundredth of a unit is a pixel or so.
	local now = {
		(m[13] - view.originX + view.eyeX * much) * STUDS,
		(m[14] - view.originY + view.eyeY * much) * STUDS,
		(m[15] - view.originZ + view.eyeZ * much) * STUDS,
		m[1],
		m[5],
		m[9],
		m[2],
		m[6],
		m[10],
		m[3],
		m[7],
		m[11],
	}
	if not near(was, 1e-3, now) then
		solid.part.CFrame = CFrame.new(table.unpack(now))
	end
end

-- Has a pool's part as clear as the interface is, with what its mesh has for all of the interface's alpha.
local function fade(it: Pool, alpha: number)
	local clear = 1 - alpha * (1 - CLEAR)
	if it.solid ~= nil and math.abs(it.clear - clear) > 1e-3 then
		it.clear = clear
		it.solid.part.Transparency = clear
	end
end

-- Makes a mesh for the sides of any sector.
local function board(self: Surface, it: Board, reach: number)
	making(self, it, function(rest)
		local mesh = Solid.mesh()
		local color = mesh:AddColor(Color3.new(), 1)
		local ids = {}
		for n = 1, 48 do
			ids[n] = mesh:AddVertex(Vector3.zero)
		end
		for first = 0, 24, 24 do
			for n = 1, #QUADS, 3 do
				local face = mesh:AddTriangle(
					ids[first + QUADS[n] + 1],
					ids[first + QUADS[n + 1] + 1],
					ids[first + QUADS[n + 2] + 1]
				)
				mesh:SetFaceColors(face, { color, color, color })
			end
		end
		rest(48)
		local solid = Solid.make(mesh, reach, function(): boolean
			return self.gone[it] == true
		end)
		if solid ~= nil then
			solid.part.Transparency = CLEAR
			it.solid, it.vertexIds, it.color = solid, ids, color
			it.spots, it.told, it.clear = table.create(48, Vector3.zero), 0, CLEAR
			self.sidedAt = nil
		end
	end)
end

-- Gives each sector with sides a mesh, with what is seen of them from here: always once the camera stands, and every few frames while it
-- moves.
local function sides(self: Surface, marks: any, view: View, radius: number, reach: number)
	self.sidedIn = self.count
	-- One more than there mostly is, for the sector that the pointer comes to.
	while #self.boards < max(2, #self.sided) do
		local new: Board = {
			solid = nil,
			making = false,
			failed = false,
			vertexIds = {},
			spots = {},
			color = 0,
			told = 0,
			clear = CLEAR,
			cframe = {},
			of = nil,
		}
		table.insert(self.boards, new)
		board(self, new, reach)
	end
	for _, it in self.boards do
		self.whole = self.whole and not it.making
		if it.of ~= nil and table.find(self.sided, it.of) == nil then
			it.of.board = nil
			it.of = nil
		end
	end
	for _, sided in self.sided do
		if sided.board == nil then
			for _, it in self.boards do
				if it.of == nil and it.solid ~= nil then
					it.of, sided.board = sided, it
					self.sidedAt = nil
					break
				end
			end
		end
		local it = sided.board
		if it ~= nil then
			local solid = it.solid :: Solid.Solid
			put(solid, it.cframe, view, SIDES)
			local red, green, blue, alpha = parts(marks.list[sided.at + 5])
			local told = red + green * 256 + blue * 65536
			if it.told ~= told then
				it.told = told
				solid.mesh:SetColor(it.color, Color3.new(red / 255, green / 255, blue / 255))
			end
			local clear = max(CLEAR, 1 - alpha / 255)
			if it.clear ~= clear then
				it.clear = clear
				solid.part.Transparency = clear
			end
		end
	end
	local eye = Vector3.new(view.x, view.y, view.z)
	-- How large a pixel is where the sectors are that are nearest.
	local pixel = view.pixel * max(0.2, sqrt(dot(eye, eye)) - radius * 0.8)
	local at, off = self.sidedAt, pixel * (if view.moves then SIDES_OFF_MOVED else SIDES_OFF)
	if at ~= nil then
		-- Nearer or further away, a pixel is another size by a little.
		local same = self.sidedOff <= off * 1.01 and not apart(at, eye, 1e-4)
		if same or (view.moves and self.count % SIDES_MOVED ~= 0) then
			return
		end
	end
	self.sidedAt, self.sidedOff = eye, off
	local scale = STUDS * (1 - APART * SIDES)
	for _, sided in self.sided do
		local it = sided.board
		if it == nil then
			continue
		end
		for n, corner in seen(self, eye, sided, radius) do
			local spot = corner * scale
			if apart(spot, it.spots[n], off * STUDS) then
				it.spots[n] = spot;
				(it.solid :: Solid.Solid).mesh:SetPosition(it.vertexIds[n], spot)
			end
		end
	end
end

-- What is wanted of the sectors' marks, once they aren't those of the last frame.
local function plan(self: Surface, renderer: any, marks: any)
	local list = marks.list
	local dark = self.dark
	-- By sector, how high its highest fill is.
	local filled = self.filled
	table.clear(filled)
	self.darkAt = -1
	for at = 0, (marks.count - 1) * STRIDE, STRIDE do
		if list[at + 1] == FILL then
			local sector, offset = list[at + 2], list[at + 3]
			filled[sector] = max(filled[sector] or -math.huge, offset)
		end
	end
	table.clear(self.darks)
	table.clear(self.of)
	local was: { [any]: Sided } = {}
	for _, sided in self.sided do
		was[sided.key] = sided
	end
	table.clear(self.sided)
	self.sidedAt = nil
	local darkWas, glow = dark.want, self.glow
	glow.want, glow.places, glow.synced = {}, {}, false
	dark.want, dark.places = {}, {}
	local want: { any }, places: { [any]: () -> { number } } = {}, {}
	for at = 0, (marks.count - 1) * STRIDE, STRIDE do
		local kind, sector, a, b = list[at + 1], list[at + 2], list[at + 3], list[at + 4]
		if kind == FILL and a < filled[sector] then
			continue
		end
		if kind == FILL then
			local it = self.glow
			if self.darkAt < 0 or list[at + 5] == list[self.darkAt + 5] then
				self.darkAt = if self.darkAt < 0 then at else self.darkAt
				table.insert(self.darks, at)
				it = dark
			end
			local key = `{sector.planet.name} {sector.id} {a}`
			table.insert(it.want, key)
			self.of[key] = at
			local scale = STUDS * (1 - APART * it.layer)
			it.places[key] = function(): { number }
				local from = PlanetMarks.shape(renderer, kind, sector, a, b)
				local out = {}
				local count = #from // 9
				for corner = 0, 5 do
					local n = (if corner < count then corner else 0) * 9
					for k = 1, 3 do
						out[corner * 3 + k] = from[n + k] * scale
					end
				end
				for k = 1, 3 do
					out[18 + k] = from[6 + k] * scale
				end
				return out
			end
			continue
		end
		if kind == BORDERS then
			local key = `{sector.planet.name} {sector.id}`
			-- The one under the pointer may be chosen as well.
			for _, sided in self.sided do
				if sided.key == key then
					key ..= "+"
				end
			end
			local sided = was[key]
			if sided == nil then
				sided = { key = key, sector = sector, at = at, high = {}, low = {}, board = nil }
				-- Two triangles make a side, each there twice, for who sees it from the front and from behind.
				local from = PlanetMarks.shape(renderer, kind, sector, a, b)
				for corner = 0, #from // 3 - 1, 12 do
					table.insert(sided.high, vector(from, corner))
					table.insert(sided.low, vector(from, corner + 2))
				end
			end
			sided.at = at
			table.insert(self.sided, sided)
			continue
		end
		-- A special outline has more pieces, its ends, and takes two blocks.
		local made: { number }? = nil
		for block = 1, if kind == PlanetMarks.SPECIAL then 2 else 1 do
			local key = `{sector.planet.name} {sector.id} {kind} {a} {b} {block}`
			while places[key] ~= nil do
				key ..= "+"
			end
			table.insert(want, key)
			self.of[key] = at
			places[key] = function(): { number }
				local all = made or pieces(kind, PlanetMarks.shape(renderer, kind, sector, a, b))
				made = all
				local out = table.create(72, 0)
				table.move(all, (block - 1) * 72 + 1, min(block * 72, #all), 1, out)
				return out
			end
		end
	end
	if #darkWas ~= #dark.want then
		dark.synced = false
	else
		for n, key in dark.want do
			if darkWas[n] ~= key then
				dark.synced = false
				break
			end
		end
	end
	self.want, self.places = want, places
	self.shared = false
end

-- A mark's color as if the interface had all of its alpha, as four numbers of 255. told: what it was told, which its alpha stays if it is as
-- good.
local function shade(marks: any, at: number, told: number): (number, number, number, number)
	local red, green, blue, alpha = parts(marks.list[at + 5])
	local was = told // 16777216
	if was > 0 and math.abs(alpha - was * marks.alpha) <= SHADES then
		return red, green, blue, was
	end
	return red, green, blue, min(255, floor(alpha / marks.alpha + 0.5))
end

-- Which of the outlines are in the large mesh and which in the small ones: the large one has those that it was made with and that
-- keep their colors, and the smallest, once it is there, those that don't.
local function share(self: Surface)
	self.shared = true
	local lines, few, live = self.lines, self.few, self.live
	local first = lines.solid == nil and not lines.making
	local steady, calm, pulsing = {}, {}, {}
	for _, key in self.want do
		if self.lively[key] then
			table.insert(pulsing, key)
		elseif first or lines.members[key] then
			table.insert(steady, key)
		else
			table.insert(calm, key)
		end
	end
	-- What pulses is never in the large one, so however many of those there are, they are no reason for another.
	if #calm > MOST_FEW then
		if not lines.making then
			-- Another planet: the large one is made anew, with all of them.
			lines.renews = true
			table.move(calm, 1, #calm, #steady + 1, steady)
		end
		calm = {}
	end
	self.pulsing = #pulsing
	if #pulsing > live.room then
		table.move(pulsing, 1, #pulsing, #calm + 1, calm)
		pulsing = {}
	end
	lines.want, few.want, live.want = steady, calm, pulsing
	lines.synced, few.synced, live.synced = false, false, false
	local places = self.places
	for _, it in { lines, few, live } do
		local scale = STUDS * (1 - APART * it.layer)
		it.places = {}
		for _, key in it.want do
			it.places[key] = function(): { number }
				local out = places[key]()
				for n, value in out do
					out[n] = value * scale
				end
				return out
			end
		end
	end
end

local function show(solid: Solid.Solid?, frame: Instance?)
	if solid ~= nil and solid.model.Parent ~= frame then
		solid.model.Parent = frame
	end
end

function Surface.begin(self: Surface)
	self.count += 1
	self.whole = true
	for _, it in { self.dark, self.glow, self.lines, self.few, self.live, self.arcs } do
		it.used = false
	end
end

local function arcs(self: Surface, marks: any, view: View)
	local it = self.arcs
	local function name(a: any): number
		local n = self.names[a]
		if n == nil then
			self.named += 1
			n = self.named
			self.names[a] = n
		end
		return n
	end
	local keys: { any } = {}
	for i, arc in marks.arcs do
		local key = `{name(arc.a)} {name(arc.b)} {arc.length} {arc.stroke}`
		while table.find(keys, key) ~= nil do
			key ..= "+"
		end
		keys[i] = key
		if it.want[i] ~= key then
			it.synced = false
		end
		if it.places[key] == nil then
			local scale = STUDS * (1 - APART * it.layer)
			it.places[key] = function(): { number }
				local out = PlanetMarks.ribbon(
					arc,
					arc.stroke or view.pixel * sqrt(view.x ^ 2 + view.y ^ 2 + view.z ^ 2) * LINE / 2
				)
				for n, value in out do
					out[n] = value * scale
				end
				return out
			end
			it.synced = false
		end
	end
	if #it.want ~= #keys then
		it.synced = false
	end
	it.want = keys
	if not it.synced then
		for key in table.clone(it.places) do
			if table.find(keys, key) == nil then
				it.places[key] = nil
			end
		end
	end
	local new = not it.synced
	self.whole = sync(self, it, STUDS * marks.planet.radius * 4) and self.whole
	if it.solid == nil then
		return
	end
	put(it.solid, it.cframe, view, it.layer)
	-- A color goes along an arc in more than a second. All of them at once, so that nothing is drawn anew in the frames between.
	-- They stand while the camera moves, and fade with the interface.
	self.turn += 1
	local fades = self.arcsAlpha ~= marks.alpha
	if not new and (view.moves and not fades or self.turn % ARCS ~= 0) then
		return
	end
	self.arcsAlpha = marks.alpha
	for i, arc in marks.arcs do
		local block = it.at[keys[i]]
		if block == nil then
			continue
		end
		local from, to = arc.from, arc.to
		for n = 0, ARC - 1 do
			local t = (n / (ARC - 1) + marks.time / arc.timeScale) % 1
			tint(
				it,
				(block - 1) * ARC + n + 1,
				floor((from.r + (to.r - from.r) * t) * 255 + 0.5),
				floor((from.g + (to.g - from.g) * t) * 255 + 0.5),
				floor((from.b + (to.b - from.b) * t) * 255 + 0.5),
				floor((from.a + (to.a - from.a) * t) * 255 + 0.5)
			)
		end
	end
end

-- Where a point of an orbit is, from its middle.
local function along(orbit: Orbit, point: number): (number, number)
	local turn = point / orbit.points * math.pi * 2
	return math.cos(turn) * orbit.radius, math.sin(turn) * orbit.radius
end

-- The four corners that are around a point of an orbit: outside, inside, over and under it.
local function around(orbit: Orbit, point: number, width: number): { Vector3 }
	local x, z = along(orbit, point)
	local far, half = 1 / orbit.radius, width / 2
	return {
		Vector3.new(x * (1 + half * far), 0, z * (1 + half * far)) * STUDS,
		Vector3.new(x * (1 - half * far), 0, z * (1 - half * far)) * STUDS,
		Vector3.new(x, half, z) * STUDS,
		Vector3.new(x, -half, z) * STUDS,
	}
end

local function orbits(self: Surface, marks: any, view: View): boolean
	for _, mark in marks.orbits do
		local orbit = self.orbits[mark.planet]
		if orbit == nil then
			local new: Orbit = {
				solid = nil,
				making = false,
				failed = false,
				radius = mark.radius,
				points = mark.points,
				vertexIds = {},
				widths = {},
				next = 0,
				late = false,
				wider = {},
				clear = -1,
				seen = 0,
				cframe = {},
			}
			self.orbits[mark.planet], orbit = new, new
		end
		assert(orbit, "Surface: no orbit")
		orbit.seen = self.count
		-- The camera, from the orbit's middle.
		local m = view.transform
		local ex, ey, ez = view.eyeX + m[13] - mark.x, view.eyeY + m[14] - mark.y, view.eyeZ + m[15] - mark.z
		local function width(point: number): number
			local x, z = along(orbit, point)
			return view.pixel * LINE * max(0.3, sqrt((x - ex) ^ 2 + ey ^ 2 + (z - ez) ^ 2))
		end
		if orbit.failed then
			return false
		elseif orbit.solid == nil then
			self.whole = false
			if not orbit.making then
				making(self, orbit, function(rest)
					local mesh = Solid.mesh()
					local red, green, blue = parts(mark.color)
					local color = mesh:AddColor(Color3.new(red / 255, green / 255, blue / 255), 1)
					local ids, widths = {}, {}
					for point = 0, orbit.points - 1 do
						widths[point + 1] = width(point)
						for n, corner in around(orbit, point, widths[point + 1]) do
							ids[point * 4 + n] = mesh:AddVertex(corner)
						end
						rest(4)
					end
					for point = 0, orbit.points - 1 do
						local after = (point + 1) % orbit.points
						for pair = 1, 3, 2 do
							local a, b = ids[point * 4 + pair], ids[point * 4 + pair + 1]
							local c, d = ids[after * 4 + pair], ids[after * 4 + pair + 1]
							for _, corners in { { a, b, c }, { b, d, c }, { a, c, b }, { b, c, d } } do
								local face = mesh:AddTriangle(corners[1], corners[2], corners[3])
								mesh:SetFaceColors(face, { color, color, color })
							end
						end
						rest(8)
					end
					local solid = Solid.make(mesh, (orbit.radius + 1) * STUDS, function(): boolean
						return self.gone[orbit] == true
					end)
					if solid ~= nil then
						orbit.solid, orbit.vertexIds, orbit.widths = solid, ids, widths
					end
				end)
			end
			continue
		end
		local solid = orbit.solid :: Solid.Solid
		local _, _, _, alpha = parts(mark.color)
		local clear = max(CLEAR, 1 - alpha / 255)
		if orbit.clear ~= clear then
			orbit.clear = clear
			solid.part.Transparency = clear
		end
		local now = {
			(mark.x - view.originX) * STUDS,
			(mark.y - view.originY) * STUDS,
			(mark.z - view.originZ) * STUDS,
		}
		if not near(orbit.cframe, 2e-3, now) then
			solid.part.CFrame = CFrame.new(now[1], now[2], now[3])
		end
		-- Once the camera rests, all of the points are looked at in turn, and those that need another width get it at once.
		if view.moves then
			orbit.late, orbit.next = true, 0
			table.clear(orbit.wider)
		elseif orbit.late then
			for _ = 1, min(WIDENED, orbit.points - orbit.next) do
				local wide = width(orbit.next)
				if math.abs(wide / orbit.widths[orbit.next + 1] - 1) > OFF then
					table.insert(orbit.wider, orbit.next)
				end
				orbit.next += 1
			end
			if orbit.next >= orbit.points and (#orbit.wider == 0 or view.may(SOON)) then
				for _, point in orbit.wider do
					local wide = width(point)
					orbit.widths[point + 1] = wide
					for n, corner in around(orbit, point, wide) do
						solid.mesh:SetPosition(orbit.vertexIds[point * 4 + n], corner)
					end
				end
				orbit.late, orbit.next = false, 0
				table.clear(orbit.wider)
			end
		end
		self.whole = self.whole and not orbit.late
	end
	return true
end

local function faulty(self: Surface): boolean
	for _, it in { self.dark, self.glow, self.lines, self.few, self.live, self.arcs } do
		if it.failed then
			return true
		end
	end
	return false
end

function Surface.marks(self: Surface, renderer: any, step: any, view: View): boolean
	local marks, was = step.marks, self.last
	if faulty(self) then
		return false
	end
	local list, count = marks.list, marks.count
	local same, colors = was ~= nil and was.count == count, was == nil
	if same and was ~= marks then
		local before = was.list
		-- What the dialog has kept is as it was.
		local kept = if marks.kept ~= nil
				and marks.kept == was.kept
				and marks.alpha == was.alpha
			then marks.keptCount
			else 0
		for at = kept * STRIDE + 1, count * STRIDE, STRIDE do
			if
				list[at] ~= before[at]
				or list[at + 1] ~= before[at + 1]
				or list[at + 2] ~= before[at + 2]
				or list[at + 3] ~= before[at + 3]
			then
				same = false
				break
			elseif list[at + 4] ~= before[at + 4] then
				colors = true
			end
		end
	end
	if same and colors then
		-- All that is dark has one color.
		for _, at in self.darks do
			if list[at + 5] ~= list[self.darkAt + 5] then
				same = false
				break
			end
		end
	end
	if not same then
		plan(self, renderer, marks)
	end
	self.last = marks
	local reach = STUDS * marks.planet.radius * renderer.outlineRad * 1.1
	local dark, lines, few = self.dark, self.lines, self.few
	if dark.solid == nil or #dark.want == 0 or dark.synced or view.may(SOON) then
		self.whole = sync(self, dark, reach) and self.whole
	else
		dark.used, self.whole = true, false
	end
	if dark.solid ~= nil and dark.used then
		put(dark.solid, dark.cframe, view, dark.layer)
		tint(dark, 1, shade(marks, self.darkAt, dark.told[1]))
		fade(dark, marks.alpha)
	end
	if not same or colors then
		-- One that has another color than it was told, though the interface isn't clearer than it was, is one that changes.
		for _, it in { lines, few } do
			if it.solid == nil then
				continue
			end
			for _, key in it.want do
				local block = it.at[key]
				local told = if block ~= nil and self.of[key] ~= nil then it.told[block] else 0
				if told // 16777216 > 0 and not self.lively[key] then
					local red, green, blue, alpha = shade(marks, self.of[key], told)
					if red + green * 256 + blue * 65536 + alpha * 16777216 ~= told then
						self.lively[key] = true
						self.shared = false
					end
				end
			end
		end
	end
	if not self.shared then
		share(self)
	end
	if #lines.want == 0 and lines.solid ~= nil and not lines.renews then
		-- They come again as they were.
		lines.used = false
	else
		self.whole = sync(self, lines, reach) and self.whole
	end
	self.whole = sync(self, few, reach) and self.whole
	self.whole = sync(self, self.live, reach) and self.whole
	self.whole = sync(self, self.glow, reach) and self.whole
	local pulses = self.pulsing <= LIVE or (not view.moves and self.count % PULSES == 0)
	for _, it in { lines, few, self.live, self.glow } do
		if it.solid ~= nil and it.used then
			put(it.solid, it.cframe, view, it.layer)
			fade(it, marks.alpha)
			for _, key in it.want do
				local block = it.at[key]
				if
					block ~= nil
					and (
						it.told[block] < 16777216
						or (it ~= lines and (pulses or it == self.glow or not self.lively[key]))
					)
				then
					tint(it, block, shade(marks, self.of[key], it.told[block]))
				end
			end
		end
	end
	sides(self, marks, view, marks.planet.radius * renderer.outlineRad, reach)
	arcs(self, marks, view)
	return orbits(self, marks, view) and not faulty(self)
end

-- The four corners of a line's strip.
local function strip(grid: Grid, line: number, width: number, scale: number): { Vector3 }
	local a, b = grid.lines[line * 2 + 1] * 3, grid.lines[line * 2 + 2] * 3
	local ends = grid.ends
	local ax, ay, az = ends[a + 1], ends[a + 2], ends[a + 3]
	local bx, by, bz = ends[b + 1], ends[b + 2], ends[b + 3]
	-- Across the line and flat on the planet.
	local ux, uy, uz, wx, wy, wz = bx - ax, by - ay, bz - az, ax + bx, ay + by, az + bz
	local sx, sy, sz = uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx
	local much = width / 2 / max(1e-9, sqrt(sx * sx + sy * sy + sz * sz))
	sx, sy, sz = sx * much, sy * much, sz * much
	return {
		Vector3.new(ax + sx, ay + sy, az + sz) * scale,
		Vector3.new(bx + sx, by + sy, bz + sz) * scale,
		Vector3.new(bx - sx, by - sy, bz - sz) * scale,
		Vector3.new(ax - sx, ay - sy, az - sz) * scale,
	}
end

-- The lines of a mesh, each once: upstream's has a line for each of the two sectors that it is between.
local function read(step: any): Grid
	local data, size = step.vertices, step.mesh.vertexSize
	local ends: { number }, base: { number }, lines: { number }, levels = {}, {}, {}, {}
	local known: { [string]: number }, drawn: { [number]: boolean } = {}, {}
	local count = 0
	local function find(i: number): number
		local at = (step.offset + i) * size
		local x, y, z = buffer.readf32(data, at), buffer.readf32(data, at + 4), buffer.readf32(data, at + 8)
		-- Two sectors have a corner to the bit.
		local key = buffer.readstring(data, at, 12)
		local had = known[key]
		if had == nil then
			had = count
			known[key] = had
			count += 1
			table.insert(ends, x)
			table.insert(ends, y)
			table.insert(ends, z)
			table.insert(base, buffer.readf32(data, at + 12))
			table.insert(levels, 0)
		end
		return had
	end
	for i = 0, step.count - 2, 2 do
		local a, b = find(i), find(i + 1)
		local key = min(a, b) * 65536 + max(a, b)
		if a ~= b and not drawn[key] then
			drawn[key] = true
			table.insert(lines, a)
			table.insert(lines, b)
		end
	end
	return {
		vertices = data,
		solid = nil,
		making = false,
		failed = false,
		ends = ends,
		base = base,
		colorIds = {},
		levels = levels,
		lines = lines,
		vertexIds = {},
		width = 0,
		late = false,
		mouse = {},
		widened = 0,
		strips = {},
		seen = 0,
		cframe = {},
	}
end

local GRID = 3

function Surface.grid(self: Surface, step: any, view: View): boolean
	local grid = self.mesh
	if grid == nil or grid.vertices ~= step.vertices then
		if grid ~= nil then
			self.gone[grid] = true
			drop(grid.solid)
		end
		local new = read(step)
		self.mesh, grid = new, new
	end
	assert(grid, "Surface: no lines")
	grid.seen = self.count
	if grid.failed then
		return false
	end
	local scale = STUDS * (1 - APART * GRID)
	-- As wide as a pixel is where the lines are that are nearest.
	local ends = grid.ends
	local out = sqrt(ends[1] ^ 2 + ends[2] ^ 2 + ends[3] ^ 2)
	local width = view.pixel * LINE * max(0.2, sqrt(view.x ^ 2 + view.y ^ 2 + view.z ^ 2) - out * 0.8)
	if grid.solid == nil then
		self.whole = false
		if not grid.making then
			making(self, grid, function(rest)
				local mesh = Solid.mesh()
				local colorIds, vertexIds = {}, {}
				for n = 1, #ends // 3 do
					colorIds[n] = mesh:AddColor(Color3.new(), 0)
				end
				for line = 0, #grid.lines // 2 - 1 do
					for n, corner in strip(grid, line, width, scale) do
						vertexIds[line * 4 + n] = mesh:AddVertex(corner)
					end
					local a, b = colorIds[grid.lines[line * 2 + 1] + 1], colorIds[grid.lines[line * 2 + 2] + 1]
					local p, q, r, s =
						vertexIds[line * 4 + 1],
						vertexIds[line * 4 + 2],
						vertexIds[line * 4 + 3],
						vertexIds[line * 4 + 4]
					mesh:SetFaceColors(mesh:AddTriangle(p, q, r), { a, b, b })
					mesh:SetFaceColors(mesh:AddTriangle(p, r, s), { a, b, a })
					rest(6)
				end
				local solid = Solid.make(mesh, out * 1.1 * STUDS, function(): boolean
					return self.gone[grid] == true
				end)
				if solid ~= nil then
					solid.part.Transparency = CLEAR
					grid.solid, grid.colorIds, grid.vertexIds, grid.width = solid, colorIds, vertexIds, width
					grid.widened = #grid.lines // 2
				end
			end)
		end
		return true
	end
	local solid = grid.solid :: Solid.Solid
	put(solid, grid.cframe, view, GRID)

	local count = #ends // 3
	local mouse = step.shader.uniforms.u_mouse
	if not near(grid.mouse, 2e-3, mouse) then
		grid.late = true
	end
	if view.moves then
		self.whole = false
		return true
	end
	if grid.late and view.may(POINTED) then
		grid.late = false
		local mx, my, mz = mouse[1], mouse[2], mouse[3]
		for at = 0, count - 1 do
			local n = at * 3
			local dx, dy, dz = ends[n + 1] - mx, ends[n + 2] - my, ends[n + 3] - mz
			local far = dx * dx + dy * dy + dz * dz
			local level = if far >= 1 then 0 else floor((1 - sqrt(far)) * 255 + 0.5)
			local was = grid.levels[at + 1]
			if level ~= was and (math.abs(level - was) >= LEVELS or level == 0) then
				grid.levels[at + 1] = level
				-- Twice over what is there, as upstream draws it, with a color that is darker the farther it is.
				local red, green, blue, alpha = parts(grid.base[at + 1])
				local much = level / 255
				local clear = 1 - alpha / 255 * much
				local id = grid.colorIds[at + 1]
				if level > 0 then
					solid.mesh:SetColor(id, Color3.new(red / 255 * much, green / 255 * much, blue / 255 * much))
				end
				solid.mesh:SetColorAlpha(id, min(1, (1 - clear * clear) / (1 - CLEAR)))
			end
		end
	end

	-- Another width: all the corners are worked out first, some a frame, and then told at once.
	local all = #grid.lines // 2
	if grid.widened >= all and math.abs(width / grid.width - 1) > OFF then
		grid.width, grid.widened = width, 0
		table.clear(grid.strips)
	end
	if grid.widened < all then
		for _ = 1, min(all - grid.widened, WIDENED) do
			table.move(strip(grid, grid.widened, grid.width, scale), 1, 4, #grid.strips + 1, grid.strips)
			grid.widened += 1
		end
	end
	if grid.widened >= all and #grid.strips > 0 and view.may(SOON) then
		for n, corner in grid.strips do
			solid.mesh:SetPosition(grid.vertexIds[n], corner)
		end
		table.clear(grid.strips)
	end
	self.whole = self.whole and not grid.late and grid.widened >= all and #grid.strips == 0
	return true
end

function Surface.finish(self: Surface, frame: Instance)
	for _, it in { self.dark, self.glow, self.lines, self.few, self.live, self.arcs } do
		show(it.solid, if it.used then frame else nil)
	end
	for _, it in self.boards do
		show(it.solid, if it.of ~= nil and self.sidedIn == self.count then frame else nil)
	end
	local grid = self.mesh
	if grid ~= nil then
		show(grid.solid, if grid.seen == self.count then frame else nil)
	end
	for _, orbit in self.orbits do
		show(orbit.solid, if orbit.seen == self.count then frame else nil)
	end
end

function Surface.settled(self: Surface): boolean
	return self.whole
end

-- Lets go of all the meshes. They are made again when they are wanted.
function Surface.free(self: Surface)
	for _, it in { self.dark, self.glow, self.lines, self.few, self.live, self.arcs } do
		self.gone[it] = true
		drop(it.solid)
	end
	for _, it in self.boards do
		self.gone[it] = true
		drop(it.solid)
	end
	self.boards, self.sided, self.lively = {}, {}, {}
	if self.mesh ~= nil then
		self.gone[self.mesh] = true
		drop(self.mesh.solid)
		self.mesh = nil
	end
	for _, orbit in self.orbits do
		self.gone[orbit] = true
		drop(orbit.solid)
	end
	table.clear(self.orbits)
	self.dark = pool(1, 7, FAN, 1, true, SPARE)
	self.lines = pool(2, 24, QUADS, 1, false, 0)
	self.few = pool(2.5, 24, QUADS, 1, false, FEW)
	self.live = pool(2.25, 24, QUADS, 1, false, LIVE)
	self.glow = pool(1.5, 7, FAN, 1, false, 2)
	self.arcs = pool(4, ARC * 2, STRIP, ARC, false, SPARE)
	self.last = nil
end

return Surface
