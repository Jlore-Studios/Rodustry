--!strict
-- Rodustry: original file (GPL-3.0).
-- Textures that repeat (TextureWrap.repeat), on parts and on the screen: what a real draw list asks for, against which
-- point of the image is at each point of the Texture or the ImageLabel that shows it, as Roblox lays their images.
local assert = require("../assert")
local drawn = require("../drawn")
local host = require("./host")
local keep = require("../keep")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local NoiseEffect = require("../../src/core/entities/effect/NoiseEffect") :: any
local Pixmap = require("../../src/core/arc/graphics/Pixmap") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local SchematicImage = (require("../../src/core/ui/dialogs/SchematicsDialog") :: any).SchematicImage
local Space = require("../../roblox/shared/Space")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any
local Weathers = require("../../src/core/content/Weathers") :: any

local Vector3 = roblox.Vector3

type Made = {
	list: any,
	sprites: any,
	folder: any,
	gui: any,
	world: any,
	frame: (draw: () -> (), box: { number }?) -> (),
}

-- Draws into a real list, which is shown on parts, or on a screen.
local function setup(screen: boolean): Made
	local world = host.new()
	world.services.AssetService = pixels.service()
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	local assets = Assets.new()
	assets:add({
		["noiseAlpha.png"] = { image = "rbxassetid://5", width = 128, height = 128 },
		["schematic-background.png"] = { image = "rbxassetid://6", width = 32, height = 32 },
		particle = { image = "rbxassetid://7", width = 32, height = 32 },
	})
	local folder = roblox.Instance.new("Folder")
	local kind = if screen then "ScreenBackend" else "PartBackend"
	local backend = world.load(`roblox/client/render/{kind}`).new(assets, folder)
	local pictures = world.load("roblox/client/render/Images").new(function(): any
		return nil
	end, function(): (number, number)
		return 1, 1
	end)
	local list = drawn.setup()
	local sprites = SpriteFrame.new(backend, { images = pictures })
	local self: any = { list = list, sprites = sprites, folder = folder, gui = backend.gui, world = world }
	function self.frame(draw: () -> (), box: { number }?)
		local seen = box or { -1000, -1000, 1000, 1000 }
		list:begin()
		Draw.reset()
		draw()
		list:finish()
		sprites:show(list, seen[1], seen[2], seen[3], seen[4])
	end
	return self
end

local function noise(name: string?, wrap: string?): any
	local texture = Texture.new(name or "noiseAlpha.png", 128, 128)
	texture:setWrap(Texture.TextureWrap[wrap or "repeat"])
	return texture
end

local function region(texture: any, u: number, v: number, u2: number, v2: number): any
	local made = TextureRegion.new(texture)
	made:set(u, v, u2, v2)
	return made
end

local function all(folder: any, class: string): { any }
	local out = {}
	for _, object in folder:GetDescendants() do
		if object.ClassName == class then
			table.insert(out, object)
		end
	end
	return out
end

-- Which point of its image, in images from the top left of one, is at a point of the world, x and y in its units: a
-- Texture's first image starts at the +X +Z corner of the face, and an offset is into it (render/TopFace).
local function onPart(texture: any, x: number, y: number): (number, number)
	local part = texture.Parent
	local worldX, worldZ = Space.toStuds(x, y)
	local at = part.CFrame:Inverse() * Vector3.new(worldX, part.CFrame.Y, worldZ)
	return (part.Size.X / 2 - at.X + texture.OffsetStudsU) / texture.StudsPerTileU,
		(part.Size.Z / 2 - at.Z + texture.OffsetStudsV) / texture.StudsPerTileV
end

