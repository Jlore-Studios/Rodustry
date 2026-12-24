--!strict
-- Rodustry: original file (GPL-3.0).
-- The ways to show a sprite, a cell of a page of images, flat in the world, for tools/probe's probes. A page here has
-- CELLS by CELLS cells of pictures: a colored disc with clear corners, and a white mark at its left top.
--
--   local sprite = Ways.gui(page, cell, 0.4)     a part TILE studs wide with it. sprite.part is still nowhere
--   sprite.turn                                  how far to turn the part around +Y for the picture's top to be at -Z
--# selene: allow(undefined_variable)
local AssetService = game:GetService("AssetService")

local Ways = {}

local CELLS, PIXELS = 16, 32
Ways.CELLS = CELLS

export type Page = { content: Content, size: number }

export type Sprite = {
	part: BasePart,
	turn: number,
	-- What it is turned by before that, if its top face isn't what is seen.
	tilt: CFrame?,
	decal: Decal?,
	label: ImageLabel?,
	gui: SurfaceGui?,
}

-- How many different cells a scene shows.
Ways.PICTURES = 40

-- A page of its own color, of sides pixels a side: the cells again and again, if that is more than they take. Its content can't be edited, as an uploaded image's.
local function paint(hue: number, sides: number): Page
	local size = CELLS * PIXELS
	local pixels = buffer.create(size * size * 4)
	for cell = 0, CELLS * CELLS - 1 do
		local color = Color3.fromHSV((hue + cell * 0.13) % 1, 0.7, 0.9)
		local disc = bit32.bor(
			math.round(color.R * 255),
			bit32.lshift(math.round(color.G * 255), 8),
			bit32.lshift(math.round(color.B * 255), 16),
			0xff000000
		)
		local left, top = cell % CELLS * PIXELS, cell // CELLS * PIXELS
		for y = 0, PIXELS - 1 do
			for x = 0, PIXELS - 1 do
				local dx, dy = x - PIXELS / 2 + 0.5, y - PIXELS / 2 + 0.5
				local pixel = if x > 1
						and x < 9
						and y > 1
						and y < 9
					then 0xffffffff
					elseif dx * dx + dy * dy < 200 then disc
					else 0
				buffer.writeu32(pixels, ((top + y) * size + left + x) * 4, pixel)
			end
		end
	end
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(sides, sides) })
	for y = 0, sides - size, size do
		for x = 0, sides - size, size do
			image:WritePixelsBuffer(Vector2.new(x, y), Vector2.new(size, size), pixels)
		end
	end
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(image))
	if result ~= Enum.CreateContentResult.Success then
		return { content = Content.fromObject(image), size = sides }
	end
	image:Destroy()
	return { content = content, size = sides }
end

