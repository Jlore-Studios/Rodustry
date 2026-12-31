--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets (PlanetRenderer), from the steps it leaves in a draw list: a ViewportFrame with a mesh for each body, which
-- stays from frame to frame, an image for each atmosphere, and what is drawn over them as a list of flat draws (Flat).
--
--   local shown = scene:step(source, left, bottom, width, height)    a "gl", "mesh" or bloom step, and the box it goes in
--
-- Lines apart from a scene (the loading screen's planet) are flat, and shown at once: there is only shown.list then.
-- The step that ends a scene gives what to show, one over the other: shown.frame, shown.airs and shown.list.
--
--   scene:settled()    whether there is nothing left to do for the last scene
--   scene:again()      does some more for it, and gives what to show
--   scene:next()       each frame of the screen ends with this. After scene.keeps of them that didn't show the scene (IDLE, unless who
--                      shows it says more), it lets go of all it has made: a client has 80 MB for all the meshes and images it can edit
--   scene:spare()      a world goes, and no more than IDLE frames count from here on
--
-- A body's mesh is read and made once. That takes a while, a part of it each frame, and the body shows when all of it is there. One is
-- made after another: while it can grow, a mesh takes 10 MB, however small it is, and then what it needs. The
-- light is Globe's, a color to a tile: the frame itself lights nothing. Each frame works out some tiles anew, and only
-- once the light or the camera has moved by as much as can be seen (TURNED). So the light may be some frames late.
--
-- What lies on a planet are meshes too (Surface), if PlanetRenderer.marks has it come by name. The ViewportFrame goes with the
-- planet that is looked at, so what goes around the sun with it stands still there, and a map that is turned moves its camera, the
-- sky and nothing else. Nothing is told that is as it was. While the camera moves (MOVES) the light and the air follow later.
--
-- What it doesn't show as upstream has it: nothing glows (bloom), and an atmosphere lies over a moon that is before it.
local Air = require("./Air")
local Assets = require("./Assets")
local Editable = require("./Editable")
local Eye = require("./Eye")
local Fills = require("./Fills")
local Flat = require("./Flat")
local Globe = require("./Globe")
local Solid = require("./Solid")
local Surface = require("./Surface")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DrawList =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("DrawList")) :: any
local PlanetRenderer = require(
	ReplicatedStorage:WaitForChild("Rodustry")
		:WaitForChild("core")
		:WaitForChild("graphics")
		:WaitForChild("g3d")
		:WaitForChild("PlanetRenderer")
) :: any
local PlanetMarks = require(
	ReplicatedStorage:WaitForChild("Rodustry")
		:WaitForChild("core")
		:WaitForChild("graphics")
		:WaitForChild("g3d")
		:WaitForChild("PlanetMarks")
) :: any

local Scene = {}
Scene.__index = Scene

-- How many studs a unit of the planets' space is. The sky is around all that is within the camera's reach, 150 units, and
-- no part may be larger than 2048 studs.
local STUDS = 4
local SKY = 1000
-- An EditableMesh takes 20,000 triangles. Roblox takes in all of one again when any of it is told, so a planet is in some smaller ones.
local MOST_TRIANGLES = 3000
-- How many frames are between two large meshes that are told anything while the camera stands: for the light as it goes on, and for what
-- is late.
local SELDOM, SOON = 30, 2
-- How many triangles to make, of whatever bodies, before a frame gets to go by, and how many to light a frame.
local TRIANGLES_AT_ONCE, LIT_AT_ONCE = 1500, 1500
-- By how much of 255 a tile's color may be off.
local DIM = 2
-- How clear a body's pieces are until all of it is there. Roblox takes in a mesh when it first draws it, and would all of a planet's in one frame: so
-- each is drawn from when it is made. Black this clear is no step of 255.
local COMES = 0.998
-- An atmosphere's image: its sides at least and at most, how many of the screen's pixels go to one of its own, and how
-- many of its own are drawn a frame.
local SMALL, LARGE, COARSE, AIR_AT_ONCE = 16, 128, 4, 640
-- From how many of the screen's pixels to one of a large image's on it gets one twice as fine, once the camera has stood for the first: on a
-- screen of 2560 x 1440 the planet's edge would be seven pixels wide in it.
local FINER = 6
-- How many of them while the camera moves, and how many on a side are one in the first picture there is.
local AIR_MOVED, ROUGH = 128, 4
-- By how much what lights a body changes before its tiles are lit anew: the ways to the light and of the body's axes are 1 long, and
-- the camera is some 5 away. A planet turns by that in two seconds or so.
local TURNED, WENT = 0.01, 0.1
-- By how many times as much it is late.
local LATE = 4
-- The same for an atmosphere's image, whose box and ways are 1 long too. It is a small part of one of its pixels.
local SHIFTED = 1e-3
-- By how much the camera's place from the planet it looks at, in units, or the way it looks changes from one picture to the next while a player
-- turns or zooms the map, and for how many more it counts as moved: a pointer isn't heard of in each frame.
local MOVES, STAYS = 2e-3, 6
-- What is less than this, in studs, is no move of the camera or of a body.
local STANDS, BODY_STANDS = 1e-4, 1e-3
-- How many frames a body that isn't drawn keeps its mesh.
local KEEP = 1200
-- How many frames all of them keep theirs when none is drawn, if who shows them says nothing else (scene.keeps).
local IDLE = 120

