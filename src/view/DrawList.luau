--!strict
-- Rodustry: original file (GPL-3.0).
-- The draw list: what a frame draws, in order, as data. It is the Batch the ported drawing code draws into (Core.batch),
-- in the place of upstream's SpriteBatch (tracker reason gl-rendering), and it behaves as that one does: with sorting
-- on, draws wait until a flush, which puts them in order of their layer, keeping the order of draws on one layer, and
-- runs the runnables among them where they fall.
--
-- A frame: list:begin(), draw, list:finish(). Then the commands are 0 to list.count - 1, first drawn first:
--
--   for i = 0, list.count - 1 do
--     local kind = list:kind(i)
--     if kind == DrawList.SPRITE then
--       local x, y, width, height, rotation = list:rect(i) -- the center, in world units; degrees, counterclockwise
--       local texture = list:source(i)                     -- the Texture: its name is the sprite's id
--       local u, v, u2, v2 = list:uv(i)                    -- the part of it to show: 0, 0, 1, 1 is all of it
--     elseif kind == DrawList.QUAD then                    -- four corners, each with its own color
--     ...
--
-- The kinds:
--   SPRITE   a region of a texture: rect(i) places it, uv(i) is the region, color(i) and mixColor(i) tint it. source(i)
--            is the Texture, or nil for a region without one. The region itself isn't kept: upstream cuts one it reuses.
--            image(i) is a Pixmap of the texture's pixels, for one made as the game runs, such as a canvas's.
--   QUAD     four corners of a texture: corner(i, n) gives each one's place, color and texture coordinates. source(i) is
--            the Texture.
--   The rest are steps between draws, with source(i) what they are about:
--   PROJECTION and TRANSFORM   the matrix (a copy) from here on.
--   STENCIL  "begin", "contents" or "end": what is drawn after "begin" masks what is drawn after "contents".
--   BLIT     a shader over the whole screen: source(i) is { texture = Texture or nil, shader = the shader }.
--   CALL     a step the drawing code gives a renderer (list:call): { name = string, ... }. These are:
--     "list"         draws list, which was drawn once and is kept: a chunk of the floor or of cached blocks. The table is
--                    the same each frame until what it shows changes, so what a host makes of it can be kept by it.
--                    disposed says it is out of use. A chunk's also has a spot, a string that stays when the chunk is
--                    drawn anew into another table, and its layer: no two spots of one layer touch. A chunk of the
--                    floor's has its x and y in chunks, and chunk, which holds the chunk's steps by their layer's id
--                    from 1, or false. One with a sheet, a string, is thousands of sprites in the box area (left,
--                    bottom, right, top), which a host may bake: it takes the place of the last one with that sheet.
--     "bufferBegin"  what follows, to "bufferEnd", goes into buffer (FrameBuffer), which is first filled with the color
--                    clear if there is one. "bufferEnd" goes back to what was drawn into before.
--     "scissor"      ScissorStack's: what follows is cut to x, y, width, height, in pixels of what is drawn into, or to
--                    nothing without them.
--     "points"       ParticleRenderer's dots, whose header says what is in vertices.
--     "clear"        fills what is drawn into, the screen or a buffer, with the color clear: a logic display's.
--     "lightBegin", "lightEnd"  LightRenderer's.
--     "mesh"         a mesh in 3D space (src/core/arc/graphics/Mesh says what it holds): the planets are drawn with these.
--     "gl"           what OpenGL does from here on: a viewport, and for meshes depth, blending and a texture
--                    (src/core/arc/graphics/Gl).
--     "bloomBegin", "bloomPause", "bloomEnd"  the scene between them glows (src/core/arc/graphics/g2d/Bloom).
--     "board"        what stands in its place and turns from picture to picture (Board.luau), if the list has a board.
--
--   PICTURE  what a unit drew on one layer, kept from an earlier frame (Pictures.luau), if the list has pictures: source(i) is a
--            sealed list of sprites and quads, and set(i) where to put it.
--   CELLS    many cells of sheets (Sheets, Bursts) on one layer, if the list has files: source(i) is a File. Most of what moves in a crowd is
--            these, and there is nothing more to ask of one, so they have no records: a renderer shows all of them in one loop.
--
-- A buffer keeps what is in it from frame to frame, and some are drawn into as a world loads, between two frames. So
-- a host reads every frame's list, and calls begin() for the next as soon as it has read one.
--
-- A sprite's colors are ABGR ints, as upstream's vertices hold them (alpha's lowest bit is always 0). The pixel is
-- color * mix(texture, mixColor.rgb, mixColor.a), alpha from the texture. A width or height below 0 flips the sprite.
--
-- look(i) is the look of the unit, building or player that a sprite or a quad is a part of, or nil: { skin, nameStyle }, ids
-- that a server gave it (src/view/Appearances). The game draws all of them alike, and a renderer makes of the ids what it
-- likes. Rodustry's own is in roblox/client/render/WorldView.
--
-- setPaint(paint) has what is drawn from now on show the sprites of a skin that the client paints itself (src/view/Paints), until setPaint(nil).
-- Those are other textures from the start, so no look says so, and what keeps a drawing or shows it takes them as any others.
--
-- Everything a draw needs is in one buffer, so drawing a sprite makes no table. The list keeps its memory between
-- frames. One that is drawn once and kept (newList) is sealed after: a list with no more memory than it needs. If it is one of
-- many of the same few things, and seldom read, as a map's floor is, it is packed: that takes an eighth.
local Batch = require("../core/arc/graphics/g2d/Batch")
local Blending = require("../core/arc/graphics/Blending")
local Color = require("../core/arc/graphics/Color")
local Mat = require("../core/arc/math/Mat")
local Mathf = require("../core/arc/math/Mathf")
local Num = require("../core/java/Num")

local readf32, writef32 = buffer.readf32, buffer.writef32
local readu32, writeu32, readi32 = buffer.readu32, buffer.writeu32, buffer.readi32
local readstring = buffer.readstring
local readu8, writeu8, writeu16 = buffer.readu8, buffer.writeu8, buffer.writeu16

local DrawList = setmetatable({}, Batch)
DrawList.__index = DrawList

export type DrawList = any

DrawList.SPRITE = 1
DrawList.QUAD = 2
DrawList.PROJECTION = 3
DrawList.TRANSFORM = 4
DrawList.STENCIL = 5
DrawList.BLIT = 6
DrawList.CALL = 7
DrawList.PICTURE = 8
DrawList.CELLS = 9

-- Whether an entity that is to draw can be seen, or nil: then it is drawn (Reach.sees, which a client sets).
DrawList.sees = nil :: ((entity: any) -> boolean)?
-- What a client does between two units that are drawn together, or two crowds (Pictures.group): it may let a frame end.
DrawList.rests = nil :: (() -> ())?
-- The look of what draws now, or nil.
DrawList.who = nil :: { skin: string?, nameStyle: string? }?

-- The textures of the paint that is set, by those they stand in for, or nil.
type Painted = { [any]: any }
local painted: Painted? = nil

-- Returns what was set before, for its `of`.
function DrawList.setPaint(paint: { of: Painted }?): Painted?
	local before = painted
	painted = if paint ~= nil then paint.of else nil
	return before
end

local SPRITE, QUAD = 1, 2
local WHITE, CLEAR = Color.whiteFloatBits, Color.clearFloatBits

-- A record's bytes: kind (u8) at 0, at 1 whether it is a sprite that isn't turned or flipped and has no mix color, look or pixels of its
-- own (u8, 1 if it is sure to be so), the layer (f32) at 4, the mix color (u32) at 8, then
--   for a sprite, its color (u32) at 12 and x, y, originX, originY, width, height, rotation, u, v, u2, v2 (f32) from 16;
--   for a quad, x, y, color, u, v for each corner, 20 bytes each, from 12;
--   for a picture, x and y at 16 and its turn at 40, where a sprite has them.
-- roblox/client/render/SpriteFrame reads them too, and has STRIDE again.
local STRIDE = 92

local bits = buffer.create(4)
-- What a layer sorts by: Float.floatToRawIntBits(z + 16f).
local function keyOf(z: number): number
	writef32(bits, 0, z)
	writef32(bits, 0, readf32(bits, 0) + 16)
	return readi32(bits, 0)
end
DrawList.keyOf = keyOf

-- The cells of sheets that a frame draws on one layer, in the order they were drawn. They lie where the first of them was drawn among what
-- else is on that layer.
export type File = {
	z: number,
	count: number,
	-- By cell, from 1: which, and its texture's part, where its middle is, and its turn in degrees.
	regions: { any },
	xs: { number },
	ys: { number },
	turns: { number },
	-- Its color as 32 bits, its red in the lowest 8.
	colors: { number },
	-- What owns it, as a record.
	owners: { number },
	-- Those after each other that are of one texture and one size are a run: the first cell of each, the cells' size, and how far one goes
	-- from its middle at most, however it is turned.
	runs: number,
	starts: { number },
	widths: { number },
	heights: { number },
	reaches: { number },
	-- The texture of the last run.
	texture: any,
	-- Whether each is a unit (apart), and how many times as far as others they may be off.
	whole: boolean,
	slack: number,
	-- Whether all of them are on one level, but for what a region's `lift` has it higher (Spills): then they take one from all others, not many.
	flat: boolean,
}

-- room: for how many records it has room at first, 256 without it. One that is full takes twice as much.
function DrawList.new(room: number?): DrawList
	local self: any = setmetatable({}, DrawList)
	Batch.construct(self)
	self.data = buffer.create(STRIDE * (room or 256))
	-- How many records data holds, drawn or waiting.
	self.records = 0
	-- By record, from 1: what it draws, its Blending, and the shader set when it was drawn, or false.
	self.sources = {} :: { any }
	-- By record, the image its texture had when it was drawn, or false for one without pixels.
	self.images = {} :: { any }
	self.blendings = {} :: { any }
	-- Whether a sealed list has one for all.
	self.oneBlending = false
	self.shaders = {} :: { any }
	-- By record, the look of what drew it. Few have one, and looked says whether any has.
	self.looks = {} :: { [number]: any }
	self.looked = false
	-- What owns a record (Batch.own): 0, or the number of an entity from 1, with where it was as it drew.
	self.owners = {} :: { number }
	self.owner = 0
	self.owned = 0
	self.entities = {} :: { any }
	self.entityX = {} :: { number }
	self.entityY = {} :: { number }
	-- The records drawn, in order, from 1.
	self.order = {} :: { number }
	self.count = 0

	self.sort = false
	self.flushing = false
	self.intZ = Num.floatToRawIntBits(16)
	-- The draws that wait for a flush, from 1: a record's number or a runnable, with its sorting key and blending.
	self.requests = {} :: { any }
	self.requestZ = {} :: { number }
	self.requestBlending = {} :: { any }
	self.numRequests = 0
	-- Reused by each flush.
	self.keys = {} :: { number }
	-- A renderer that shows a board's step gives the list one (Board.new). Without it, what stands is drawn as any sprite.
	self.board = nil :: any
	-- One that shows pictures gives it what keeps them (Pictures.new). Without it, every unit draws itself.
	self.pictures = nil :: any
	-- One that shows sheets gives it what has effects as one sprite each (Bursts.new).
	self.bursts = nil :: any
	-- The same for puddles (Spills.new).
	self.spills = nil :: any
	-- The same for the lasers of power nodes (Lasers.new).
	self.lasers = nil :: any
	-- Whether the renderer shows files (File). Without that a cell is drawn as any sprite. Those of this frame by their layer, all there ever
	-- were, and how many of these are in use.
	self.filed = false
	-- Who was asked already whether it is one of a crowd, and isn't (Pictures.group).
	self.asked = nil :: any
	self.fileOf = {} :: { [number]: File }
	-- Those that are for units alone (apart), by their layer too, and what lies over them.
	self.wholeOf, self.overOf = {} :: { [number]: File }, {} :: { [number]: File }
	self.files = {} :: { File }
	self.fileCount = 0
	return self
end

-- Starts a frame: an empty list. The state (color, matrices, sorting) stays as it was, as a SpriteBatch's does.
function DrawList.begin(self: DrawList)
	self.numRequests = 0
	self.records = 0
	self.count = 0
	table.clear(self.requests)
	table.clear(self.sources)
	self.owner, self.owned = 0, 0
	if self.looked then
		self.looked = false
		table.clear(self.looks)
	end
	if self.fileCount > 0 then
		for n = 1, self.fileCount do
			local file = self.files[n]
			file.count, file.runs, file.texture = 0, 0, nil
		end
		self.fileCount = 0
		table.clear(self.fileOf)
		table.clear(self.wholeOf)
		table.clear(self.overOf)
	end
	if self.board ~= nil then
		self.board:next()
	end
end

-- Ends a frame: what still waits is drawn.
function DrawList.finish(self: DrawList)
	self:flush()
	if self.board ~= nil then
		self.board:sweep()
	end
end

-- The number of a new record of the given kind, from 0.
local function record(self: DrawList, kind: number, source: any): number
	local r = self.records
	local at = r * STRIDE
	local data = self.data
	if at + STRIDE > buffer.len(data) then
		local grown = buffer.create(buffer.len(data) * 2)
		buffer.copy(grown, 0, data, 0, at)
		self.data = grown
		data = grown
	end
	self.records = r + 1
	writeu16(data, at, kind)
	writef32(data, at + 4, self.zField)
	self.sources[r + 1] = source
	self.blendings[r + 1] = self.blending
	self.owners[r + 1] = self.owner
	if DrawList.who ~= nil then
		self.looks[r + 1] = DrawList.who
		self.looked = true
	end
	return r
end

-- Puts a record on the list.
local function emit(self: DrawList, r: number)
	local count = self.count + 1
	self.count = count
	self.order[count] = r
	local shader = self.customShader
	-- One whose parameters change from draw to draw gives a copy of them (Shaders.capture).
	self.shaders[r + 1] = if shader == nil then false elseif shader.capture then shader:capture() else shader
end

-- Draws a record now, or has it wait for the flush.
local function submit(self: DrawList, what: any)
	local n = self.numRequests + 1
	self.numRequests = n
	self.requests[n] = what
	self.requestZ[n] = self.intZ
	self.requestBlending[n] = self.blending
end

-- A step between draws: never sorted, since what changes state flushes first.
local function step(self: DrawList, kind: number, source: any)
	emit(self, record(self, kind, source))
end

function DrawList.setSort(self: DrawList, sort: boolean)
	if self.sort ~= sort then
		self:flush()
	end
	self.sort = sort
end

function DrawList.setShader(self: DrawList, shader: any?, apply: boolean?)
	if not self.flushing and self.sort then
		error(
			"IllegalArgumentException: Shaders cannot be set while sorting is enabled. Set shaders inside Draw.run(...).",
			2
		)
	end
	Batch.setShader(self, shader, apply)
end

function DrawList.setBlending(self: DrawList, blending: any)
	self.blending = blending
end

function DrawList.z(self: DrawList, z: number)
	if z == self.zField then
		return
	end
	self.zField = z
	self.intZ = keyOf(z)
end

function DrawList.discard(_self: DrawList)
	-- Upstream's drops what isn't on the GPU yet but keeps the requests that wait. Nothing here is on a GPU: what is on
	-- the list stays.
end

function DrawList.draw(
	self: DrawList,
	region: any,
	x: number,
	y: number,
	originX: number,
	originY: number,
	width: number,
	height: number,
	rotation: number
)
	local texture = region.texture
	if painted ~= nil and texture ~= nil then
		texture = painted[texture] or texture
	end
	local r = record(self, SPRITE, texture)
	self.images[r + 1] = texture ~= nil and texture.image or false
	local data, at = self.data, r * STRIDE
	writef32(data, at + 8, self.mixColorPacked)
	writef32(data, at + 12, self.colorPacked)
	writef32(data, at + 16, x)
	writef32(data, at + 20, y)
	writef32(data, at + 24, originX)
	writef32(data, at + 28, originY)
	writef32(data, at + 32, width)
	writef32(data, at + 36, height)
	writef32(data, at + 40, rotation)
	writef32(data, at + 44, region.u)
	writef32(data, at + 48, region.v)
	writef32(data, at + 52, region.u2)
	writef32(data, at + 56, region.v2)
	if self.sort and not self.flushing then
		submit(self, r)
	else
		emit(self, r)
	end
end

-- White, as a file has it.
local PLAIN = 0xfeffffff
DrawList.PLAIN = PLAIN

-- The file of a layer in this frame. One is only drawn into while the list sorts.
function DrawList.file(self: DrawList, z: number, among: { [number]: File }?): File
	local files = among or self.fileOf
	local file = files[z]
	if file ~= nil then
		return file
	end
	local count = self.fileCount + 1
	self.fileCount = count
	file = self.files[count]
	if file == nil then
		file = {
			z = z,
			count = 0,
			regions = {},
			xs = {},
			ys = {},
			turns = {},
			colors = {},
			owners = {},
			runs = 0,
			starts = {},
			widths = {},
			heights = {},
			reaches = {},
			texture = nil,
			whole = false,
			slack = 1,
			flat = false,
		}
		self.files[count] = file
	end
	file.z = z
	files[z], file.whole, file.slack, file.flat = file, false, 1, false
	local before, key, owner = self.zField, self.intZ, self.owner
	self.zField, self.intZ, self.owner = z, keyOf(z), 0
	submit(self, record(self, DrawList.CELLS, file))
	self.zField, self.intZ, self.owner = before, key, owner
	return file
end

-- The file of the units on a layer that are one cell each (Wholes), which a renderer may show a little off, and one for what lies over them.
function DrawList.apart(self: DrawList, z: number): (File, File)
	local whole = self:file(z, self.wholeOf)
	whole.whole = true
	return whole, self:file(z, self.overOf)
end

-- Has the file's next cells be of a texture, a size and a reach.
function DrawList.run(file: File, texture: any, width: number, height: number, reach: number)
	local n = file.runs
	if
		n > 0
		and file.texture == texture
		and file.widths[n] == width
		and file.heights[n] == height
		and file.reaches[n] == reach
	then
		return
	end
	n += 1
	file.runs, file.texture = n, texture
	file.starts[n], file.widths[n], file.heights[n], file.reaches[n] = file.count + 1, width, height, reach
end

-- Draws a cell of a sheet in a color, as draw does with that and no mix color.
function DrawList.cell(
	self: DrawList,
	region: any,
	x: number,
	y: number,
	originX: number,
	originY: number,
	width: number,
	height: number,
	rotation: number,
	packed: number
)
	if not self.filed or not self.sort or self.flushing or DrawList.who ~= nil then
		local color, mix = self.colorPacked, self.mixColorPacked
		self.colorPacked, self.mixColorPacked = packed, CLEAR
		self:draw(region, x, y, originX, originY, width, height, rotation)
		self.colorPacked, self.mixColorPacked = color, mix
		return
	end
	local file = self:file(self.zField)
	local halfX, halfY = width / 2, height / 2
	local dx, dy = halfX - originX, halfY - originY
	x += originX
	y += originY
	if dx ~= 0 or dy ~= 0 then
		local angle = math.rad(rotation)
		local cos, sin = math.cos(angle), math.sin(angle)
		x += cos * dx - sin * dy
		y += sin * dx + cos * dy
	end
	DrawList.run(
		file,
		region.texture,
		width,
		height,
		if rotation % 90 == 0 and halfX == halfY then halfX else math.sqrt(halfX * halfX + halfY * halfY)
	)
	local n = file.count + 1
	file.count = n
	file.regions[n], file.xs[n], file.ys[n], file.turns[n], file.owners[n] = region, x, y, rotation, self.owner
	if packed == WHITE then
		file.colors[n] = PLAIN
	else
		writef32(bits, 0, packed)
		file.colors[n] = readu32(bits, 0)
	end
end

-- A file as a list of sprites, for a renderer that can't show it as it is.
function DrawList.unfile(self: DrawList, i: number): DrawList
	local file: File = self:source(i)
	local out = DrawList.new(math.max(file.count, 1))
	out.zField = file.z
	for run = 1, file.runs do
		local width, height = file.widths[run], file.heights[run]
		for n = file.starts[run], (if run < file.runs then file.starts[run + 1] - 1 else file.count) do
			out.owner = file.owners[n]
			writeu32(bits, 0, file.colors[n])
			out.colorPacked = readf32(bits, 0)
			out:draw(
				file.regions[n],
				file.xs[n] - width / 2,
				file.ys[n] - height / 2,
				width / 2,
				height / 2,
				width,
				height,
				file.turns[n]
			)
		end
	end
	-- So that who shows it asks for the owners.
	out.owned = self.owned
	return out
end

-- What z(z) and draw(region, x, y, 0, 0, width, height, 0) do together, for the many small ones that have a layer each. z is a float.
function DrawList.drawAt(self: DrawList, region: any, x: number, y: number, width: number, height: number, z: number)
	if z ~= self.zField then
		self.zField = z
		self.intZ = keyOf(z)
	end
	local texture = region.texture
	local r = record(self, SPRITE, texture)
	self.images[r + 1] = texture ~= nil and texture.image or false
	local data, at = self.data, r * STRIDE
	writef32(data, at + 8, self.mixColorPacked)
	writef32(data, at + 12, self.colorPacked)
	writef32(data, at + 16, x)
	writef32(data, at + 20, y)
	writef32(data, at + 24, 0)
	writef32(data, at + 28, 0)
	writef32(data, at + 32, width)
	writef32(data, at + 36, height)
	writef32(data, at + 40, 0)
	writef32(data, at + 44, region.u)
	writef32(data, at + 48, region.v)
	writef32(data, at + 52, region.u2)
	writef32(data, at + 56, region.v2)
	if width > 0 and height > 0 and self.mixColorPacked == CLEAR and DrawList.who == nil and not self.images[r + 1] then
		writeu8(data, at + 1, 1)
	end
	if self.sort and not self.flushing then
		local n = self.numRequests + 1
		self.numRequests = n
		self.requests[n] = r
		self.requestZ[n] = self.intZ
		self.requestBlending[n] = self.blending
	else
		emit(self, r)
	end
end

-- Has something that stands in its place show the picture `frame` (from 0) of regions, as all of its kind do now, x and y its middle.
-- owner's field `standing` is the board's. False if it has to be drawn as a sprite: there is no board, or it doesn't look as the
-- picture does, is on another layer than the others or out of step with its kind, or a flush has drawn the others, as it is over those.
function DrawList.stand(
	self: DrawList,
	owner: any,
	regions: { any },
	kind: number,
	frame: number,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number
): boolean
	local board = self.board
	if
		board == nil
		or not self.sort
		or self.flushing
		or self.colorPacked ~= WHITE
		or self.mixColorPacked ~= CLEAR
		or self.blending ~= Blending.normal
		or self.customShader ~= nil
		or self.owner ~= 0
		or DrawList.who ~= nil
		or painted ~= nil
	then
		return false
	end
	local turn = board.turn
	if board.stepped ~= turn then
		board.stepped, board.z = turn, self.zField
		submit(self, record(self, DrawList.CALL, board.step))
	elseif board.z ~= self.zField or board.drawn == turn then
		return false
	end
	local member = owner.standing
	if member ~= nil and member.board == board then
		local group = member.group
		if
			group ~= nil
			and group.regions == regions
			and group.kind == kind
			and member.x == x
			and member.y == y
			and member.width == width
			and member.height == height
			and member.rotation == rotation
		then
			if group.turn ~= turn then
				group.turn, group.frame = turn, frame
			elseif group.frame ~= frame then
				return false
			end
			member.turn = turn
			return true
		end
	end
	return board:join(owner, regions, kind, frame, x, y, width, height, rotation)
end

-- Quads of 24 numbers, 6 a corner, or one of 20: 5 a corner, with no mix color, as the floor's batch takes them.
function DrawList.drawVertices(self: DrawList, texture: any, vertices: { number }, offset: number, count: number)
	local size = if count == 20 then 5 else 6
	for first = offset, offset + count - 1, size * 4 do
		local r = record(self, QUAD, texture)
		self.images[r + 1] = texture ~= nil and texture.image or false
		local data, at = self.data, r * STRIDE
		writef32(data, at + 8, if size == 5 then 0 else vertices[first + 6])
		for corner = 0, 3 do
			local from, to = first + corner * size, at + 12 + corner * 20
			writef32(data, to, vertices[from + 1])
			writef32(data, to + 4, vertices[from + 2])
			writef32(data, to + 8, vertices[from + 3])
			writef32(data, to + 12, vertices[from + 4])
			writef32(data, to + 16, vertices[from + 5])
		end
		if self.sort and not self.flushing then
			submit(self, r)
		else
			emit(self, r)
		end
	end
end

-- Has a picture where it goes now, for Pictures: a request that waits for the flush.
function DrawList.again(self: DrawList, picture: any, x: number, y: number, turn: number)
	local r = record(self, DrawList.PICTURE, picture)
	self.images[r + 1] = false
	local data, at = self.data, r * STRIDE
	writef32(data, at + 4, picture.z)
	writef32(data, at + 16, x)
	writef32(data, at + 20, y)
	writef32(data, at + 40, turn)
	local n = self.numRequests + 1
	self.numRequests = n
	self.requests[n], self.requestZ[n], self.requestBlending[n] = r, picture.key, self.blending
end

-- Takes back the last requests, for Pictures: all but so many of them, and of the records.
function DrawList.rewind(self: DrawList, requests: number, records: number)
	for n = self.numRequests, requests + 1, -1 do
		self.requests[n] = nil
	end
	for n = self.records, records + 1, -1 do
		self.sources[n] = nil
	end
	self.numRequests, self.records = requests, records
end

function DrawList.own(self: DrawList, entity: any?): boolean
	local pictures = self.pictures
	if entity == nil then
		if pictures ~= nil then
			pictures:take(self)
		end
		self.owner, painted = 0, nil
		return true
	elseif
		self.filed
		and pictures ~= nil
		and entity.mounts ~= nil
		and entity ~= self.asked
		and self.sort
		and not self.flushing
		and pictures:join(self, entity)
	then
		return false
	elseif DrawList.sees ~= nil and not DrawList.sees(entity) then
		return false
	end
	local n = self.owned + 1
	self.owned, self.owner = n, n
	self.entities[n], self.entityX[n], self.entityY[n] = entity, entity.x, entity.y
	if entity.mounts ~= nil then
		local paint = entity.paint
		if paint ~= nil then
			painted = paint.of
		end
		if pictures ~= nil and self.sort and not self.flushing and pictures:again(self, entity) then
			self.owner, painted = 0, nil
			return false
		end
	end
	if
		self.bursts ~= nil
		and entity.effect ~= nil
		and self.sort
		and not self.flushing
		and self.bursts:again(self, entity)
	then
		self.owner = 0
		return false
	end
	if
		self.spills ~= nil
		and entity.liquid ~= nil
		and entity.components.PuddleComp
		and self.sort
		and not self.flushing
		and self.spills:again(self, entity)
	then
		self.owner = 0
		return false
	end
	return true
end

-- Has a finished list's entities elsewhere than where they drew, by their numbers from 1: all that they own goes along.
function DrawList.shift(self: DrawList, xs: { number }, ys: { number })
	local owners, fromX, fromY, data = self.owners, self.entityX, self.entityY, self.data
	for r = 0, self.records - 1 do
		local owner = owners[r + 1]
		if owner == 0 then
			continue
		end
		local dx, dy = xs[owner] - fromX[owner], ys[owner] - fromY[owner]
		if dx == 0 and dy == 0 then
			continue
		end
		local at = r * STRIDE
		local kind = readu8(data, at)
		if kind == SPRITE then
			writef32(data, at + 16, readf32(data, at + 16) + dx)
			writef32(data, at + 20, readf32(data, at + 20) + dy)
		elseif kind == QUAD then
			for corner = at + 12, at + 72, 20 do
				writef32(data, corner, readf32(data, corner) + dx)
				writef32(data, corner + 4, readf32(data, corner + 4) + dy)
			end
		end
	end
	for n = 1, self.fileCount do
		local file = self.files[n]
		local fileX, fileY = file.xs, file.ys
		for i, owner in file.owners do
			if i > file.count then
				break
			elseif owner ~= 0 then
				fileX[i] += xs[owner] - fromX[owner]
				fileY[i] += ys[owner] - fromY[owner]
			end
		end
	end
	for n = 1, self.owned do
		fromX[n], fromY[n] = xs[n], ys[n]
	end
end

function DrawList.drawRunnable(self: DrawList, request: () -> ())
	if self.sort and not self.flushing then
		local who, owner, paint = DrawList.who, self.owner, painted
		submit(
			self,
			if who == nil
					and owner == 0
					and painted == nil
				then request
				else function()
					local before, beforePaint = DrawList.who, painted
					DrawList.who, self.owner, painted = who, owner, paint
					request()
					DrawList.who, self.owner, painted = before, 0, beforePaint
				end
		)
	else
		request()
	end
end

-- More requests than wait for any flush. A layer's key times this and a request's number make one number that sorts by the layer,
-- then in the order of the draws, as upstream's stable sort does. It is whole: a key has 32 bits, and a double holds 53.
local MANY = 2 ^ 21

-- The port's: after a frame that failed as it drew, forgets what waited and stops sorting, wherever the fault was.
function DrawList.abandon(self: DrawList)
	-- What was being drawn in its order is half done, and flush() would never begin again.
	self.flushing = false
	self.board = nil
	self.pictures, self.lasers, self.spills = nil, nil, nil
	self:begin()
	self.sort = false
end

function DrawList.flush(self: DrawList)
	if self.flushing then
		return
	elseif self.filed and self.sort and self.pictures ~= nil then
		self.pictures:spread(self)
	end
	if self.numRequests == 0 then
		return
	end
	self.flushing = true
	if self.board ~= nil and self.board.stepped == self.board.turn then
		self.board.drawn = self.board.turn
	end
	local num = self.numRequests
	local requests, requestZ, requestBlending = self.requests, self.requestZ, self.requestBlending

	-- Items on belts have a layer each, so there may be as many layers as draws.
	local keys = self.keys
	local sorted, last = true, -math.huge
	for i = 1, num do
		local place = requestZ[i] * MANY + i
		keys[i] = place
		if place < last then
			sorted = false
		end
		last = place
	end
	for i = #keys, num + 1, -1 do
		keys[i] = nil
	end
	if not sorted then
		table.sort(keys)
	end

	local preColor, preMixColor = self.colorPacked, self.mixColorPacked
	local preBlending = self.blending
	-- What waited isn't a part of what flushes. Whose it is, it says itself.
	local preWho, preOwner, prePaint = DrawList.who, self.owner, painted
	DrawList.who, self.owner, painted = nil, 0, nil

	for _, place in keys do
		local i = place % MANY
		local request = requests[i]
		if type(request) == "function" then
			self.blending = requestBlending[i]
			request()
		else
			emit(self, request)
		end
	end

	self.colorPacked = preColor
	self.mixColorPacked = preMixColor
	self.blending = preBlending
	DrawList.who, self.owner, painted = preWho, preOwner, prePaint

	table.clear(requests)
	self.numRequests = 0
	self.flushing = false
end

function DrawList.setProjection(self: DrawList, projection: any)
	Batch.setProjection(self, projection)
	step(self, DrawList.PROJECTION, Mat.new(projection))
end

function DrawList.setTransform(self: DrawList, transform: any)
	Batch.setTransform(self, transform)
	step(self, DrawList.TRANSFORM, Mat.new(transform))
end

function DrawList.blit(self: DrawList, texture: any?, shader: any)
	step(self, DrawList.BLIT, { texture = texture, shader = if shader.capture then shader:capture() else shader })
end

function DrawList.stencil(self: DrawList, what: string)
	step(self, DrawList.STENCIL, what)
end

-- A step for the renderer that upstream makes on Gl: { name = "...", ... }. It flushes first, as those do.
function DrawList.call(self: DrawList, what: any)
	self:flush()
	step(self, DrawList.CALL, what)
end

function DrawList.newList(_self: DrawList): DrawList
	return DrawList.new()
end

-- Of sealed lists: the numbers from 0, for one whose records are in the order they were made, and nothing, for what none of
-- its records have.
local inOrder: { number } = table.freeze({})
local NONE: { any } = table.freeze({})

-- Has inOrder reach as far as a list's records.
local function numbered(count: number)
	if #inOrder < count then
		local numbers = table.create(count * 2)
		for n = 1, count * 2 do
			numbers[n] = n - 1
		end
		inOrder = table.freeze(numbers)
	end
end

local function exactly(from: { any }, count: number): { any }
	return table.move(from, 1, count, 1, table.create(count))
end

-- A map's floor is some 260,000 records in 800 lists that are never drawn into again. What a list keeps for its next frame, and
-- what is the same for all its records, takes more than the records do: the list that this gives, to be kept in its place, has
-- only what is read. Drawing into it errors.
function DrawList.seal(self: DrawList): DrawList
	self:flush()
	local records, count = self.records, self.count
	local data = buffer.create(records * STRIDE)
	buffer.copy(data, 0, self.data, 0, records * STRIDE)

	local plain, blending = count == records, self.blendings[1]
	local images, shaders, blendings = false, false, false
	for n = 1, records do
		plain = plain and self.order[n] == n - 1
		images = images or self.images[n] and true or false
		shaders = shaders or self.shaders[n] and true or false
		blendings = blendings or self.blendings[n] ~= blending
	end
	if plain then
		numbered(count)
	end
	return table.freeze(setmetatable({
		data = data,
		records = records,
		count = count,
		order = if plain then inOrder else exactly(self.order, count),
		sources = exactly(self.sources, records),
		images = if images then exactly(self.images, records) else NONE,
		shaders = if shaders then exactly(self.shaders, records) else NONE,
		blendings = if blendings then exactly(self.blendings, records) else { blending },
		oneBlending = not blendings,
		owners = if self.owned > 0 then exactly(self.owners, records) else NONE,
		owned = self.owned,
		looks = self.looks,
		looked = self.looked,
	}, DrawList)) :: any
end

-- What the records of packed lists look like, wherever they are: all of a sprite's record but its x and y, and its texture.
export type Stamps = {
	data: buffer,
	count: number,
	-- By a stamp's number, from 1.
	sources: { any },
	-- A stamp's number, from 0, by its texture and its bytes.
	numbers: { [any]: { [string]: number } },
}

-- A sprite's record without what no sprite has, and what a packed one takes: its stamp's number, its x and its y.
local SPRITE_BYTES, PACKED_BYTES = 60, 12

function DrawList.newStamps(_self: DrawList): Stamps
	return { data = buffer.create(SPRITE_BYTES * 256), count = 0, sources = {}, numbers = {} }
end

-- By a packed list, the same as seal gave it, while anyone has that.
local opened: { [any]: any } = setmetatable({}, { __mode = "kv" }) :: any

-- A packed list is any list to who reads it. What it reads most, data and sources, is made when it is asked for, so whoever
-- reads much of it opens it first.
local Packed = {}
Packed.__index = function(self: any, name: string): any
	if name == "data" or name == "sources" then
		return self:open()[name]
	end
	return DrawList[name]
end

-- seal, for one of many lists that share their stamps (newStamps). One that has more than plain sprites is sealed.
function DrawList.pack(self: DrawList, stamps: Stamps): DrawList
	self:flush()
	local records, count = self.records, self.count
	local data, sources, blending = self.data, self.sources, self.blendings[1]
	local images, shaders, blendings, order = self.images, self.shaders, self.blendings, self.order
	local simple = count == records and self.owned == 0 and not self.looked
	for n = 1, if simple then records else 0 do
		if
			images[n]
			or shaders[n]
			or blendings[n] ~= blending
			or order[n] ~= n - 1
			or sources[n] == nil
			or readu8(data, (n - 1) * STRIDE) ~= SPRITE
		then
			simple = false
			break
		end
	end
	if not simple then
		local sealed = self:seal()
		self.looks = {}
		self:begin()
		return sealed
	end
	numbered(count)

	local packed = buffer.create(records * PACKED_BYTES)
	local numbers = stamps.numbers
	local last: any, ofSource: { [string]: number } = nil, nil :: any
	for n = 0, records - 1 do
		local at, to = n * STRIDE, n * PACKED_BYTES
		local source = sources[n + 1]
		writeu32(packed, to + 4, readu32(data, at + 16))
		writeu32(packed, to + 8, readu32(data, at + 20))
		-- Nobody reads this one again.
		writeu32(data, at + 16, 0)
		writeu32(data, at + 20, 0)
		local bytes = readstring(data, at, SPRITE_BYTES)
		if source ~= last then
			last, ofSource = source, numbers[source]
			if ofSource == nil then
				ofSource = {}
				numbers[source] = ofSource
			end
		end
		local number = ofSource[bytes]
		if number == nil then
			number = stamps.count
			stamps.count = number + 1
			if (number + 1) * SPRITE_BYTES > buffer.len(stamps.data) then
				local grown = buffer.create(buffer.len(stamps.data) * 2)
				buffer.copy(grown, 0, stamps.data)
				stamps.data = grown
			end
			buffer.writestring(stamps.data, number * SPRITE_BYTES, bytes)
			stamps.sources[number + 1] = source
			ofSource[bytes] = number
		end
		writeu32(packed, to, number)
	end
	self:begin()
	return table.freeze(setmetatable({
		packed = packed,
		stamps = stamps,
		records = records,
		count = count,
		order = inOrder,
		images = NONE,
		shaders = NONE,
		blendings = { blending },
		oneBlending = true,
		owners = NONE,
		owned = 0,
		looks = NONE,
		looked = false,
	}, Packed)) :: any
end

-- The list to read, for one that may be packed.
function DrawList.open(self: DrawList): DrawList
	local packed = self.packed
	if packed == nil then
		return self
	end
	local list = opened[self]
	if list ~= nil then
		return list
	end
	local stamps, records = self.stamps, self.records
	local from, of = stamps.data, stamps.sources
	local data, sources = buffer.create(records * STRIDE), table.create(records)
	for n = 0, records - 1 do
		local number = readu32(packed, n * PACKED_BYTES)
		buffer.copy(data, n * STRIDE, from, number * SPRITE_BYTES, SPRITE_BYTES)
		buffer.copy(data, n * STRIDE + 16, packed, n * PACKED_BYTES + 4, 8)
		sources[n + 1] = of[number + 1]
	end
	list = table.freeze(setmetatable({
		data = data,
		records = records,
		count = self.count,
		order = self.order,
		sources = sources,
		images = self.images,
		shaders = self.shaders,
		blendings = self.blendings,
		oneBlending = self.oneBlending,
		owners = self.owners,
		owned = self.owned,
		looks = self.looks,
		looked = self.looked,
	}, DrawList))
	opened[self] = list
	return list
end

-- Reading a finished list. i is a command's number, from 0.

function DrawList.kind(self: DrawList, i: number): number
	return readu8(self.data, self.order[i + 1] * STRIDE)
end

function DrawList.source(self: DrawList, i: number): any
	return self.sources[self.order[i + 1] + 1]
end

-- The look of the unit, building or player that drew a sprite or a quad, or nil.
function DrawList.look(self: DrawList, i: number): { skin: string?, nameStyle: string? }?
	return if self.looked then self.looks[self.order[i + 1] + 1] else nil
end

-- For a sprite or a quad of a texture with pixels: the Pixmap it had when it was drawn, or nil.
function DrawList.image(self: DrawList, i: number): any
	return self.images[self.order[i + 1] + 1] or nil
end

function DrawList.blend(self: DrawList, i: number): any
	return self.blendings[if self.oneBlending then 1 else self.order[i + 1] + 1]
end

-- The shader a command draws with, or nil for the plain one.
function DrawList.shader(self: DrawList, i: number): any?
	return self.shaders[self.order[i + 1] + 1] or nil
end

function DrawList.layer(self: DrawList, i: number): number
	return readf32(self.data, self.order[i + 1] * STRIDE + 4)
end

-- The color to mix into the texture's, as an ABGR int.
function DrawList.mixColor(self: DrawList, i: number): number
	return readu32(self.data, self.order[i + 1] * STRIDE + 8)
end

-- A sprite's color, as an ABGR int.
function DrawList.color(self: DrawList, i: number): number
	return readu32(self.data, self.order[i + 1] * STRIDE + 12)
end

-- A sprite as Batch.draw got it: x and y (the bottom left), originX, originY, width, height, rotation.
function DrawList.sprite(self: DrawList, i: number): (number, number, number, number, number, number, number)
	local data, at = self.data, self.order[i + 1] * STRIDE
	return readf32(data, at + 16),
		readf32(data, at + 20),
		readf32(data, at + 24),
		readf32(data, at + 28),
		readf32(data, at + 32),
		readf32(data, at + 36),
		readf32(data, at + 40)
end

-- A picture's place and its turn in degrees. Its sprites were drawn at its x, y and turn.
function DrawList.set(self: DrawList, i: number): (number, number, number)
	local data, at = self.data, self.order[i + 1] * STRIDE
	return readf32(data, at + 16), readf32(data, at + 20), readf32(data, at + 40)
end

-- A picture's sprites where a command has it, as a list of its own, for what can't put all of them there as one.
function DrawList.unfold(self: DrawList, i: number): DrawList
	local picture = self:source(i)
	local x, y, turn = self:set(i)
	local by = turn - picture.turn
	local cos, sin = math.cos(math.rad(by)), math.sin(math.rad(by))
	local out: any = setmetatable({}, DrawList)
	for key, value in picture do
		out[key] = value
	end
	out.data = buffer.create(picture.count * STRIDE)
	buffer.copy(out.data, 0, picture.data, 0, picture.count * STRIDE)
	for n = 0, picture.count - 1 do
		if picture:kind(n) == QUAD then
			for corner = 0, 3 do
				local cornerX, cornerY = picture:corner(n, corner)
				local dx, dy = cornerX - picture.x, cornerY - picture.y
				local at = n * STRIDE + 12 + corner * 20
				writef32(out.data, at, x + cos * dx - sin * dy)
				writef32(out.data, at + 4, y + sin * dx + cos * dy)
			end
			continue
		end
		local middleX, middleY, width, height, rotation = picture:rect(n)
		local dx, dy = middleX - picture.x, middleY - picture.y
		local at = n * STRIDE
		writef32(out.data, at + 16, x + cos * dx - sin * dy - width / 2)
		writef32(out.data, at + 20, y + sin * dx + cos * dy - height / 2)
		writef32(out.data, at + 24, width / 2)
		writef32(out.data, at + 28, height / 2)
		writef32(out.data, at + 40, rotation + by)
	end
	return out
end

-- The part of its texture a sprite shows: u, v, u2, v2, v downward from the top.
function DrawList.uv(self: DrawList, i: number): (number, number, number, number)
	local data, at = self.data, self.order[i + 1] * STRIDE
	return readf32(data, at + 44), readf32(data, at + 48), readf32(data, at + 52), readf32(data, at + 56)
end

-- A sprite's center, width, height and rotation in degrees, whatever origin it turned around.
function DrawList.rect(self: DrawList, i: number): (number, number, number, number, number)
	local x, y, originX, originY, width, height, rotation = self:sprite(i)
	if Mathf.zero(rotation) then
		return x + width / 2, y + height / 2, width, height, 0
	end
	local dx, dy = width / 2 - originX, height / 2 - originY
	local cos, sin = Mathf.cosDeg(rotation), Mathf.sinDeg(rotation)
	return x + originX + cos * dx - sin * dy, y + originY + sin * dx + cos * dy, width, height, rotation
end

-- A quad's corner n, from 0: its x, y, color (an ABGR int), u and v. A sprite's are the corners upstream's
-- SpriteBatch.constructVertices gives it: bottom left, top left, top right, bottom right.
function DrawList.corner(self: DrawList, i: number, n: number): (number, number, number, number, number)
	local data, at = self.data, self.order[i + 1] * STRIDE
	if readu8(data, at) == QUAD then
		at += 12 + n * 20
		return readf32(data, at),
			readf32(data, at + 4),
			readu32(data, at + 8),
			readf32(data, at + 12),
			readf32(data, at + 16)
	end
	local left, up, u2, v2 = self:uv(i)
	local color = readu32(data, at + 12)
	local x, y, originX, originY, width, height, rotation = self:sprite(i)
	local right, top = n >= 2, n == 1 or n == 2
	local u, v = if right then u2 else left, if top then up else v2
	local fx, fy = if right then width else 0, if top then height else 0
	if Mathf.zero(rotation) then
		return x + fx, y + fy, color, u, v
	end
	fx -= originX
	fy -= originY
	local cos, sin = Mathf.cosDeg(rotation), Mathf.sinDeg(rotation)
	return cos * fx - sin * fy + x + originX, sin * fx + cos * fy + y + originY, color, u, v
end

-- An ABGR int's red, green, blue and alpha, from 0 to 255. Alpha is stretched from the 0 to 254 a packed color can hold, as upstream's shader does.
function DrawList.components(abgr: number): (number, number, number, number)
	local alpha = bit32.rshift(abgr, 24) * (255 / 254)
	return bit32.band(abgr, 0xff),
		bit32.band(bit32.rshift(abgr, 8), 0xff),
		bit32.band(bit32.rshift(abgr, 16), 0xff),
		alpha
end

return DrawList