local kept: { [number]: { Page } } = {}
-- So many pages, which are kept, of sides pixels a side: as many as the cells take, without it.
function Ways.pages(count: number, sides: number?): { Page }
	local wide = sides or CELLS * PIXELS
	local pages = kept[wide] or {}
	kept[wide] = pages
	while #pages < count do
		table.insert(pages, paint(#pages * 0.077, wide))
		task.wait()
	end
	return table.move(pages, 1, count, 1, {})
end

-- A cell's texture coordinates: left, top, and the width of one.
local function coordinates(cell: number): (number, number, number)
	return cell % CELLS / CELLS, cell // CELLS / CELLS, 1 / CELLS
end

function Ways.part(size: number): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.SmoothPlastic
	part.Size = Vector3.new(size, 0.001, size)
	return part
end

-- A part of one color, without a picture.
function Ways.plain(_page: Page, cell: number, size: number): Sprite
	local part = Ways.part(size)
	part.Color = Color3.fromHSV(cell * 0.13 % 1, 0.7, 0.9)
	return { part = part, turn = 0, tilt = nil, decal = nil, label = nil, gui = nil }
end

-- A disc of one color, which needs no picture: a cylinder, whose axis is its X.
function Ways.disc(_page: Page, cell: number, size: number): Sprite
	local part = Ways.part(size) :: Part
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.001, size, size)
	part.Color = Color3.fromHSV(cell * 0.13 % 1, 0.7, 0.9)
	return { part = part, turn = 0, tilt = CFrame.Angles(0, 0, math.pi / 2), decal = nil, label = nil, gui = nil }
end

-- The same, half clear.
function Ways.faint(page: Page, cell: number, size: number): Sprite
	local sprite = Ways.plain(page, cell, size)
	sprite.part.Transparency = 0.5
	return sprite
end

-- A part that nobody sees.
function Ways.clear(page: Page, cell: number, size: number): Sprite
	local sprite = Ways.plain(page, cell, size)
	sprite.part.Transparency = 1
	return sprite
end

-- As the game's PartBackend: an ImageLabel on a SurfaceGui on a clear part.
function Ways.gui(page: Page, cell: number, size: number): Sprite
	local sprite = Ways.clear(page, cell, size)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(64, 64)
	local label = Ways.label(page, cell)
	label.Size = UDim2.fromScale(1, 1)
	label.Parent = gui
	gui.Parent = sprite.part
	sprite.turn, sprite.label, sprite.gui = -math.pi / 2, label, gui
	return sprite
end

-- A cell on an ImageLabel, for whatever gui.
function Ways.label(page: Page, cell: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.ImageContent = page.content
	label.ImageRectOffset = Vector2.new(cell % CELLS * PIXELS, cell // CELLS * PIXELS)
	label.ImageRectSize = Vector2.new(PIXELS, PIXELS)
	return label
end

local function withDecal(sprite: Sprite, decal: Decal, page: Page): Sprite
	decal.Face = Enum.NormalId.Top
	decal.TextureContent = page.content
	decal.Parent = sprite.part
	sprite.decal, sprite.turn = decal, math.pi
	return sprite
end

-- A Decal with all of the page.
function Ways.whole(page: Page, cell: number, size: number): Sprite
	return withDecal(Ways.clear(page, cell, size), Instance.new("Decal"), page)
end

-- A Decal with a cell of it, by UVScale and UVOffset. Mirrored, its scale is below 0.
function Ways.decal(page: Page, cell: number, size: number, mirrored: boolean?): Sprite
	local decal = Instance.new("Decal")
	local u, v, wide = coordinates(cell)
	decal.UVScale = Vector2.new(if mirrored then -wide else wide, wide)
	decal.UVOffset = Vector2.new(if mirrored then u + wide else u, v)
	return withDecal(Ways.clear(page, cell, size), decal, page)
end

-- A Texture whose tile is the whole page, so large that the part shows a cell of it. Mirrored by UVScale, which a Texture has too.
function Ways.texture(page: Page, cell: number, size: number, mirrored: boolean?): Sprite
	local texture = Instance.new("Texture")
	local u, v, wide = coordinates(cell)
	local tile = size / wide
	texture.StudsPerTileU, texture.StudsPerTileV = tile, tile
	texture.OffsetStudsU, texture.OffsetStudsV = u * tile, v * tile
	if mirrored then
		texture.UVScale, texture.UVOffset = Vector2.new(-1, 1), Vector2.new(2 * u + wide, 0)
	end
	return withDecal(Ways.clear(page, cell, size), texture, page)
end

-- Adds a square to a mesh, flat, with a cell of a page. Its corners go from the left top counterclockwise, seen from above.
function Ways.square(
	mesh: EditableMesh,
	x: number,
	y: number,
	z: number,
	size: number,
	cell: number,
	mirrored: boolean?
): { number }
	local half = size / 2
	local u, v, wide = coordinates(cell)
	local left, right = u, u + wide
	if mirrored then
		left, right = right, left
	end
	-- A little higher at one side than at the other: a mesh without a height can't be sized.
	local corners = {
		mesh:AddVertex(Vector3.new(x - half, y + 0.0005, z - half)),
		mesh:AddVertex(Vector3.new(x - half, y - 0.0005, z + half)),
		mesh:AddVertex(Vector3.new(x + half, y - 0.0005, z + half)),
		mesh:AddVertex(Vector3.new(x + half, y + 0.0005, z - half)),
	}
	local uvs = {
		mesh:AddUV(Vector2.new(left, v)),
		mesh:AddUV(Vector2.new(left, v + wide)),
		mesh:AddUV(Vector2.new(right, v + wide)),
		mesh:AddUV(Vector2.new(right, v)),
	}
	local normal = mesh:AddNormal(Vector3.new(0, 1, 0))
	for _, corner in { { 1, 2, 3 }, { 1, 3, 4 } } do
		local face = mesh:AddTriangle(corners[corner[1]], corners[corner[2]], corners[corner[3]])
		mesh:SetFaceUVs(face, { uvs[corner[1]], uvs[corner[2]], uvs[corner[3]] })
		mesh:SetFaceNormals(face, { normal, normal, normal })
	end
	return corners
end

-- A MeshPart of a finished mesh. fixed: the mesh can't be edited any more, and is gone.
function Ways.meshPart(mesh: EditableMesh, fixed: boolean): MeshPart
	local content = Content.fromObject(mesh)
	if fixed then
		local result, made = AssetService:CreateDataModelContentAsync(content)
		if result == Enum.CreateContentResult.Success then
			content = made
		else
			fixed = false
		end
	end
	local part = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
	if fixed then
		mesh:Destroy()
	end
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.new(1, 1, 1)
	return part
end

-- One part for each cell, of which the others are clones, so that they share the mesh.
local squares: { [string]: MeshPart } = {}
local function squareOf(cell: number, mirrored: boolean?): MeshPart
	local key = `{cell}{if mirrored then "m" else ""}`
	local made: any = squares[key]
	if made == nil then
		local mesh = AssetService:CreateEditableMesh()
		Ways.square(mesh, 0, 0, 0, 1, cell, mirrored)
		made = Ways.meshPart(mesh, true)
		squares[key] = made
	end
	return made:Clone()
end

-- A square MeshPart whose texture coordinates are the cell's, with the page as its texture. A little clear, or Roblox may
-- show the part's color where the picture is clear.
function Ways.mesh(page: Page, cell: number, size: number, mirrored: boolean?): Sprite
	local part = squareOf(cell, mirrored)
	part.Size = Vector3.new(size, 0.001, size)
	part.TextureContent = page.content
	part.Transparency = 0.02
	return { part = part, turn = 0, tilt = nil, decal = nil, label = nil, gui = nil }
end

-- The same with all of its color.
function Ways.meshSolid(page: Page, cell: number, size: number): Sprite
	local sprite = Ways.mesh(page, cell, size)
	sprite.part.Transparency = 0
	return sprite
end

-- The same mesh, clear, with the page on a Decal.
function Ways.meshDecal(page: Page, cell: number, size: number, mirrored: boolean?): Sprite
	local part = squareOf(cell, mirrored)
	part.Size = Vector3.new(size, 0.001, size)
	part.Transparency = 1
	local sprite: Sprite = { part = part, turn = 0, tilt = nil, decal = nil, label = nil, gui = nil }
	withDecal(sprite, Instance.new("Decal"), page)
	sprite.turn = 0
	return sprite
end

-- Where the n-th of count sprites is, in studs: spread over what the camera sees of a screen 911 by 416, on ten levels.
function Ways.at(n: number, count: number, high: number): (number, number, number)
	local wide = high * 2.19
	local columns = math.ceil(math.sqrt(count * wide / high))
	local rows = math.ceil(count / columns)
	local column, row = (n - 1) % columns, (n - 1) // columns
	return (column + 0.5) / columns * wide - wide / 2, (n * 7 % 10) * 0.03, (row + 0.5) / rows * high - high / 2
end

return Ways