-- The sides of the sky: the image, the way to it, the way up on it and the way across it. OpenGL's cube is mirrored for who is inside it. An
-- image can't be here, so the whole sky is, from left to right.
local SIDES = {
	{ image = "right", out = Vector3.new(-1, 0, 0), up = Vector3.new(0, 1, 0), across = Vector3.new(0, 0, 1) },
	{ image = "left", out = Vector3.new(1, 0, 0), up = Vector3.new(0, 1, 0), across = Vector3.new(0, 0, -1) },
	{ image = "top", out = Vector3.new(0, 1, 0), up = Vector3.new(0, 0, -1), across = Vector3.new(1, 0, 0) },
	{ image = "bottom", out = Vector3.new(0, -1, 0), up = Vector3.new(0, 0, 1), across = Vector3.new(1, 0, 0) },
	{ image = "front", out = Vector3.new(0, 0, 1), up = Vector3.new(0, 1, 0), across = Vector3.new(1, 0, 0) },
	{ image = "back", out = Vector3.new(0, 0, -1), up = Vector3.new(0, 1, 0), across = Vector3.new(-1, 0, 0) },
}

-- One of a body's meshes, and the number that each of its tiles' color has in it.
-- waits: the tiles whose colors it is yet to be told. put: whether it has been where the body is.
type Piece = {
	mesh: EditableMesh,
	part: MeshPart?,
	model: Model?,
	colors: { [number]: number },
	waits: { [number]: boolean },
	put: boolean,
}

type Body = {
	-- Nil until its tiles have been read, which takes some twenty frames.
	globe: Globe.Globe?,
	mesh: any,
	pieces: { Piece },
	-- By tile, from 1.
	pieceOf: { Piece },
	ready: boolean,
	gone: boolean,
	seen: number,
	-- The next tile to light, how many more there are to do, and what they were lit by.
	next: number,
	left: number,
	-- Whether what lit them changed by much, and not as a planet turns.
	late: boolean,
	by: { number },
	-- The way to the light, and to the camera with the body's axes, as they were then. from: as they are now.
	lit: { number },
	seenFrom: { number },
	from: { number },
	alpha: number,
	-- Where its parts were put.
	placed: { number },
	place: CFrame?,
	shown: boolean,
}

type Sky = {
	folder: string,
	shown: boolean,
	parts: { { part: BasePart, model: Model, out: Vector3, up: Vector3, across: Vector3 } },
}

type Picture = {
	image: EditableImage?,
	size: number,
	-- What it was drawn by.
	by: { number },
	-- Whether it is the first there was, which is rough.
	rough: boolean,
	-- The next one, of which some rows are drawn each frame. The one before is seen until it is whole.
	next: { size: number, pixels: buffer, row: number, box: Air.Box, eye: Eye.Eye, uniforms: any }?,
	spare: buffer?,
	box: Air.Box,
	seen: number,
	-- Whether the camera moved since the last one was begun, and whether a finer one is to come.
	went: boolean,
	finer: boolean,
}

export type Shown = {
	frame: ViewportFrame?,
	-- The sectors that are filled, and over them the atmospheres, each in its box in the list's units: the middle, the
	-- width and the height.
	airs: { { image: EditableImage, x: number, y: number, width: number, height: number } },
	list: any,
}

export type Scene = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		version: number,
		pause: () -> (),
		frame: ViewportFrame,
		camera: Camera,
		-- By the buffer of a mesh's vertices.
		bodies: { [buffer]: Body },
		pictures: { [number]: Picture },
		sky: Sky?,
		list: any,
		fills: Fills.Fills,
		surface: Surface.Surface,
		-- The camera as it was told, and for how many more pictures it counts as moved.
		seen: { number },
		-- The body that the ViewportFrame goes with, and where that was as it came to be looked at.
		home: { of: any, x: number, y: number, z: number },
		sized: number,
		looked: { number },
		turns: number,
		-- The frame in which a large mesh was told something last.
		toldAt: number,
		backed: number,
		lines: any,
		count: number,
		-- The scene that is being drawn.
		open: boolean,
		texture: any,
		culls: boolean,
		-- Whether what comes is hidden by what is nearer: not once the glow is laid over the bodies.
		tests: boolean,
		wait: { any },
		-- The meshes of the last one, and how it was seen.
		done: { any },
		view: Flat.View?,
		-- Whether all of it was there when it was shown last.
		whole: boolean,
		skyDrawn: boolean,
		airs: number,
		-- What makes the meshes that are to be made, and whether they are being made.
		queue: { () -> () },
		building: boolean,
		-- How many triangles were made since a frame went by.
		made: number,
		-- How many of them come before the bodies'.
		early: number,
		-- Whether it was shown in this frame of the screen, and how many it wasn't since.
		used: boolean,
		idle: number,
		-- For how many it keeps its meshes.
		keeps: number,
		-- Whether a world went since it was shown, and it keeps them no longer than IDLE.
		short: boolean,
	},
	Scene
))