-- The same of a label, x and y in pixels from the bottom left of the screen. Nil outside of its frame, or the label.
local function onLabel(label: any, x: number, y: number): (number?, number?)
	local frame = label.Parent
	local left, down = x - frame.Position.X.Offset, -y - frame.Position.Y.Offset
	if left < 0 or down < 0 or left > frame.Size.X.Offset or down > frame.Size.Y.Offset then
		return nil, nil
	end
	left -= label.Position.X.Offset
	down -= label.Position.Y.Offset
	local size, tile = label.Size, label.TileSize
	if left < 0 or down < 0 or left > size.X.Offset or down > size.Y.Offset then
		return nil, nil
	end
	return left / (tile.X.Scale * size.X.Offset + tile.X.Offset), down / (tile.Y.Scale * size.Y.Offset + tile.Y.Offset)
end

-- How far apart two points of an image that repeats are, in images, along one side.
local function apart(a: number, b: number): number
	return math.abs((a - b + 0.5) % 1 - 0.5)
end

-- What upstream's quad has at a point inside of it, a and b of the way to the right and up: where that is, and the
-- point of the image. The image isn't turned over: where upstream's is, the point is as far from the other side.
local function asked(
	list: any,
	i: number,
	a: number,
	b: number,
	flipX: boolean,
	flipY: boolean
): (number, number, number, number)
	local x1, y1, _, u1, v1 = list:corner(i, 0)
	local x2, y2 = list:corner(i, 1)
	local x3, y3, _, u3, v3 = list:corner(i, 2)
	local x4, y4 = list:corner(i, 3)
	local x = (x1 * (1 - b) + x2 * b) * (1 - a) + (x4 * (1 - b) + x3 * b) * a
	local y = (y1 * (1 - b) + y2 * b) * (1 - a) + (y4 * (1 - b) + y3 * b) * a
	local u, v = u1 + (u3 - u1) * a, v1 + (v3 - v1) * b
	return x, y, if flipX then -u else u, if flipY then -v else v
end