-- pause lets a frame go by (task.wait).
function Scene.new(assets: Assets.Assets, pause: () -> ()): Scene
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Planets"
	-- What a part shows is its own color.
	frame.Ambient = Color3.new(1, 1, 1)
	frame.LightColor = Color3.new(0, 0, 0)
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BorderSizePixel = 0
	local camera = Instance.new("Camera")
	camera.Parent = frame
	frame.CurrentCamera = camera
	local self: Scene
	self = setmetatable({
		assets = assets,
		version = assets.version,
		pause = pause,
		frame = frame,
		camera = camera,
		bodies = {},
		pictures = {},
		sky = nil :: Sky?,
		list = DrawList.new(),
		fills = Fills.new(),
		surface = Surface.new(pause, function(run: () -> ())
			-- Before the bodies, which take forty frames.
			self:make(run, true)
		end),
		seen = {},
		home = { of = nil, x = 0, y = 0, z = 0 },
		sized = -1,
		looked = {},
		turns = 0,
		toldAt = -SELDOM,
		backed = -1,
		lines = DrawList.new(),
		count = 0,
		open = false,
		texture = nil :: any,
		culls = false,
		tests = true,
		wait = {},
		done = {},
		view = nil :: Flat.View?,
		whole = false,
		skyDrawn = false,
		airs = 0,
		queue = {},
		building = false,
		made = 0,
		early = 0,
		used = false,
		idle = 0,
		keeps = IDLE,
		short = false,
	}, Scene)
	return self
end

-- Whether numbers are what they were, which they are from here on.
local function kept(by: { number }, ...: any): boolean
	local n, same = 0, true
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if type(value) == "table" then
			for _, one in value do
				n += 1
				if by[n] ~= one then
					by[n], same = one, false
				end
			end
		else
			n += 1
			if by[n] ~= value then
				by[n], same = value, false
			end
		end
	end
	return same
end

-- The same, but as long as each number is within some of what it was, all of them stay.
local function near(by: { number }, most: number, ...: any): boolean
	local n = 0
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if type(value) == "table" then
			for _, one in value do
				n += 1
				if by[n] == nil or math.abs(by[n] - one) > most then
					kept(by, ...)
					return false
				end
			end
		else
			n += 1
			if by[n] == nil or math.abs(by[n] - value) > most then
				kept(by, ...)
				return false
			end
		end
	end
	return true
end

-- By how much any of some numbers is off, and they are what they are now if that is more than some of it.
local function off(by: { number }, most: number, now: { number }): number
	local much = 0
	for n, one in now do
		much = math.max(much, if by[n] == nil then math.huge else math.abs(by[n] - one))
	end
	if much > most then
		table.move(now, 1, #now, 1, by)
	end
	return much
end

local function colorOf(packed: number): Color3
	return Color3.new(packed % 256 / 255, packed // 256 % 256 / 255, packed // 65536 / 255)
end

-- Makes a body's meshes, a few tiles a frame.
local function build(self: Scene, body: Body, globe: Globe.Globe, finish: () -> ())
	local positions, triangles, tiles = globe.positions, globe.triangles, globe.triangleTiles
	local at, last = 1, -1
	-- The colors that the tiles were made with.
	local first = table.create(globe.count, -1)
	while at <= #tiles do
		local mesh = Solid.mesh()
		local piece: Piece = { mesh = mesh, part = nil, model = nil, colors = {}, waits = {}, put = false }
		table.insert(body.pieces, piece)
		-- By the corner's number, the vertex.
		local vertices: { [number]: number } = {}
		local function vertex(corner: number): number
			local had = vertices[corner]
			if had == nil then
				local n = corner * 3
				had = mesh:AddVertex(Vector3.new(positions[n + 1], positions[n + 2], positions[n + 3]) * STUDS)
				vertices[corner] = had
			end
			return had
		end
		local count = 0
		while at <= #tiles and (count < MOST_TRIANGLES or tiles[at] == last) do
			local tile = tiles[at]
			if tile ~= last then
				last = tile
				first[tile + 1] = math.max(globe.told[tile + 1], 0)
				piece.colors[tile] = mesh:AddColor(colorOf(first[tile + 1]), 1)
				body.pieceOf[tile + 1] = piece
			end
			local color, n = piece.colors[tile], (at - 1) * 3
			local face = mesh:AddTriangle(vertex(triangles[n + 1]), vertex(triangles[n + 2]), vertex(triangles[n + 3]))
			mesh:SetFaceColors(face, { color, color, color })
			at += 1
			count += 1
			self.made += 1
			if self.made >= TRIANGLES_AT_ONCE then
				self.made = 0
				self.pause()
				if body.gone then
					return
				end
			end
		end
		local solid = Solid.make(mesh, globe.reach * STUDS, function(): boolean
			return body.gone
		end)
		if solid == nil then
			return
		end
		solid.part.Transparency = COMES
		piece.mesh, piece.part, piece.model = solid.mesh, solid.part, solid.model
	end
	finish()
	if body.gone then
		return
	end
	-- What was lit since a tile's color was made, a piece a frame, and what was meanwhile once the body is there (tell).
	local function late(piece: Piece): { number }
		local out = {}
		for tile in piece.colors do
			if globe.told[tile + 1] >= 0 and globe.told[tile + 1] ~= first[tile + 1] then
				table.insert(out, tile)
			end
		end
		return out
	end
	for _, piece in body.pieces do
		local missed = late(piece)
		for _, tile in missed do
			first[tile + 1] = globe.told[tile + 1]
			piece.mesh:SetColor(piece.colors[tile], colorOf(first[tile + 1]))
		end
		if #missed > 0 then
			self.pause()
			if body.gone then
				return
			end
		end
	end
	for _, piece in body.pieces do
		for _, tile in late(piece) do
			piece.waits[tile] = true
		end
	end
	body.ready = true
end

-- Makes the meshes that wait for it.
local function work(self: Scene)
	self.building = true
	-- Until all that the frame wants is in it, for the small ones to be first.
	self.pause()
	while self.queue[1] ~= nil do
		(table.remove(self.queue, 1) :: () -> ())()
	end
	self.building = false
end

-- Has a function that makes a mesh run beside the frames, once those before it are done.
function Scene.make(self: Scene, run: () -> (), first: boolean?)
	if first then
		self.early += 1
		table.insert(self.queue, self.early, function()
			self.early = math.max(self.early - 1, 0)
			run()
		end)
	else
		table.insert(self.queue, run)
	end
	if not self.building then
		task.spawn(work :: any, self)
	end
end

local function drop(self: Scene, key: buffer, body: Body)
	self.bodies[key] = nil
	body.gone = true
	for _, piece in body.pieces do
		if piece.model ~= nil then
			piece.model:Destroy()
		end
		piece.mesh:Destroy()
	end
end

-- Works out the colors of some of a body's tiles, if what lights them isn't what it was. Its meshes are told them by tell. They stay as the
-- camera moves, once there are any.
local function light(body: Body, shader: any, budget: number, moves: boolean): number
	local uniforms, globe = shader.uniforms, body.globe
	if globe == nil or (moves and body.ready) then
		return 0
	end
	local much
	if shader.name == "planet" then
		-- Where the camera is matters by its way from the body, as the light does by the body's axes.
		local m, eye, from = uniforms.u_trans, uniforms.u_campos, body.from
		for n = 1, 3 do
			from[n] = eye[n] - m[12 + n]
			from[3 + n], from[6 + n], from[9 + n] =
				m[n] / TURNED * WENT, m[4 + n] / TURNED * WENT, m[8 + n] / TURNED * WENT
		end
		much = if kept(body.by, uniforms.u_ambientColor, uniforms.u_emissive) then 0 else math.huge
		much = math.max(much, off(body.lit, TURNED, uniforms.u_lightdir) / TURNED)
		much = math.max(much, off(body.seenFrom, WENT, from) / WENT)
	elseif shader.name == "clouds" then
		much = if kept(body.by, uniforms.u_ambientColor) then 0 else math.huge
		much = math.max(much, off(body.lit, TURNED, uniforms.u_lightdir) / TURNED)
	else
		much = if kept(body.by, 1) then 0 else math.huge
	end
	if much > 1 then
		body.left = globe.count
		body.late = body.late or much > LATE
	end
	local count = math.min(budget, body.left)
	if count <= 0 then
		return 0
	end
	body.left -= count
	local function changed(tile: number)
		if body.ready then
			local piece = body.pieceOf[tile + 1]
			if piece ~= nil then
				piece.waits[tile] = true
			end
		end
	end
	local first = body.next
	local now = math.min(count, globe.count - first)
	globe:shade(shader.name, uniforms, first, now, changed, DIM)
	if count > now then
		globe:shade(shader.name, uniforms, 0, count - now, changed, DIM)
	end
	body.next = (first + count) % globe.count
	return count
end

-- Whether a large mesh may be told something now, so many frames after the last one that was. If so, it is.
local function may(self: Scene, frames: number): boolean
	if self.turns > 0 or self.count - self.toldAt < frames then
		return false
	end
	self.toldAt = self.count
	return true
end

-- Tells one of a body's meshes the colors that it is yet to be told, all of them at once, if it may. Whether there is nothing left.
local function tell(self: Scene, body: Body): boolean
	local globe = body.globe
	if globe == nil or not body.ready or body.left > 0 then
		return false
	end
	local waits = false
	for _, piece in body.pieces do
		if next(piece.waits) == nil then
			continue
		end
		if waits or not may(self, if body.late then SOON else SELDOM) then
			return false
		end
		waits = true
		for tile in piece.waits do
			piece.mesh:SetColor(piece.colors[tile], colorOf(globe.told[tile + 1]))
		end
		table.clear(piece.waits)
	end
	body.late = false
	return true
end

local function bodyOf(self: Scene, step: any): Body
	local body = self.bodies[step.vertices]
	if body ~= nil then
		return body
	end
	local new: Body = {
		globe = nil,
		mesh = step.mesh,
		pieces = {},
		pieceOf = {},
		ready = false,
		gone = false,
		seen = 0,
		next = 0,
		left = 0,
		late = false,
		by = {},
		lit = {},
		seenFrom = {},
		from = {},
		alpha = 1 - COMES,
		placed = {},
		place = nil :: CFrame?,
		shown = false,
	}
	self.bodies[step.vertices] = new
	self:make(function()
		if new.gone then
			return
		end
		local function make()
			local globe = Globe.of(step, function()
				self.pause()
				if new.gone then
					error("gone")
				end
			end)
			new.globe = globe
			-- The frames light it as it is made (finish), and what they haven't got to by then is done here, so that it never shows without
			-- its colors.
			build(self, new, globe, function()
				-- Once round: while the camera goes on there are always some to light anew.
				for _ = 0, globe.count // LIT_AT_ONCE do
					if light(new, step.shader, LIT_AT_ONCE, false) < LIT_AT_ONCE then
						break
					end
					self.pause()
					if new.gone then
						return
					end
				end
			end)
		end
		local ok, err = pcall(make :: any)
		if not ok and not new.gone then
			warn(`Rodustry: a planet has no mesh: {err}`)
		end
	end)
	return new
end

-- moved: whether the camera isn't where it was. middle: where it is.
local function showSky(self: Scene, middle: Vector3, moved: boolean, folder: string)
	local sky = self.sky
	if sky == nil or sky.folder ~= folder or self.version ~= self.assets.version then
		self.version = self.assets.version
		if sky ~= nil then
			for _, side in sky.parts do
				side.model:Destroy()
			end
		end
		local new: Sky = { folder = folder, shown = true, parts = {} }
		for _, side in SIDES do
			local asset = self.assets:get(`{folder}{side.image}.png`)
			if asset ~= nil then
				local part = Instance.new("Part")
				Solid.plain(part)
				part.Transparency = 1
				part.Size = Vector3.new(SKY * 2, SKY * 2, 0.05)
				local decal = Instance.new("Decal")
				decal.Face = Enum.NormalId.Front
				decal.Texture = asset.image
				decal.Parent = part
				local model = Solid.alone(part)
				model.Parent = self.frame
				table.insert(
					new.parts,
					{ part = part :: BasePart, model = model, out = side.out, up = side.up, across = side.across }
				)
			end
		end
		self.sky, sky, moved = new, new, true
	end
	assert(sky, "Scene: no sky")
	if not moved then
		return
	end
	for _, side in sky.parts do
		side.part.CFrame = CFrame.fromMatrix(middle + side.out * SKY, side.across, side.up, side.out)
	end
end

-- Draws some of an atmosphere's image. Returns how many pixels of it, and the image with what it covers.
local function drawAir(self: Scene, step: any, view: Flat.View, budget: number, moves: boolean): (number, Picture?)
	local uniforms, eye = step.shader.uniforms, view.eye
	local model = uniforms.u_model
	local box = Air.box(eye, model[13], model[14], model[15], uniforms.u_outerRadius)
	if box == nil then
		return 0, nil
	end
	self.airs += 1
	local wide = math.max((box.right - box.left) * view.width, (box.top - box.bottom) * view.height) / 2
	-- In steps, so that zooming makes few.
	local size = SMALL
	while size < LARGE and size * COARSE < wide do
		size *= 2
	end
	local picture = self.pictures[self.airs]
	local rough = false
	if picture == nil then
		-- All of the first one is there at once, if roughly.
		picture = {
			image = Editable.new(size, size),
			size = size,
			by = {},
			rough = true,
			next = nil,
			spare = nil,
			box = box,
			seen = 0,
			went = true,
			finer = false,
		}
		self.pictures[self.airs], rough = picture, true
		if picture.image ~= nil then
			local pixels = buffer.create(size * size * 4)
			Air.write(pixels, size, 0, size, box, eye, uniforms, ROUGH)
			picture.image:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), pixels)
		end
	end
	-- What there is, stretched to where the planet is now.
	picture.box, picture.seen = box, self.count
	if rough or picture.image == nil then
		return (size // ROUGH) ^ 2, picture
	end
	picture.went = picture.went or moves
	local fine = wide > LARGE * FINER
	picture.finer = fine and picture.size <= LARGE
	if fine and not picture.went then
		size = LARGE * 2
	end
	local new = picture.next
	if new ~= nil and moves and new.size > LARGE then
		-- It would take too long now.
		picture.next, new = nil, nil
	end
	if new == nil then
		local same = near(
			picture.by,
			SHIFTED,
			box.left,
			box.right,
			box.bottom,
			box.top,
			eye.forward,
			eye.up,
			uniforms.u_rcampos,
			uniforms.u_light,
			uniforms.u_color,
			uniforms.u_innerRadius,
			uniforms.u_outerRadius
		)
		if same and not picture.rough and (picture.size == size or (fine and picture.size > size)) then
			picture.went = moves
			return 0, picture
		end
		picture.went = moves
		local bytes, pixels = size * size * 4, picture.spare
		if pixels == nil or buffer.len(pixels) ~= bytes then
			pixels = buffer.create(bytes)
			picture.spare = pixels
		end
		-- All of it as it is seen now, however long it takes.
		new = { size = size, pixels = pixels :: buffer, row = 0, box = box, eye = eye, uniforms = uniforms }
		picture.next = new
	end
	assert(new, "Scene: no picture")
	local rows = math.min(new.size - new.row, budget // new.size)
	if rows > 0 then
		Air.write(new.pixels, new.size, new.row, rows, new.box, new.eye, new.uniforms)
		new.row += rows
	end
	if new.row >= new.size then
		picture.next = nil
		picture.rough = false
		if picture.size ~= new.size then
			local image = Editable.new(new.size, new.size)
			picture.size = new.size
			if image == nil then
				-- There is no memory for it, and the old one stays.
				return rows * new.size, picture
			end
			(picture.image :: EditableImage):Destroy()
			picture.image = image
		end
		(picture.image :: EditableImage):WritePixelsBuffer(Vector2.zero, Vector2.new(new.size, new.size), new.pixels)
	end
	return rows * new.size, picture
end

local BODIES = { planet = true, clouds = true, unlit = true, unlitwhite = true, mesh = true }

-- Shows the last scene's meshes, in their order.
local function finish(self: Scene, view: Flat.View): Shown
	local eye, steps = view.eye, self.done
	self.count += 1
	self.used = true
	self.airs, self.skyDrawn, self.whole = 0, false, true
	table.clear(view.balls)
	local list = self.list
	list:begin()
	-- The camera looks at a planet's middle, which goes around its sun. So all is where it is by the space's zero as the planet came to be
	-- looked at, and the ViewportFrame goes with the planet from there on: the body that is nearest to the way the camera looks.
	local ox, oy, oz, least, stays = 0, 0, 0, math.huge, nil :: any
	for _, step in steps do
		if BODIES[step.shader.name] then
			local m = step.shader.uniforms.u_trans
			local x, y, z = m[13] - eye.x, m[14] - eye.y, m[15] - eye.z
			local ahead = eye.forward
			local deep = x * ahead[1] + y * ahead[2] + z * ahead[3]
			local aside = x * x + y * y + z * z - deep * deep
			-- A planet and its clouds have one middle.
			if deep > 0 and aside < least - 1e-6 then
				ox, oy, oz, least, stays = m[13], m[14], m[15], aside, step.vertices
			end
		end
	end
	local home = self.home
	if home.of ~= stays then
		home.of, home.x, home.y, home.z = stays, ox, oy, oz
	end
	ox, oy, oz = ox - home.x, oy - home.y, oz - home.z
	local x, y, z = eye.x - ox, eye.y - oy, eye.z - oz
	local looked, by = self.looked, 0
	for n, value in { x, y, z, eye.forward[1], eye.forward[2], eye.forward[3] } do
		by = math.max(by, math.abs(value - (looked[n] or value)))
		looked[n] = value
	end
	self.turns = if by > MOVES then STAYS else math.max(self.turns - 1, 0)
	local moves = self.turns > 0
	self.whole = not moves
	local middle = Vector3.new(x, y, z) * STUDS
	local up, ahead, right = eye.up, eye.forward, eye.right
	local moved = not near(self.seen, STANDS, x * STUDS, y * STUDS, z * STUDS, up, ahead)
	if moved then
		self.camera.CFrame = CFrame.fromMatrix(
			middle,
			Vector3.new(right[1], right[2], right[3]),
			Vector3.new(up[1], up[2], up[3]),
			Vector3.new(-ahead[1], -ahead[2], -ahead[3])
		)
	end
	if math.abs(self.sized - eye.fov) > 1e-3 then
		self.sized = eye.fov
		self.camera.FieldOfView = eye.fov
	end

	local airs = {}
	local budget, airBudget = LIT_AT_ONCE, if moves or self.surface.makes > 0 then AIR_MOVED else AIR_AT_ONCE
	for _, step in steps do
		local shader = step.shader
		local uniforms = shader.uniforms
		if BODIES[shader.name] then
			local body = bodyOf(self, step)
			body.seen = self.count
			budget -= if body.ready then light(body, shader, budget, moves) else light(body, shader, LIT_AT_ONCE, false)
			self.whole = tell(self, body) and self.whole
			local m = uniforms.u_trans
			local globe = body.globe
			if globe ~= nil and shader.name ~= "clouds" then
				table.insert(view.balls, { x = m[13], y = m[14], z = m[15], radius = globe.radius })
			end
			if globe ~= nil then
				local px, py, pz = (m[13] - ox) * STUDS, (m[14] - oy) * STUDS, (m[15] - oz) * STUDS
				local goes = not near(
					body.placed,
					BODY_STANDS,
					px,
					py,
					pz,
					m[1],
					m[2],
					m[3],
					m[5],
					m[6],
					m[7],
					m[9],
					m[10],
					m[11]
				)
				local place = if goes or body.place == nil
					then CFrame.new(px, py, pz, m[1], m[5], m[9], m[2], m[6], m[10], m[3], m[7], m[11])
					else body.place
				body.place = place
				local alpha = if not body.ready
					then 1 - COMES
					elseif shader.name == "clouds" then globe.alpha * uniforms.u_alpha
					else 1
				for _, piece in body.pieces do
					local part, model = piece.part, piece.model
					if part == nil or model == nil then
						-- It is being made.
						continue
					end
					if goes or not piece.put then
						part.CFrame = place
					end
					if body.alpha ~= alpha then
						part.Transparency = 1 - alpha
					end
					if not body.shown or not piece.put then
						model.Parent = self.frame
					end
					piece.put = true
				end
				body.alpha, body.shown = alpha, true
			end
		elseif shader.name == "atmosphere" then
			local drawn, picture = drawAir(self, step, view, airBudget, moves)
			airBudget -= drawn
			self.whole = self.whole
				and (
					picture == nil
					or picture.image == nil
					or (picture.next == nil and not picture.rough and not picture.finer)
				)
			if picture ~= nil and picture.image ~= nil then
				local box = picture.box
				table.insert(airs, {
					image = picture.image :: EditableImage,
					x = view.left + (box.left + box.right + 2) / 4 * view.width,
					y = view.bottom + (box.bottom + box.top + 2) / 4 * view.height,
					width = (box.right - box.left) / 2 * view.width,
					height = (box.top - box.bottom) / 2 * view.height,
				})
			end
		elseif shader.name == "cubemap" then
			self.skyDrawn = true
			showSky(self, middle, moved, step.texture.name)
		end
	end
	-- What is flat comes over them all, once every body that may hide it is known.
	local fills, balls = self.fills, view.balls
	fills:begin()
	local walls: { number } = {}
	view.fills, view.walls = fills :: any, walls
	local filled: Fills.Placed?, counted = nil, -1
	local function fill()
		filled = fills:finish(view.left, view.bottom, view.left + view.width, view.bottom + view.height)
		counted = fills.count
	end
	local function mesh(step: any)
		Flat.mesh(list, view, step)
		if #walls > 0 then
			fill()
			Flat.walls(list, view)
			table.clear(walls)
		end
	end
	local surface = self.surface
	surface:begin()
	local on: Surface.View? = nil
	-- How a planet is seen, by its matrix.
	local function over(m: { number }): Surface.View
		if on == nil then
			local ex, ey, ez = eye.x - m[13], eye.y - m[14], eye.z - m[15]
			on = {
				x = m[1] * ex + m[2] * ey + m[3] * ez,
				y = m[5] * ex + m[6] * ey + m[7] * ez,
				z = m[9] * ex + m[10] * ey + m[11] * ez,
				eyeX = ex,
				eyeY = ey,
				eyeZ = ez,
				transform = m,
				originX = ox,
				originY = oy,
				originZ = oz,
				pixel = eye.halfHeight * 2 / view.height,
				moves = moves,
				may = function(frames: number): boolean
					return may(self, frames)
				end,
			}
		end
		return on :: Surface.View
	end
	for _, step in steps do
		view.texture, view.culls = step.texture, step.culls
		view.balls = if step.tests then balls else {}
		if step.shader.name == "planetgrid" then
			if not (PlanetRenderer.marks and surface:grid(step, over(step.shader.uniforms.u_trans))) then
				Flat.grid(list, view, step)
			end
		elseif step.shader.name == "marks" then
			local renderer = step.marks.renderer
			if not surface:marks(renderer, step, over(step.shader.uniforms.u_trans)) then
				for _, one in PlanetMarks.meshes(renderer, step) do
					mesh(one)
				end
			end
		elseif step.shader.name == "vertexbatch" then
			mesh(step)
		end
	end
	surface:finish(self.frame)
	self.whole = self.whole and surface:settled()
	view.balls = balls
	list:finish()
	if fills.count ~= counted then
		fill()
	end
	if filled ~= nil then
		-- The light is added to them (PlanetRenderer.renderTransparent).
		table.insert(airs, 1, filled)
	end

	for key, body in self.bodies do
		if body.seen ~= self.count then
			if body.mesh.disposed or self.count - body.seen > KEEP then
				drop(self, key, body)
			elseif body.shown then
				body.shown = false
				for _, piece in body.pieces do
					if piece.model ~= nil then
						piece.model.Parent = nil
					end
				end
			end
		end
	end
	for n, picture in self.pictures do
		if self.count - picture.seen > KEEP then
			if picture.image ~= nil then
				picture.image:Destroy()
			end
			self.pictures[n] = nil
		end
	end

	local backed = if self.skyDrawn then 0 else 1
	if self.backed ~= backed then
		self.backed = backed
		self.frame.BackgroundTransparency = backed
	end
	local sky = self.sky
	if sky ~= nil and sky.shown ~= self.skyDrawn then
		sky.shown = self.skyDrawn
		for _, side in sky.parts do
			side.model.Parent = if self.skyDrawn then self.frame else nil
		end
	end
	return { frame = self.frame, airs = airs, list = list }
end

-- OpenGL's, in src/core/arc/graphics/Gl.
local DEPTH_BUFFER, DEPTH_TEST, CULL_FACE, TRIANGLES = 0x100, 0x0B71, 0x0B44, 4

-- Heeds a step, for a box in the list's units. Gives what to show once a scene has ended.
function Scene.step(self: Scene, source: any, left: number, bottom: number, width: number, height: number): Shown?
	if source.name == "mesh" then
		if self.open then
			local held = table.clone(source)
			held.texture, held.culls, held.tests = self.texture, self.culls, self.tests
			table.insert(self.wait, held)
		elseif source.shader.name == "mesh" and source.primitive ~= TRIANGLES then
			local list = self.lines
			list:begin()
			Flat.mesh(list, {
				eye = Eye.of(source.shader.uniforms.u_proj),
				balls = {},
				left = left,
				bottom = bottom,
				width = width,
				height = height,
				culls = false,
				texture = nil,
			}, source)
			list:finish()
			return { frame = nil, airs = {}, list = list }
		end
	elseif source.name == "gl" then
		local call = source.call
		if call == "clear" and bit32.btest(source.mask, DEPTH_BUFFER) then
			self.open, self.texture, self.culls, self.tests = true, nil, false, true
			table.clear(self.wait)
		elseif call == "bindTexture" then
			self.texture = source.texture
		elseif call == "enable" and source.cap == CULL_FACE then
			self.culls = true
		elseif call == "disable" and source.cap == CULL_FACE then
			self.culls = false
		elseif call == "disable" and source.cap == DEPTH_TEST and self.open then
			self.tests = false
			-- The glow (Bloom.render) does this too, and the sectors' icons come after it.
			if self.culls then
				return nil
			end
			self.open = false
			-- The camera that the bodies were drawn with. The sky's is in the middle of the space.
			for _, held in self.wait do
				if BODIES[held.shader.name] then
					self.wait, self.done = self.done, self.wait
					table.clear(self.wait)
					local view: Flat.View = {
						eye = Eye.of(held.shader.uniforms.u_proj),
						balls = {},
						left = left,
						bottom = bottom,
						width = width,
						height = height,
						culls = false,
						texture = nil,
					}
					self.view = view
					return finish(self, view)
				end
			end
		end
	end
	return nil
end

function Scene.settled(self: Scene): boolean
	self.used = true
	return self.whole and not (self.skyDrawn and self.version ~= self.assets.version)
end

function Scene.again(self: Scene): Shown?
	return if self.view ~= nil then finish(self, self.view) else nil
end

-- Lets go of the meshes and the images.
local function free(self: Scene)
	for key, body in self.bodies do
		drop(self, key, body)
	end
	for _, picture in self.pictures do
		if picture.image ~= nil then
			picture.image:Destroy()
		end
	end
	table.clear(self.pictures)
	self.fills:free()
	self.surface:free()
	self.whole = false
end

function Scene.next(self: Scene)
	if self.used and self.idle > 0 then
		self.short = false
	end
	self.idle = if self.used then 0 else self.idle + 1
	self.used = false
	if self.idle == (if self.short then math.min(IDLE, self.keeps) else self.keeps) then
		free(self)
	end
end

-- A world goes, and the next may need the memory: what is kept for longer than IDLE goes too.
function Scene.spare(self: Scene)
	self.short = true
	if self.idle >= IDLE and self.idle < self.keeps then
		self.idle = self.keeps
		free(self)
	end
end

function Scene.destroy(self: Scene)
	free(self)
	self.frame:Destroy()
end

return Scene