local tests = {
	["each point of a part shows the point of the image that upstream's quad has there"] = function()
		local made = setup(false)
		local rand = Rand.new(11)
		local texture = noise()
		for n = 1, 200 do
			local u, v = rand:random(-40, 40), rand:random(-40, 40)
			local wide, tall = rand:random(0.05, 6), rand:random(0.05, 6)
			local flipX, flipY = rand:chance(0.3), rand:chance(0.3)
			local turn = if rand:chance(0.3) then rand:random(-180, 180) else 0
			made.frame(function()
				local part = region(
					texture,
					if flipX then u + wide else u,
					if flipY then v + tall else v,
					if flipX then u else u + wide,
					if flipY then v else v + tall
				)
				Draw.rect(
					part,
					rand:random(-50, 50),
					rand:random(-50, 50),
					rand:random(5, 300),
					rand:random(5, 300),
					turn
				)
			end)
			local shown = all(made.folder, "Texture")
			assert.equal(#shown, 1)
			assert.equal(shown[1].Face, roblox.Enum.NormalId.Top)
			assert.equal(shown[1].Texture, "rbxassetid://5")
			-- However far it has scrolled.
			assert.truthy(shown[1].OffsetStudsU >= 0 and shown[1].OffsetStudsU <= shown[1].StudsPerTileU * 1.0001)
			for _ = 1, 5 do
				local a, b = rand:random(0, 1), rand:random(0, 1)
				local x, y, wantU, wantV = asked(made.list, 0, a, b, flipX, flipY)
				local gotU, gotV = onPart(shown[1], x, y)
				-- Upstream's sines are from a table.
				local near = if turn ~= 0 then 0.02 else 1e-3
				assert.truthy(apart(gotU, wantU) < near, `{n}: {gotU} is not {wantU} across`)
				assert.truthy(apart(gotV, wantV) < near, `{n}: {gotV} is not {wantV} down`)
			end
		end
		assert.equal(#made.folder:GetDescendants(), 3, "a folder, a part and its texture")
	end,

	["each pixel of the screen shows the point of the image that upstream's quad has there"] = function()
		local made = setup(true)
		local rand = Rand.new(12)
		local texture = noise("schematic-background.png")
		for n = 1, 200 do
			local u, v = rand:random(-40, 40), rand:random(-40, 40)
			local wide, tall = rand:random(0.05, 30), rand:random(0.05, 30)
			local width, height = rand:random(20, 900), rand:random(20, 900)
			local flipY = rand:chance(0.3)
			-- Every third one is cut by a scissor, as in a list that scrolls.
			local cut = n % 3 == 0
			made.frame(function()
				if cut then
					made.list:call({ name = "scissor", x = 900, y = 950, width = 170, height = 130 })
				end
				local part = region(texture, u, if flipY then v + tall else v, u + wide, if flipY then v else v + tall)
				Draw.rect(part, rand:random(-9, 9), rand:random(-9, 9), width, height)
			end)
			local labels = all(made.gui, "ImageLabel")
			assert.equal(#labels, 1)
			local label = labels[1]
			assert.equal(label.ScaleType, roblox.Enum.ScaleType.Tile)
			assert.equal(label.Parent.ClipsDescendants, true)
			assert.equal(label.Image, "rbxassetid://6")
			local inside = 0
			for _ = 1, 20 do
				local x, y, wantU, wantV = asked(
					made.list,
					if cut then 1 else 0,
					rand:random(0.01, 0.99),
					rand:random(0.01, 0.99),
					false,
					flipY
				)
				local gotU, gotV = onLabel(label, x, y)
				local seen = not cut or (x > -99 and x < 69 and y > -49 and y < 79)
				if gotU ~= nil and gotV ~= nil then
					inside += 1
					-- Its edges are whole pixels.
					assert.truthy(apart(gotU, wantU) < 1.6 * wide / width, `{n}: {gotU} is not {wantU} across`)
					assert.truthy(apart(gotV, wantV) < 1.6 * tall / height, `{n}: {gotV} is not {wantV} down`)
				else
					assert.truthy(not seen, `{n}: nothing at {x}, {y}`)
				end
				assert.truthy(gotU == nil or not cut or (x >= -101 and x <= 71 and y >= -51 and y <= 81), "uncut")
			end
			assert.truthy(cut or inside == 20)
		end
	end,

	["a sandstorm has as many parts after a thousand frames, and still shows"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local made = setup(false)
		local texture = noise()
		Core.assets = {
			get = function(_self: any, name: string): any
				assert.equal(name, "sprites/noiseAlpha.png")
				return texture
			end,
		}
		Vars.renderer = {
			minScale = function(): number
				return 1.5
			end,
		}
		-- The weather sets it.
		texture:setWrap(Texture.TextureWrap.clampToEdge)
		Core.graphics = {
			getWidth = function(): number
				return 1280
			end,
			getHeight = function(): number
				return 720
			end,
		}
		Core.atlas:addRegion("particle", Texture.new("particle", 32, 32), 0, 0, 32, 32)
		local storm = table.clone(Weathers.sandstorm)
		setmetatable(storm, getmetatable(Weathers.sandstorm))
		storm.noise, storm.region = nil, Core.atlas:find("particle")
		local state = { intensity = 1, opacity = 1, windVector = { x = 0.8, y = 0.6 } }
		local before = Time.time
		local places: { [string]: boolean } = {}
		local most, distinct, edges = 0, 0, 0
		for n = 1, 1000 do
			Time.time = n * 7
			local camera = Core.camera
			camera.position:set(200 + n / 4, 100)
			local width, height = camera.width, camera.height
			local x, y = camera.position.x, camera.position.y
			made.frame(function()
				storm:drawOver(state)
			end, { x - width / 2, y - height / 2, x + width / 2, y + height / 2 })
			most = math.max(most, made.list.count)
			local shown = all(made.folder, "Texture")
			assert.equal(#shown, 1)
			local one = shown[1]
			assert.truthy(one.Parent.CFrame.Y > 0, "it is hidden")
			assert.near(one.Parent.Size.X, width * Space.STUDS_PER_UNIT, 1e-3)
			local key = `{one.OffsetStudsU} {one.OffsetStudsV}`
			distinct += if places[key] then 0 else 1
			places[key] = true
			edges += if one.OffsetStudsU + one.Parent.Size.X > one.StudsPerTileU then 1 else 0
			local X, Y, wantU, wantV = asked(made.list, 0, 0.3, 0.8, false, true)
			local gotU, gotV = onPart(one, X, Y)
			assert.truthy(apart(gotU, wantU) < 1e-3 and apart(gotV, wantV) < 1e-3, `frame {n}`)
		end
		Time.time = before
		assert.truthy(distinct > 900 and edges > 50, `{distinct} places, {edges} past the edge`)
		assert.truthy(#made.folder:FindFirstChild("Sprites"):GetChildren() <= most, "parts were left behind")
		assert.equal(made.sprites.shown[texture], nil, "what it showed is remembered")
	end,

	["a schematic's background repeats at its size, a small picture's and a large one's"] = function()
		local made = setup(true)
		local texture = noise("schematic-background.png")
		texture.width, texture.height = 32, 32
		Core.assets = {
			get = function(): any
				return texture
			end,
		}
		for _, size in { 200, 800, 137 } do
			local picture: any = {
				set = true,
				x = 40,
				y = 30,
				width = size,
				height = size / 2,
				scalingField = 16,
				thickness = 4,
				parentAlpha = 0.5,
				borderColor = Color.gray,
				parent = { parent = {} },
				-- The schematic itself would be the Image's drawable, which there is none of.
				validate = function() end,
				color = Color.white,
				scaleX = 1,
				scaleY = 1,
				imageX = 0,
				imageY = 0,
			}
			made.frame(function()
				SchematicImage.draw(picture)
			end, { 0, 0, 1000, 1000 })
			local labels = all(made.gui, "ImageLabel")
			assert.equal(#labels, 1)
			local label = labels[1]
			-- An image is 16 pixels, from the top left of the picture.
			assert.near(label.TileSize.X.Scale * label.Size.X.Offset, 16, 0.06, `{size} across`)
			assert.near(label.TileSize.Y.Scale * label.Size.Y.Offset, 16, 0.06, `{size} down`)
			assert.equal(label.Position, roblox.UDim2.fromOffset(0, 0))
			assert.near(label.Parent.Size.X.Offset, size, 1)
			assert.truthy(label.Size.X.Offset >= label.Parent.Size.X.Offset)
			assert.near(label.ImageTransparency, 0.5, 0.01)
		end
	end,

	["all of a texture is an image as any other, and so is a part of one that doesn't repeat"] = function()
		local made = setup(false)
		made.frame(function()
			Draw.rect(region(noise(), 0, 0, 1, 1), 0, 0, 10, 10)
			Draw.rect(region(noise(nil, "clampToEdge"), 0.25, 0, 0.5, 1), 50, 0, 10, 10)
		end)
		assert.equal(#all(made.folder, "Texture"), 0)
		assert.equal(#all(made.folder, "ImageLabel"), 0)
		-- From where each shows its image, and how much of it: all of the one, and the second quarter of the other.
		local shown = {}
		for _, decal in all(made.folder, "Decal") do
			local offset, scale = decal.UVOffset, decal.UVScale
			table.insert(shown, `{offset.X} {offset.Y} {scale.X} {scale.Y}`)
		end
		table.sort(shown)
		assert.equal(shown, { "0 0 1 1", "0.25 0 0.25 1" })
	end,

	["one that repeats mirrored repeats plainly"] = function()
		local made = setup(false)
		made.frame(function()
			Draw.rect(region(noise(nil, "mirroredRepeat"), 0.5, 0, 2.5, 1), 0, 0, 40, 20)
		end)
		local shown = all(made.folder, "Texture")
		assert.equal(#shown, 1)
		assert.near(onPart(shown[1], -20, 0), 0.5, 1e-3)
		assert.near(onPart(shown[1], 20, 0), 2.5, 1e-3)
	end,

	["an image made as the game runs repeats, and so does a quad"] = function()
		for _, screen in { false, true } do
			local made = setup(screen)
			local pixmap = Pixmap.new(4, 4)
			pixmap:fill(0xff0000ff)
			local texture = Texture.new(pixmap)
			texture:setWrap(Texture.TextureWrap["repeat"])
			local far = 0
			for _ = 1, 3 do
				far += 5.25
				made.frame(function()
					Draw.rect(region(texture, far, 0, far + 3, 2), 0, 0, 30, 20)
					Fill.quad(region(noise(), far, 0.5, far + 2, 1.5), 50, 10, 50, 0, 90, 0, 90, 10)
				end)
			end
			if screen then
				assert.equal(#all(made.gui, "ImageLabel"), 2)
				for _, label in all(made.gui, "ImageLabel") do
					assert.equal(label.ScaleType, roblox.Enum.ScaleType.Tile)
				end
			else
				local shown = all(made.folder, "Texture")
				assert.equal(#shown, 2)
				local own = if shown[1].Parent.CFrame.X < shown[2].Parent.CFrame.X then shown[1] else shown[2]
				local other = if own == shown[1] then shown[2] else shown[1]
				assert.equal(own.TextureContent.Uri, "object:1")
				assert.truthy(apart(onPart(own, -15, 0), far) < 1e-3)
				assert.truthy(apart(onPart(other, 50, 5), far) < 1e-3)
				local _, down = onPart(other, 50, 10)
				assert.truthy(apart(down, 0.5) < 1e-3)
			end
		end
	end,

	["weather that covers the view reaches beside it while the camera moves, and lies where it lay"] = function()
		local made = setup(false)
		local texture = noise()
		local before = Time.time
		Time.time = 777
		local camera = Core.camera
		local ok, why = pcall(function()
			local function shown(): any
				made.frame(function()
					NoiseEffect.drawNoise(texture, Color.scarlet, 1000, 0.24, 0.4, 1, 1, 0.5, 0.1)
				end)
				local on = all(made.folder, "Texture")
				assert.equal(#on, 1)
				return on[1]
			end
			local points, still = {}, shown()
			local size = still.Parent.Size
			local x, y = camera.position.x, camera.position.y
			for i = -1, 1 do
				table.insert(points, { onPart(still, x + i * 20, y - i * 11) })
			end
			camera.margin = 30
			local wide = shown()
			assert.near(wide.Parent.Size.X - size.X, 60 * Space.STUDS_PER_UNIT, 1e-3)
			assert.near(wide.Parent.Size.Z - size.Z, 60 * Space.STUDS_PER_UNIT, 1e-3)
			for i = -1, 1 do
				local u, v = onPart(wide, x + i * 20, y - i * 11)
				assert.truthy(apart(u, points[i + 2][1]) < 1e-3 and apart(v, points[i + 2][2]) < 1e-3)
			end
		end)
		camera.margin, Time.time = 0, before
		if not ok then
			error(why, 0)
		end
	end,

	["the scorching air's layers are a part each, whatever their speed"] = function()
		local made = setup(false)
		local texture = noise()
		local before = Time.time
		for n = 1, 100 do
			Time.time = n * 13
			made.frame(function()
				NoiseEffect.drawNoiseLayers(texture, Color.scarlet, 1000, 0.24, 0.4, 1, 1, 0, 4, -1.3, 0.7, 0.8, 0.9)
			end)
			local shown = all(made.folder, "Texture")
			assert.equal(#shown, 4)
			local heights: { [number]: boolean } = {}
			for _, one in shown do
				assert.equal(heights[one.Parent.CFrame.Y], nil, "two on one level")
				heights[one.Parent.CFrame.Y] = true
			end
		end
		Time.time = before
	end,
}

return keep({ Core, Vars }, tests)
