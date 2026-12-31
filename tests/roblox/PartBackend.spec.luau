--!strict
-- Rodustry: original file (GPL-3.0).
-- The Roblox layer's Instance code, run under Lune's Roblox datatypes (tests/roblox/host.luau): where parts and the
-- camera end up, and what the server's runner does with frames.

local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Space = require("../../roblox/shared/Space")

local Vector3 = roblox.Vector3
local LOOK = { u = 0, v = 0, u2 = 1, v2 = 1 }

local function look(kind: string, image: string?, u: number?, u2: number?): any
	return { kind = kind, image = image, u = u or LOOK.u, v = LOOK.v, u2 = u2 or LOOK.u2, v2 = LOOK.v2 }
end

local function setup(): (any, any, any)
	local world = host.new()
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		assert.equal(#parts, #frames)
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	local assets = Assets.new()
	assets:add({ duo = { image = "rbxassetid://7", width = 32, height = 64 } })
	local backend = world.load("roblox/client/render/PartBackend").new(assets, roblox.Instance.new("Folder"))
	return backend, world, assets
end

-- Where a point of a part, in halves of its size, is in world units.
local function at(part: any, x: number, y: number, z: number): (number, number)
	local size = part.Size
	local p = part.CFrame * Vector3.new(x * size.X / 2, y * size.Y / 2, z * size.Z / 2)
	return Space.toWorld(p.X, p.Z)
end

local function near(gotX: number, gotY: number, x: number, y: number, label: string)
	assert.near(gotX, x, 1e-3, `{label} x`)
	assert.near(gotY, y, 1e-3, `{label} y`)
end

-- Checks where a point of a part is, in world units.
local function pointAt(part: any, px: number, py: number, pz: number, x: number, y: number, label: string)
	local gotX, gotY = at(part, px, py, pz)
	near(gotX, gotY, x, y, label)
	-- It lies flat: none of its middle's points is higher than its center.
	local size = part.Size
	local up = (part.CFrame * Vector3.new(px * size.X / 2, py * size.Y / 2, pz * size.Z / 2)).Y
	assert.near(up, part.CFrame.Y, 1e-4, `{label} height`)
end

-- Checks where a point of a part's picture shows, u and v from its left top, by how Roblox lays one on a top face
-- (render/TopFace): a decal's left top is at +X +Z and its width runs to -X, a gui's is at -X +Z and its width runs to -Z.
local function shownAt(part: any, u: number, v: number, x: number, y: number, label: string)
	if part:FindFirstChildOfClass("SurfaceGui") ~= nil then
		pointAt(part, 2 * v - 1, 0, 1 - 2 * u, x, y, label)
	else
		local decal = part:FindFirstChildOfClass("Decal") or part:FindFirstChildOfClass("Texture")
		assert.truthy(decal ~= nil, `{label}: no picture`)
		pointAt(part, 1 - 2 * u, 0, 1 - 2 * v, x, y, label)
	end
end

-- Checks which part of its image a sprite's decal shows, in images: where its left top corner is, and how much of it from there.
local function showsPart(sprite: any, u: number, v: number, wide: number, tall: number, label: string)
	assert.equal(#sprite.part:GetChildren(), 1, `{label}: one decal, and no gui`)
	local offset, scale = sprite.decal.UVOffset, sprite.decal.UVScale
	assert.near(offset.X, u, 1e-6, `{label} u`)
	assert.near(offset.Y, v, 1e-6, `{label} v`)
	assert.near(scale.X, wide, 1e-6, `{label} width`)
	assert.near(scale.Y, tall, 1e-6, `{label} height`)
end

local function vector(got: any, x: number, y: number, z: number, label: string)
	assert.near(got.X, x, 1e-6, `{label} X`)
	assert.near(got.Y, y, 1e-6, `{label} Y`)
	assert.near(got.Z, z, 1e-6, `{label} Z`)
end

-- A part of the renderer's takes no part in physics and casts no shadow.
local function scenery(part: any)
	assert.equal(part.Anchored, true)
	for _, name in { "CanCollide", "CanTouch", "CanQuery", "CastShadow" } do
		assert.equal(part[name], false, name)
	end
end

-- A font's page notes this (HostFonts). images: its icons' sprites.
local function glyph(code: number, parameter: any?, images: ((code: number) -> string?)?): any
	local what = look("glyph")
	what.code = code
	what.font = {
		face = {
			font = roblox.Enum.Font.RobotoMono,
			line = 1.2,
			boxHeight = function(size: number): number
				return size * 1.6
			end,
			images = images,
		},
		parameter = {
			size = 10,
			borderWidth = if parameter ~= nil then parameter.borderWidth or 0 else 0,
			borderColor = { r = 0, g = 0, b = 1, a = 1 },
			shadowOffsetY = if parameter ~= nil then parameter.shadowOffsetY or 0 else 0,
			shadowColor = { r = 1, g = 0, b = 0, a = 0.5 },
		},
	}
	return what
end

return {
	["a character is a label on a clear part"] = function()
		local backend = setup()
		local sprite = backend:create(glyph(string.byte("A")))
		backend:setSize(sprite, 8, 16)
		backend:setColor(sprite, 0, 1, 0, 0.75)
		backend:setFlip(sprite, false, false)
		backend:move({ sprite }, { 100, 50, 1, 0 }, 1)
		scenery(sprite.part)
		shownAt(sprite.part, 1, 0, 104, 58, "right top")
		shownAt(sprite.part, 0, 0, 96, 58, "left top")
		assert.equal(sprite.part.Transparency, 1)
		local gui = sprite.part:FindFirstChildOfClass("SurfaceGui")
		assert.equal(gui.Face, roblox.Enum.NormalId.Top)
		assert.equal(gui.CanvasSize, roblox.Vector2.new(32, 64))
		local label = gui:GetChildren()[1]
		assert.equal({ label.ClassName, label.Text, label.Visible }, { "TextLabel", "A", true })
		assert.equal(label.Size, roblox.UDim2.fromScale(1, 1))
		assert.equal(label.Position, roblox.UDim2.fromOffset(0, 0))
		assert.equal(label.TextColor3, roblox.Color3.new(0, 1, 0))
		assert.equal(label.TextTransparency, 0.25)
		-- The box is 16 high for a font of 10, whose line is 12, and the canvas 64.
		assert.near(label.TextSize, 48, 1e-4)
		assert.equal(#sprite.part:GetChildren(), 1)

		local drawn = backend:create(glyph(65, { borderWidth = 1, shadowOffsetY = 2 }))
		backend:setSize(drawn, 16, 16)
		backend:setColor(drawn, 1, 1, 1, 0.5)
		local shadow = drawn.part:FindFirstChildOfClass("SurfaceGui"):GetChildren()[1]
		assert.equal(shadow.TextColor3, roblox.Color3.new(1, 0, 0))
		assert.equal(shadow.TextTransparency, 0.75)
		assert.equal(shadow.Position, roblox.UDim2.fromOffset(0, 8))
		local text = shadow:FindFirstChildOfClass("TextLabel")
		assert.equal(text.Position, roblox.UDim2.fromOffset(0, -8))
		assert.equal(text:FindFirstChildOfClass("UIStroke").Thickness, 4)
		backend:destroy(drawn)
	end,

	["an icon among characters is its sprite, at its own shape"] = function()
		local backend = setup()
		local function images(code: number): string?
			return if code == 1 then "duo" elseif code == 2 then "nope" else nil
		end
		local sprite = backend:create(glyph(1, nil, images))
		backend:setSize(sprite, 8, 16)
		backend:setColor(sprite, 1, 0, 0, 0.5)
		local gui = sprite.part:FindFirstChildOfClass("SurfaceGui")
		assert.equal(gui.CanvasSize, roblox.Vector2.new(32, 64))
		local label = gui:GetChildren()[1]
		assert.equal({ label.ClassName, label.Image }, { "ImageLabel", "rbxassetid://7" })
		assert.equal(label.ScaleType, roblox.Enum.ScaleType.Fit)
		assert.equal(label.ImageColor3, roblox.Color3.new(1, 0, 0))
		assert.equal(label.ImageTransparency, 0.5)
		local missing = backend:create(glyph(2, nil, images))
		backend:setSize(missing, 8, 16)
		backend:setColor(missing, 1, 1, 1, 1)
		assert.equal(missing.part.Color, roblox.Color3.new(1, 0, 1))
		assert.equal(missing.part.Transparency, 0)
	end,

	["a scene lies where the sprite is, and isn't the sprite's own"] = function()
		local backend = setup()
		local scene = roblox.Instance.new("Frame")
		local what = look("rect")
		what.scene = scene
		local sprite = backend:create(what)
		scenery(sprite.part)
		assert.equal(sprite.part.Transparency, 1)
		assert.equal(scene.Parent.ClassName, "SurfaceGui")
		assert.equal(scene.Parent.Parent, sprite.part)
		backend:setSize(sprite, 400, 200)
		backend:setColor(sprite, 1, 1, 1, 1)
		backend:setFlip(sprite, false, false)
		backend:move({ sprite }, { 100, 50, 1, 0 }, 1)
		shownAt(sprite.part, 1, 0, 300, 150, "right top")
		shownAt(sprite.part, 0, 1, -100, -50, "left bottom")
		assert.equal(sprite.part.Transparency, 1)
		backend:destroy(sprite)
		assert.equal(scene.Parent, nil)
		-- It can be another's.
		scene.Parent = roblox.Instance.new("Folder")
	end,

	["a rectangle lies flat where the sprite is, turned counterclockwise, higher by its level"] = function()
		local backend = setup()
		local sprite = backend:create(look("rect"))
		local part = sprite.part
		assert.truthy(part.CFrame.Y < -1000, "hidden until it moves")
		scenery(part)
		backend:setSize(sprite, 20, 10)
		backend:setColor(sprite, 1, 0.5, 0, 0.25)
		backend:move({ sprite }, { 100, 50, 1, 0 }, 1)
		pointAt(part, 1, 0, 0, 110, 50, "right")
		pointAt(part, 0, 0, -1, 100, 55, "top")
		assert.near(part.Transparency, 0.75, 1e-6)
		assert.near(part.Color.R, 1, 0.01)
		local low = part.CFrame.Y
		backend:move({ sprite }, { 100, 50, 2, 90 }, 1)
		pointAt(part, 1, 0, 0, 100, 60, "right, turned up")
		pointAt(part, 0, 0, -1, 95, 50, "top, turned left")
		assert.truthy(part.CFrame.Y > low + part.Size.Y, "levels don't meet")
		backend:hide(sprite)
		assert.truthy(part.CFrame.Y < -1000)
		backend:destroy(sprite)
		assert.equal(part.Parent, nil)
	end,

	["sprites that move together each go to their own place"] = function()
		local backend = setup()
		local a, b, c = backend:create(look("rect")), backend:create(look("rect")), backend:create(look("rect"))
		for _, sprite in { a, b, c } do
			backend:setSize(sprite, 4, 4)
		end
		backend:move({ a, b, c }, { 1, 2, 3, 10, 40, 50, 6, 70, 9, 9, 9, 9 }, 2)
		local first = a.part.CFrame.Y / 3
		pointAt(a.part, 0, 0, 0, 1, 2, "a")
		pointAt(b.part, 0, 0, 0, 40, 50, "b")
		assert.near(b.part.CFrame.Y, first * 6, 1e-5)
		-- A level is thin: a hundred of them are nothing to a camera so far up.
		assert.truthy(first < 0.5)
		assert.near(b.part.CFrame.XVector.X, math.cos(math.rad(70)), 1e-4)
		assert.truthy(c.part.CFrame.Y < -1000, "only as many as asked")
	end,

	["those that go away do so in the call that moves others"] = function()
		local backend, world = setup()
		local calls, sent = 0, 0
		local bulk = world.workspace.BulkMoveTo
		world.workspace.BulkMoveTo = function(self: any, parts: { any }, frames: { any })
			calls += 1
			sent = #parts
			bulk(self, parts, frames)
		end
		local all = {}
		for i = 1, 4 do
			all[i] = backend:create(look("rect"))
			backend:setSize(all[i], 4, 4)
		end
		local places = { 1, 2, 3, 0, 5, 6, 3, 0, 9, 10, 3, 0, 13, 14, 3, 0 }
		backend:move(all, places, 4)
		calls = 0
		backend:move(all, places, 2, { all[3], all[4], all[1] }, 2)
		assert.equal({ calls, sent }, { 1, 4 })
		pointAt(all[1].part, 0, 0, 0, 1, 2, "the first")
		pointAt(all[2].part, 0, 0, 0, 5, 6, "the second")
		assert.truthy(all[3].part.CFrame.Y < -1000 and all[4].part.CFrame.Y < -1000)
		-- Fewer after that: none of the last call's is sent again.
		backend:move(all, places, 1, {}, 0)
		assert.equal({ calls, sent }, { 2, 1 })
		assert.truthy(all[3].part.CFrame.Y < -1000)
	end,

	["a wedge is the right triangle Shapes names, flipped or not, at any turn"] = function()
		local backend = setup()
		for _, flipped in { false, true } do
			local sprite = backend:create(look("triangle"))
			assert.equal(sprite.part.ClassName, "WedgePart")
			backend:setSize(sprite, 30, 12)
			backend:setFlip(sprite, false, flipped)
			for _, turn in { 0, 30, 200 } do
				backend:move({ sprite }, { -5, 8, 1, turn }, 1)
				local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
				local function corner(x: number, y: number): (number, number)
					return -5 + x * cos - y * sin, 8 + x * sin + y * cos
				end
				-- A wedge's profile: full height at its back (+Z), and only its bottom (-Y) at its front.
				local sign = if flipped then -1 else 1
				local x, y = corner(15, -6 * sign)
				pointAt(sprite.part, 0, -1, 1, x, y, "right angle")
				x, y = corner(15, 6 * sign)
				pointAt(sprite.part, 0, 1, 1, x, y, "top")
				x, y = corner(-15, -6 * sign)
				pointAt(sprite.part, 0, -1, -1, x, y, "far end")
				assert.near((sprite.part.CFrame.XVector :: any).Y ^ 2, 1, 1e-5, "it lies on its side")
			end
		end
	end,

	["an image is a decal that shows the part of it that is asked for, mirrored or not"] = function()
		local backend = setup()
		local sprite = backend:create(look("image", "duo"))
		local decal = sprite.decal
		assert.equal(sprite.part.Transparency, 1)
		backend:setColor(sprite, 1, 0, 0, 0.5)
		assert.equal(decal.Texture, "rbxassetid://7")
		assert.equal(decal.Face, roblox.Enum.NormalId.Top)
		assert.near(decal.Transparency, 0.5, 1e-6)
		showsPart(sprite, 0, 0, 1, 1, "whole")
		backend:setFlip(sprite, true, false)
		showsPart(sprite, 1, 0, -1, 1, "mirrored")
		-- It is the same decal still, and the color it had stays.
		assert.equal(sprite.decal, decal)
		assert.near(decal.Transparency, 0.5, 1e-6)
		assert.near(decal.Color3.G, 0, 0.01)
		backend:setFlip(sprite, false, false)
		showsPart(sprite, 0, 0, 1, 1, "whole again")

		local half = backend:create(look("image", "duo", 0.5, 1))
		showsPart(half, 0.5, 0, 0.5, 1, "half")
		backend:setFlip(half, false, true)
		showsPart(half, 0.5, 1, 0.5, -1, "half, upside down")
		backend:setColor(half, 0, 1, 0, 1)
		assert.near(half.decal.Color3.G, 1, 0.01)
		backend:setColor(half, 0, 1, 0, 0.25)
		assert.near(half.decal.Transparency, 0.75, 1e-6)
		assert.equal(half.decal.Face, roblox.Enum.NormalId.Top)
		-- The bottom half of the right half.
		local quarter = look("image", "duo", 0.5, 1)
		quarter.v = 0.5
		quarter = backend:create(quarter)
		showsPart(quarter, 0.5, 0.5, 0.5, 0.5, "quarter")
		backend:setFlip(quarter, true, true)
		showsPart(quarter, 1, 1, -0.5, -0.5, "quarter, mirrored both ways")

		-- One with no image shows that, whatever its tint.
		local missing = backend:create(look("image", "nothing"))
		backend:setColor(missing, 0, 1, 0, 1)
		backend:setFlip(missing, true, true)
		assert.near(missing.part.Color.R, 1, 0.01)
		assert.near(missing.part.Color.G, 0, 0.01)
		assert.near(missing.part.Color.B, 1, 0.01)
		assert.equal(missing.part.Transparency, 0)
	end,

	["a cell of a sheet says how large it is where that changes, also after it was flipped"] = function()
		local backend = setup()
		local sprite = backend:create(look("image", "duo"))
		backend:setPart(sprite, 0.25, 0.5, 0.5, 0.75)
		showsPart(sprite, 0.25, 0.5, 0.25, 0.25, "a cell")
		backend:setPart(sprite, 0.5, 0.5, 0.75, 0.75)
		showsPart(sprite, 0.5, 0.5, 0.25, 0.25, "the next")
		backend:setPart(sprite, 0.75, 0.5, 0.5, 0.75)
		showsPart(sprite, 0.75, 0.5, -0.25, 0.25, "mirrored")
		backend:setPart(sprite, 0, 0, 0.125, 0.25)
		showsPart(sprite, 0, 0, 0.125, 0.25, "a smaller one")
		-- What else sets it is noticed.
		backend:setFlip(sprite, true, false)
		showsPart(sprite, 1, 0, -1, 1, "the whole image, mirrored")
		backend:setPart(sprite, 0, 0, 0.125, 0.25)
		showsPart(sprite, 0, 0, 0.125, 0.25, "the smaller one again")
	end,

	["every picture has its top up and its left on the left, at any turn"] = function()
		local backend, _, assets = setup()
		assets:add({ paged = { image = "rbxassetid://8", width = 32, height = 64, left = 100, top = 2 } })
		local scene = look("rect")
		scene.scene = roblox.Instance.new("Frame")
		local repeats = look("image", "duo")
		repeats.repeats = true
		local looks: { [string]: any } = {
			whole = look("image", "duo"),
			mirrored = look("image", "duo"),
			paged = look("image", "paged"),
			repeats = repeats,
			glyph = glyph(65),
			scene = scene,
		}
		local seen = 0
		for name, what in looks do
			local sprite = backend:create(what)
			backend:setSize(sprite, 30, 12)
			for _, turn in { 0, 30, 90, 200 } do
				backend:move({ sprite }, { -5, 8, 1, turn }, 1)
				if name == "mirrored" and turn == 30 then
					-- It is mirrored where it is, and neither its size nor its place is set again.
					backend:setFlip(sprite, true, false)
				end
				local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
				for _, uv in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 }, { 0.5, 0 } } do
					local x, y = (uv[1] - 0.5) * 30, (0.5 - uv[2]) * 12
					shownAt(
						sprite.part,
						uv[1],
						uv[2],
						-5 + x * cos - y * sin,
						8 + x * sin + y * cos,
						`{name} at {turn}, {uv[1]} {uv[2]}`
					)
					seen += 1
				end
			end
		end
		assert.equal(seen, 6 * 4 * 5)
	end,

	["an image on a page is a decal with its own part of that, of whatever size the page is"] = function()
		local backend, _, assets = setup()
		assets:add({ duo = { image = "rbxassetid://7", width = 32, height = 64, left = 100, top = -2 } })
		local sprite = backend:create(look("image", "duo"))
		assert.equal(sprite.decal.Texture, "rbxassetid://7")
		showsPart(sprite, 100 / 1024, -2 / 1024, 32 / 1024, 64 / 1024, "on a page of tools/upload's")
		backend:setFlip(sprite, true, true)
		showsPart(sprite, 132 / 1024, 62 / 1024, -32 / 1024, -64 / 1024, "mirrored")
		local small: any = { image = "rbxassetid://6", width = 32, height = 64, left = 64, top = 32 }
		small.pageWidth, small.pageHeight = 256, 128
		assets:add({ small = small })
		showsPart(backend:create(look("image", "small")), 0.25, 0.25, 0.125, 0.5, "on a page of another size")
	end,

	["a sprite that is done with is made the next of its form, and looks as a new one does"] = function()
		local backend, world, assets = setup()
		assets:add({
			wave = { image = "rbxassetid://9", width = 48, height = 16 },
			ray = { image = "rbxassetid://8", width = 32, height = 32, left = 100, top = 200 },
			arc = { image = "rbxassetid://8", width = 16, height = 24, left = 300, top = 20 },
			far = { image = "rbxassetid://5", width = 20, height = 20, left = -4, top = 40 },
		})
		local function new(): any
			return world.load("roblox/client/render/PartBackend").new(assets, roblox.Instance.new("Folder"))
		end
		-- All that is seen of a sprite. Lune has no value for what wasn't set.
		local function seen(sprite: any): { [string]: any }
			local out: { [string]: any } = {}
			local function read(object: any, names: { string })
				for _, name in names do
					local ok, value = pcall(function(): any
						return object[name]
					end)
					out[`{object.ClassName}.{name}`] = if ok then tostring(value) else "unset"
				end
			end
			read(
				sprite.part,
				{ "Size", "CFrame", "Transparency", "Anchored", "CanCollide", "CanTouch", "CanQuery", "CastShadow" }
			)
			if sprite.part.Transparency < 1 then
				read(sprite.part, { "Color" })
			end
			local children = 0
			for _, object in sprite.part:GetDescendants() do
				children += 1
				if object:IsA("Decal") then
					read(object, { "Texture", "Face", "Color3", "Transparency", "UVScale", "UVOffset" })
				elseif object:IsA("SurfaceGui") then
					read(object, { "Face", "CanvasSize", "LightInfluence" })
				else
					read(
						object,
						{ "Image", "Size", "ScaleType", "ImageColor3", "ImageTransparency", "BackgroundTransparency" }
					)
					read(object, { "ImageRectOffset", "ImageRectSize" })
				end
			end
			out.children = children
			return out
		end
		local looks = {
			look("rect"),
			look("image", "ray"),
			look("image", "nope"),
			look("image", "duo"),
			look("triangle"),
			look("image", "arc"),
			look("image", "wave"),
			look("image", "far"),
			look("image", "duo", 0.25, 0.75),
			look("image", "ray", 0.5, 1),
		}
		-- Every look after every other, mirrored now and then.
		local turn, made = 0, 0
		for _, first in looks do
			for _, second in looks do
				turn += 1
				local before = backend:create(first)
				backend:setSize(before, 7, 9)
				backend:setColor(before, 0.1, 0.2, 0.3, 0.4)
				if turn % 3 == 0 then
					backend:setFlip(before, true, turn % 2 == 0)
				end
				backend:move({ before }, { 1, 2, 3, 45 }, 1)
				local part = before.part
				backend:spare(before)
				assert.near(part.CFrame.Y, -10000, 1e-3, "what waits isn't seen")

				local other = new()
				local again, fresh = backend:create(second), other:create(second)
				made += if again.part == part then 0 else 1
				for _, one in { { backend, again }, { other, fresh } } do
					local own, sprite = one[1], one[2]
					own:setSize(sprite, 10, 20)
					own:setColor(sprite, 0.5, 0.25, 0.75, 0.5)
					if turn % 2 == 0 then
						own:setFlip(sprite, true, false)
					end
					own:move({ sprite }, { 40, 50, 2, 30 }, 1)
					assert.equal(own.count, 1)
				end
				assert.equal(seen(again), seen(fresh), `turn {turn}`)
				backend:spare(again)
			end
		end
		assert.truthy(made < 100, `{made} parts of 100 were others`)

		-- No more wait than SPARES, and one of each form goes after a frame that needs none.
		local many = {}
		for i = 1, 1200 do
			many[i] = backend:create(look("image", "ray"))
		end
		for _, sprite in many do
			backend:spare(sprite)
		end
		assert.equal(backend.waiting, 1024)
		assert.equal(#backend.folder:GetChildren(), 1024)
		for _ = 1, 1024 do
			backend:finish()
		end
		assert.equal({ backend.waiting, #backend.folder:GetChildren() }, { 0, 0 })

		-- A character doesn't wait.
		backend:spare(backend:create(glyph(65)))
		assert.equal({ backend.waiting, #backend.folder:GetChildren() }, { 0, 0 })
		-- The world is gone.
		backend:spare(backend:create(look("rect")))
		assert.equal(backend.waiting, 1)
		backend:clear()
		assert.equal({ backend.waiting, #backend.folder:GetChildren(), #backend.parts }, { 0, 0, 0 })
	end,

	["a sprite that is told to show another image looks as one that was made of it, where it is"] = function()
		local backend, _, assets = setup()
		assets:add({
			ray = { image = "rbxassetid://8", width = 32, height = 32, left = 100, top = 200 },
			arc = { image = "rbxassetid://8", width = 16, height = 24, left = 300, top = 20 },
			wave = { image = "rbxassetid://9", width = 48, height = 16 },
		})
		local function told(name: string): any
			local sprite = backend:create(look("image", name, 0.25, 0.75))
			backend:setFlip(sprite, true, false)
			backend:setSize(sprite, 8, 6)
			backend:setColor(sprite, 0.5, 0.25, 1, 0.5)
			backend:move({ sprite }, { 3, 4, 5, 30 }, 1)
			return sprite
		end
		for _, from in { "ray", "arc", "wave" } do
			for _, to in { "ray", "arc", "wave" } do
				local sprite, new = told(from), told(to)
				local part = sprite.part
				assert.equal(backend:setLook(sprite, look("image", to, 0.25, 0.75)), true)
				assert.equal(sprite.part == part, true)
				assert.equal(sprite.part.CFrame, new.part.CFrame)
				assert.equal(sprite.part.Size, new.part.Size)
				for _, name in { "Texture", "Color3", "Transparency", "UVScale", "UVOffset", "Face" } do
					assert.equal(sprite.decal[name], new.decal[name], `{from} to {to}: {name}`)
				end
				-- Mirrored again, it is the new one's part of the page.
				backend:setFlip(sprite, false, true)
				backend:setFlip(new, false, true)
				assert.equal(sprite.decal.UVOffset, new.decal.UVOffset)
			end
		end
		-- What isn't an image, or is one that isn't there.
		assert.equal(backend:setLook(told("ray"), look("image", "nowhere")), false)
		assert.equal(backend:setLook(told("nowhere"), look("image", "ray")), false)
		assert.equal(backend:setLook(told("ray"), look("rect")), false)
		assert.equal(backend:setLook(backend:create(look("rect")), look("image", "ray")), false)
	end,

	["a sprite that is told which part of its image it shows looks as one that was made of that part"] = function()
		local backend, _, assets = setup()
		assets:add({
			-- On a page with others, and alone.
			ray = { image = "rbxassetid://8", width = 32, height = 32, left = 100, top = 200 },
			wave = { image = "rbxassetid://9", width = 48, height = 16 },
		})
		for _, name in { "ray", "wave" } do
			local cut = look("image", name)
			cut.cuts = true
			local sprite = backend:create(cut)
			for _, part in { { 0, 0.5 }, { 0.25, 0.75 }, { 0.5, 1 } } do
				local new = backend:create(look("image", name, part[1], part[2]))
				local whole = new.look
				backend:setPart(sprite, whole.u, whole.v, whole.u2, whole.v2)
				for _, mirrored in { true, false } do
					backend:setFlip(sprite, mirrored, false)
					backend:setFlip(new, mirrored, false)
					for _, field in { "Texture", "UVScale", "UVOffset" } do
						assert.equal(sprite.decal[field], new.decal[field], `{name}: {field}`)
					end
				end
			end
		end
	end,

	["images' parts that are to be ready are made a few in a frame, and look as new ones do"] = function()
		local backend, _, assets = setup()
		assets:add({ ray = { image = "rbxassetid://8", width = 32, height = 32, left = 100, top = 200 } })
		local function there(): number
			return #backend.folder:GetChildren()
		end
		backend:finish()
		assert.equal(there(), 0, "nobody asked for any")
		backend.ready = 50
		backend:finish()
		assert.equal({ there(), backend.waiting }, { 20, 20 })
		-- What the picture needed counts: such a frame is long enough. Those that wait are taken first.
		local shown = {}
		for i = 1, 33 do
			shown[i] = backend:create(look("image", "ray"))
		end
		assert.equal({ there(), backend.waiting }, { 33, 0 })
		backend:finish()
		assert.equal({ there(), backend.waiting }, { 33 + 7, 7 })
		for _ = 1, 9 do
			backend:finish()
		end
		assert.equal({ there(), backend.waiting }, { 33 + 50, 50 }, "no more than that")
		-- One that waited shows nothing of its own.
		local new = shown[33]
		local again = backend:create(look("image", "ray"))
		assert.equal(there(), 83)
		for _, name in { "Texture", "Color3", "Transparency", "UVScale", "UVOffset", "Face" } do
			local ok, value = pcall(function()
				return new.decal[name]
			end)
			local same, other = pcall(function()
				return again.decal[name]
			end)
			assert.equal({ same, tostring(other) }, { ok, tostring(value) }, name)
		end
		assert.near(again.part.CFrame.Y, -10000, 1e-3, "nor is it seen before it is moved")
		-- Those that are done with go by and by, down to as many as are to be ready.
		for _, sprite in shown do
			backend:spare(sprite)
		end
		for _ = 1, 60 do
			backend:finish()
		end
		assert.equal({ backend.waiting, there() }, { 50, 51 })
		backend:spare(again)
		backend:clear()
		assert.equal({ backend.waiting, there() }, { 0, 0 })
	end,

	["a stock of images' parts is made at once, is what is taken, and stays"] = function()
		local backend, _, assets = setup()
		assets:add({ ray = { image = "rbxassetid://8", width = 32, height = 32, left = 100, top = 200 } })
		local function there(): number
			return #backend.folder:GetChildren()
		end
		local waits = 0
		backend:fill(120, function()
			waits += 1
		end)
		assert.equal({ there(), backend.waiting, waits }, { 120, 120, 2 })
		-- A frame that needs none lets none go.
		for _ = 1, 200 do
			backend:finish()
		end
		assert.equal(there(), 120)
		-- One for an image that was made as the game runs too, which lets go of it when it is done.
		local object = { Size = roblox.Vector2.new(32, 8), content = roblox.Content.fromUri("rbxassetid://77") }
		local shown = {}
		for i = 1, 120 do
			shown[i] = backend:create(
				if i % 2 == 0
					then look("image", "ray")
					else { kind = "image", object = object, u = 0, v = 0, u2 = 1, v2 = 1, cells = true }
			)
		end
		assert.equal({ there(), backend.waiting, backend:used() }, { 120, 0, 120 })
		assert.equal(shown[1].decal.TextureContent.Uri, "rbxassetid://77")
		for _, sprite in shown do
			backend:spare(sprite)
			assert.truthy(sprite.decal.TextureContent.Uri ~= "rbxassetid://77")
		end
		for _ = 1, 200 do
			backend:finish()
		end
		assert.equal({ there(), backend.waiting, backend:used() }, { 120, 120, 0 })
		-- Or is told another at once.
		local line = backend:create({ kind = "image", object = object, u = 0, v = 0, u2 = 1, v2 = 1, cells = true })
		assert.truthy(backend:setLook(line, look("image", "ray")))
		assert.equal(line.decal.Texture, "rbxassetid://8")
		assert.truthy(line.decal.TextureContent.Uri ~= "rbxassetid://77")
		backend:spare(line)
		backend:clear()
		assert.equal({ there(), backend.stock }, { 0, 0 })
	end,

	["what an image was told already it isn't told again"] = function()
		local backend, _, assets = setup()
		assets:add({ ray = { image = "rbxassetid://8", width = 32, height = 32 } })
		local sprite = backend:create(look("image", "ray"))
		local told: { string } = {}
		sprite.decal = setmetatable({}, {
			__newindex = function(_: any, name: string)
				table.insert(told, name)
			end,
		})
		backend:setColor(sprite, 1, 1, 1, 0.5)
		assert.equal(told, { "Color3", "Transparency" })
		backend:setColor(sprite, 1, 1, 1, 0.5)
		assert.equal(#told, 2)
		backend:setColor(sprite, 1, 1, 1, 1)
		assert.equal(told, { "Color3", "Transparency", "Transparency" })
	end,

	["an image that is hidden waits in its cell where the camera doesn't see it, and goes away if nobody shows it for long"] = function()
		local backend, _, assets = setup()
		assets:add({ ray = { image = "rbxassetid://8", width = 32, height = 32 } })
		local function cell(where: any): string
			return `{where.X // 128} {where.Y // 128} {where.Z // 128}`
		end
		local sprite, plain = backend:create(look("image", "ray")), backend:create(look("rect"))
		-- Anywhere in what a camera sees, wherever that is: at the edges of cells too, which are 2,560 units wide.
		for _, x in { 700, 2500, 2560, 2700, 5000 } do
			for _, y in { 400, 2400, 2600 } do
				backend:watch(x - 640, y - 360, x + 640, y + 360)
				for _, place in { { 0, 0 }, { -600, 300 }, { 639, -359 } } do
					backend:move({ sprite, plain }, { x + place[1], y + place[2], 3, 90, x, y, 3, 0 }, 2)
					local was = sprite.part.CFrame
					backend:move({}, {}, 0, { sprite, plain }, 2)
					local now = sprite.part.CFrame
					assert.equal(cell(now), cell(was), `{x} {y}`)
					assert.near(now.UpVector.Y, -1, 1e-6)
					local toX, toY = now.X * 20, -now.Z * 20
					assert.truthy(
						math.abs(toX - x) > 640 + 100 or math.abs(toY - y) > 360 + 100,
						`{toX} {toY}: it is in view`
					)
					-- What has one color shows from below too.
					assert.near(plain.part.CFrame.Y, -10000, 1e-3)
				end
			end
		end
		-- Where all of a cell is seen it turns over in its place.
		backend:watch(-9000, -9000, 9000, 9000)
		backend:move({ sprite }, { 1000, 1000, 3, 0 }, 1)
		backend:hideAll({ sprite }, 1)
		assert.near(sprite.part.CFrame.X, 50, 1e-4)
		assert.near(sprite.part.CFrame.UpVector.Y, -1, 1e-6)

		-- 100 that are hidden: one is shown again, one is and hides once more. 40 a frame go away.
		local all = {}
		for i = 1, 100 do
			all[i] = backend:create(look("image", "ray"))
			backend:move({ all[i] }, { i * 8, 0, 3, 0 }, 1)
		end
		for _ = 1, 400 do
			backend:finish()
		end
		assert.near(sprite.part.CFrame.Y, -10000, 1e-3)
		backend:hideAll(all, 100)
		for n = 1, 299 do
			if n == 200 then
				backend:move({ all[1], all[2] }, { 8, 0, 3, 0, 16, 0, 3, 0 }, 2)
				backend:hide(all[2])
			end
			backend:finish()
		end
		local function gone(): number
			local count = 0
			for _, one in all do
				count += if one.part.CFrame.Y < -5000 then 1 else 0
			end
			return count
		end
		assert.equal(gone(), 0)
		local counts = {}
		for i = 1, 4 do
			backend:finish()
			counts[i] = gone()
		end
		assert.equal(counts, { 40, 80, 98, 98 })
		assert.near(all[1].part.CFrame.UpVector.Y, 1, 1e-6)
		for _ = 1, 300 do
			backend:finish()
		end
		assert.equal(gone(), 99, "but for the one that is shown")
	end,

	["a host says for how long a hidden image waits in its cell"] = function()
		local backend, _, assets = setup()
		assets:add({ ray = { image = "rbxassetid://9", width = 32, height = 32 } })
		local all = {}
		for i = 1, 60 do
			all[i] = backend:create(look("image", "ray"))
			backend:move({ all[i] }, { i * 8, 0, 3, 0 }, 1)
		end
		local function gone(frames: number): number
			for _ = 1, frames do
				backend:finish()
			end
			local count = 0
			for _, one in all do
				count += if one.part.CFrame.Y < -5000 then 1 else 0
			end
			return count
		end
		backend:hideAll(all, 60)
		assert.equal(gone(40), 0)
		-- Those that lie there already hear of it too.
		backend.lies = 41
		assert.equal(gone(1), 40)
		assert.equal(gone(1), 60)

		-- One that is destroyed as it lies there is asked nothing any more.
		backend.lies = 5
		local two = { backend:create(look("image", "ray")), backend:create(look("image", "ray")) }
		backend:move(two, { 8, 0, 3, 0, 16, 0, 3, 0 }, 2)
		backend:hideAll(two, 2)
		backend:destroy(two[1])
		for _ = 1, 10 do
			backend:finish()
		end
		assert.near(two[2].part.CFrame.Y, -10000, 1e-3)
	end,

	["the camera looks down with north up and sees the view's height"] = function()
		local world = host.new()
		local camera: any = { ViewportSize = roblox.Vector2.new(800, 600) }
		local rig = world.load("roblox/client/render/CameraRig").new(camera, roblox.Instance.new("Folder"))
		local width, height = rig:viewSize(4)
		assert.equal(width, 200)
		assert.equal(height, 150)
		rig:look(40, 24, height)
		local frame = camera.CFrame
		local studsX, studsZ = Space.toStuds(40, 24)
		assert.near(frame.X, studsX, 1e-4)
		assert.near(frame.Z, studsZ, 1e-4)
		vector(frame.LookVector, 0, -1, 0, "look")
		vector(frame.UpVector, 0, 0, -1, "up")
		vector(frame.RightVector, 1, 0, 0, "right")
		vector(camera.Focus.Position, studsX, 0, studsZ, "focus")
		-- The top of the view is half the field of view up from the middle.
		local function top(): number
			return math.tan(math.rad(camera.FieldOfView / 2)) * camera.CFrame.Y / Space.STUDS_PER_UNIT
		end
		assert.near(top(), 75, 0.01)
		-- Zoomed out as well, from as high as it may be.
		rig:look(40, 24, 2000)
		assert.near(top(), 1000, 0.01)
		assert.near(camera.CFrame.Y, Space.HIGHEST, 1e-3)
	end,

	["the world shows in its own colors, on black as far as any screen sees"] = function()
		local world = host.new()
		local folder = roblox.Instance.new("Folder")
		local camera: any = { ViewportSize = roblox.Vector2.new(3840, 2160) }
		local rig = world.load("roblox/client/render/CameraRig").new(camera, folder)
		-- Nothing but the ambient light, which is white, no fog as high as the camera gets, and no tone curve.
		local light = world.services.Lighting
		assert.equal(light.Ambient, roblox.Color3.new(1, 1, 1))
		assert.equal(light.OutdoorAmbient, roblox.Color3.new(1, 1, 1))
		assert.equal(light.Brightness, 0)
		-- Zoomed out all the way (Renderer.minZoomInGame).
		local width, height = rig:viewSize(0.5)
		assert.truthy(light.FogStart > Space.HIGHEST and light.FogEnd >= light.FogStart)
		assert.equal(
			light:FindFirstChildOfClass("ColorGradingEffect").TonemapperPreset,
			roblox.Enum.TonemapperPreset.Retro
		)
		rig:look(400, 300, height)
		local ground = folder:FindFirstChild("Ground")
		scenery(ground)
		assert.equal(ground.Color, roblox.Color3.new(0, 0, 0))
		assert.equal(ground.Transparency, 0)
		local x, z = Space.toStuds(400, 300)
		vector(ground.CFrame.Position, x, -1, z, "under the camera")
		-- A part is at most 2048 studs wide.
		assert.truthy(ground.Size.X <= 2048 and ground.Size.Z <= 2048)
		assert.truthy(ground.Size.X > width * Space.STUDS_PER_UNIT, "too narrow")
		assert.truthy(ground.Size.Z > height * Space.STUDS_PER_UNIT, "too short")
	end,

	["the runner ticks 60 times a second, stops when told, and stops at an error"] = function()
		local world = host.new()
		local heartbeat: any
		local connected = 0
		world.services.RunService = {
			Heartbeat = {
				Connect = function(_self: any, fn: any): any
					heartbeat = fn
					connected += 1
					return {
						Disconnect = function()
							connected -= 1
							heartbeat = function(_seconds: number) end
						end,
					}
				end,
			},
		}
		local ticks = 0
		local runner = world.load("roblox/server/Runner").new(function(due: number)
			ticks += due
			if ticks == 100 then
				error("the hundredth")
			end
		end)
		runner:start()
		runner:start()
		assert.equal(connected, 1)
		for _ = 1, 30 do
			heartbeat(1 / 30)
		end
		assert.equal(ticks, 60)
		heartbeat(10)
		assert.equal(ticks, 64)
		runner:stop()
		assert.equal(connected, 0)
		runner:start()
		for _ = 1, 10 do
			heartbeat(4 / 60)
		end
		assert.equal(ticks, 100)
		assert.equal(connected, 0)
		assert.truthy(string.find(runner.failure, "the hundredth", 1, true) ~= nil)
		assert.equal(#world.warnings, 1)
	end,

	["the floor bakes a chunk's sprites at their pixels, and frees them"] = function()
		local _, world, assets = setup()
		local drawnImages: { any } = {}
		local function image(size: any): any
			local self: any = { Size = size, calls = {}, destroyed = false }
			function self.DrawRectangle(_s: any, _p: any, s: any, _color: any, transparency: number, combine: any)
				-- Clear pixels, written over what was there.
				assert.equal(transparency, 1)
				assert.equal(combine, roblox.Enum.ImageCombineType.Overwrite)
				table.insert(self.calls, { what = "clear", size = s })
			end
			function self.DrawImageTransformed(_s: any, p: any, scale: any, turn: number, source: any)
				table.insert(self.calls, { what = "draw", p = p, scale = scale, turn = turn, source = source })
			end
			function self.ReadPixelsBuffer(_s: any, p: any, s: any): any
				return { p = p, s = s }
			end
			function self.WritePixelsBuffer(_s: any, _p: any, _s2: any, data: any)
				self.data = data
			end
			function self.Destroy()
				self.destroyed = true
			end
			return self
		end
		local memory = true
		world.services.AssetService = {
			CreateEditableImage = function(_self: any, options: any): any
				return if memory then image(options.Size) else nil
			end,
			CreateEditableImageAsync = function(_self: any, content: any): any
				table.insert(drawnImages, content.Uri)
				if content.Uri == "rbxassetid://9" then
					error("no access")
				end
				return image(roblox.Vector2.new(32, 64))
			end,
		}
		assets:add({ locked = { image = "rbxassetid://9", width = 32, height = 32 } })

		local SPRITE = 1
		local function region(name: string, u2: number?): any
			return { texture = { name = name }, u = 0, v = 0, u2 = u2 or 1, v2 = 1 }
		end
		-- The bottom right quarter of it.
		local corner = region("duo")
		corner.u, corner.v = 0.5, 0.75
		-- Chunk 0,0 runs from -4 to 236, so world 0,0 is 16 pixels from its left and bottom.
		local sprites = {
			{ region("duo"), 0, 0, 8, 16, 90 },
			{ region("duo", 0.5), 8, 0, 8, 8, 0 },
			{ region("locked"), 16, 0, 8, 8, 0 },
			{ region("duo"), 24, 0, 8, 8, 0 },
			{ corner, 100, 60, 4, 4, 0 },
		}
		local list: any = { SPRITE = SPRITE, count = #sprites }
		function list.kind(_self: any, _i: number): number
			return SPRITE
		end
		function list.source(_self: any, i: number): any
			return sprites[i + 1][1].texture
		end
		function list.uv(_self: any, i: number): ...any
			local shown = sprites[i + 1][1]
			return shown.u, shown.v, shown.u2, shown.v2
		end
		function list.rect(_self: any, i: number): ...any
			return table.unpack(sprites[i + 1] :: any, 2, 6)
		end
		-- White: as it is.
		function list.color(_self: any, _i: number): number
			return 0xfeffffff
		end

		local parent = roblox.Instance.new("Folder")
		local FloorBaker = world.load("roblox/client/render/FloorBaker")
		local baker = FloorBaker.new(assets, parent)
		local chunk = { x = 0, y = 0, dirty = false, baked = true, seen = 1 }
		memory = false
		assert.equal(baker:bake(chunk, { list }), false)
		memory = true
		assert.equal(baker:bake(chunk, { list }), true)
		local floor = baker.floors[chunk]
		local calls = floor.image.calls
		assert.equal(floor.image.Size, roblox.Vector2.new(960, 960))
		assert.equal(#calls, 5)
		scenery(floor.part)
		assert.equal(floor.part.Transparency, 1)
		assert.near(floor.part.Size.X, 240 * Space.STUDS_PER_UNIT, 1e-4)
		assert.near(floor.part.Size.Z, 240 * Space.STUDS_PER_UNIT, 1e-4)
		assert.equal(calls[1].what, "clear")
		assert.equal(calls[2].p, roblox.Vector2.new(16, 944))
		assert.equal(calls[2].turn, -90)
		assert.equal(calls[2].scale, roblox.Vector2.new(1, 1))
		assert.equal(calls[3].source.Size, roblox.Vector2.new(16, 64))
		assert.equal(calls[4].source, calls[2].source)
		assert.equal(calls[4].p, roblox.Vector2.new(112, 944))
		-- The left half is cut from the image's corner, and the quarter from its own.
		assert.equal(calls[3].source.data.p, roblox.Vector2.new(0, 0))
		assert.equal(calls[3].source.data.s, roblox.Vector2.new(16, 64))
		assert.equal(calls[5].source.data.p, roblox.Vector2.new(16, 48))
		assert.equal(calls[5].source.Size, roblox.Vector2.new(16, 16))
		assert.equal(calls[5].p, roblox.Vector2.new(416, 704))
		assert.equal(calls[5].scale, roblox.Vector2.new(1, 1))
		-- One that is to be a quarter as sharp is drawn as ever, and shows a copy made smaller by halves. The canvas waits for the next.
		local far = { x = 1, y = 0, dirty = false, baked = true, seen = 1 }
		assert.equal(baker:bake(far, { list }, nil, 1), true)
		local small = baker.floors[far].image
		assert.equal(small.Size, roblox.Vector2.new(240, 240))
		assert.equal(small.calls[1].p, roblox.Vector2.new(120, 120))
		assert.equal(small.calls[1].scale, roblox.Vector2.new(0.5, 0.5))
		local half = small.calls[1].source
		assert.equal(half.Size, roblox.Vector2.new(480, 480))
		assert.equal(half.destroyed, true)
		assert.equal(half.calls[1].p, roblox.Vector2.new(240, 240))
		assert.equal(half.calls[1].source.Size, roblox.Vector2.new(960, 960))
		assert.equal(baker.canvases.free, { half.calls[1].source })
		baker:drop(far)
		assert.equal(small.destroyed, true)
		assert.equal(#baker.canvases.free, 1)
		-- Each image is read once, the one that can't be is told once.
		assert.equal(table.concat(drawnImages, " "), "rbxassetid://7 rbxassetid://7 rbxassetid://9 rbxassetid://7")
		assert.equal(#world.warnings, 1)
		assert.near(floor.part.CFrame.X, Space.STUDS_PER_UNIT * 116, 1e-4)
		assert.near(floor.part.CFrame.Z, -Space.STUDS_PER_UNIT * 116, 1e-4)
		-- The image's left top is the chunk's.
		shownAt(floor.part, 0, 0, 116 - 120, 116 + 120, "left top")
		shownAt(floor.part, 1, 0, 116 + 120, 116 + 120, "right top")
		baker:place(chunk, 3)
		shownAt(floor.part, 0, 0, 116 - 120, 116 + 120, "left top, higher")
		shownAt(floor.part, 0, 1, 116 - 120, 116 - 120, "left bottom, higher")
		assert.equal(floor.part:FindFirstChildOfClass("Decal").TextureContent, world.contents[floor.image])
		-- Again, on the same part.
		assert.equal(baker:bake(chunk, { list }), true)
		assert.equal(baker.floors[chunk], floor)
		assert.equal(#drawnImages, 4)
		baker:drop(chunk)
		assert.equal(floor.image.destroyed, true)
		assert.equal(baker.floors[chunk], nil)
		baker:drop(chunk)

		-- From pages, each read once while the sprites are on it.
		table.clear(drawnImages)
		local pages: { [string]: any } = {}
		function world.services.AssetService.CreateEditableImageAsync(_self: any, content: any): any
			table.insert(drawnImages, content.Uri)
			pages[content.Uri] = image(roblox.Vector2.new(1024, 1024))
			return pages[content.Uri]
		end
		assets:add({
			duo = { image = "rbxassetid://20", width = 32, height = 64, left = 100, top = 200 },
			locked = { image = "rbxassetid://21", width = 32, height = 32, left = 0, top = 0 },
		})
		sprites[3], sprites[5] = sprites[5], sprites[3]
		local paged = FloorBaker.new(assets, parent)
		assert.equal(paged:bake(chunk, { list }), true)
		assert.equal(table.concat(drawnImages, " "), "rbxassetid://20 rbxassetid://21")
		local parts = paged.floors[chunk].image.calls
		assert.equal(parts[2].source.data, { p = roblox.Vector2.new(100, 200), s = roblox.Vector2.new(32, 64) })
		assert.equal(parts[3].source.data, { p = roblox.Vector2.new(100, 200), s = roblox.Vector2.new(16, 64) })
		assert.equal(parts[4].source.data, { p = roblox.Vector2.new(116, 248), s = roblox.Vector2.new(16, 16) })
		assert.equal(parts[6].source.data, { p = roblox.Vector2.new(0, 0), s = roblox.Vector2.new(32, 32) })
		assert.equal({ pages["rbxassetid://20"].destroyed, pages["rbxassetid://21"].destroyed }, { true, false })
	end,

	["many chunks that begin at once share the canvases, and leave memory for small images"] = function()
		local world = host.new()
		local service = pixels.service()
		world.services.AssetService = service
		service.holds = 80
		local waiting: { thread } = {}
		local function wait()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end
		world.task.wait, service.slow = wait, wait
		local FloorBaker = world.load("roblox/client/render/FloorBaker")
		-- A square has more sprites than are drawn in one frame.
		local paint = FloorBaker.paint
		function FloorBaker.paint(...: any): boolean
			wait()
			return paint(...)
		end
		local parent = roblox.Instance.new("Folder")
		local ground = FloorBaker.new(Assets.new(), parent, nil, FloorBaker.canvases(8))
		local list: any = { count = 0 }
		local results: { boolean } = {}
		local most, canvases = 0, 0
		-- All in one frame, as where the camera jumped to.
		local function begin(sharp: number, count: number)
			table.clear(results)
			for i = 1, count do
				world.task.spawn(function()
					table.insert(results, (ground:bake({ x = i, y = 0 }, { list }, wait, sharp)))
				end)
			end
			for _ = 1, 200 do
				most, canvases = math.max(most, service.used()), math.max(canvases, ground.canvases.count)
				local now = waiting
				waiting = {}
				for _, thread in now do
					assert.truthy(coroutine.resume(thread))
				end
			end
			assert.equal(#results, count)
			assert.equal(table.find(results, false), nil)
		end
		for _, sharp in { 4, 2, 1 } do
			begin(sharp, 40)
			assert.equal(canvases, 8)
			assert.truthy(most < 60, `{most} MB`)
			local kept = ground.canvases
			assert.equal({ #kept.free, kept.coming, kept.small }, { 8, 0, 0 })
		end
		-- Others have the rest of the memory: a canvas that is free makes room for a small one.
		repeat
			local other = service:CreateEditableImage({ Size = roblox.Vector2.new(200, 200) })
		until other == nil
		begin(2, 1)
		assert.equal(ground.canvases.count, 7)
		-- And what fails gives its canvas back.
		function FloorBaker.paint(): boolean
			error("broken")
		end
		assert.equal((pcall(ground.bake, ground, { x = 1, y = 0 }, { list }, wait)), false)
		assert.equal({ #ground.canvases.free, ground.canvases.coming }, { 7, 0 })
	end,

	["chunks share a few canvases: each shows what stays as soon as that is made"] = function()
		local world = host.new()
		local service = pixels.service()
		world.services.AssetService = service
		-- What waits for a frame, or for what stays.
		local waiting: { thread } = {}
		local function wait()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end
		local function frames(count: number)
			for _ = 1, count do
				local now = waiting
				waiting = {}
				for _, thread in now do
					assert.truthy(coroutine.resume(thread))
				end
			end
		end
		world.task.wait, service.slow = wait, wait
		local list: any = { count = 0 }
		local FloorBaker = world.load("roblox/client/render/FloorBaker")
		local parent = roblox.Instance.new("Folder")
		local ground = FloorBaker.new(Assets.new(), parent)
		local walls = FloorBaker.new(Assets.new(), parent, nil, ground.canvases)
		local function shown(floor: any): { string }
			local out = {}
			for _, decal in floor.part:GetChildren() do
				table.insert(out, string.match(decal.TextureContent.Uri, "^%a+") :: string)
			end
			table.sort(out)
			return out
		end

		-- Its canvas at once, what stays over that, and then only what stays.
		local first = { x = 0, y = 0 }
		assert.equal(ground:bake(first, { list }), true)
		local floor = ground.floors[first]
		local canvas = floor.image
		assert.equal(shown(floor), { "object" })
		frames(1)
		assert.equal(shown(floor), { "object", "opaque" })
		frames(9)
		assert.equal({ shown(floor), ground.canvases.free }, { { "object", "opaque" }, {} })
		frames(1)
		assert.equal(shown(floor), { "opaque" })
		assert.equal(ground.canvases.free, { canvas })

		-- A map of them, floor and walls, takes no more than six canvases: the next ones wait for one.
		local baked = 0
		local chunks = {}
		for i = 1, 20 do
			chunks[i] = { x = i, y = 0 }
		end
		local baking = coroutine.create(function()
			for _, chunk in chunks do
				assert.equal(ground:bake(chunk, { list }, wait), true)
				assert.equal(walls:bake(chunk, { list }, wait), true)
				baked += 1
			end
		end)
		assert.truthy(coroutine.resume(baking))
		assert.equal({ baked, service.count() }, { 3, 6 })
		local most = 0
		for _ = 1, 200 do
			frames(1)
			most = math.max(most, service.count())
		end
		assert.equal({ baked, most, #ground.canvases.free }, { 20, 6, 6 })
		for _, chunk in chunks do
			assert.equal({ shown(ground.floors[chunk]), shown(walls.floors[chunk]) }, { { "opaque" }, { "opaque" } })
		end

		-- Baked again while the last is still on its way: that one doesn't come.
		assert.equal(ground:bake(first, { list }), true)
		assert.equal(ground:bake(first, { list }), true)
		assert.equal(#floor.part:GetChildren(), 1)
		local content = floor.decal.TextureContent
		frames(1)
		assert.equal(service.opaques, 43)
		assert.equal({ content == world.contents[floor.image], shown(floor) }, { true, { "object", "opaque" } })
		frames(20)
		assert.equal({ shown(floor), service.count(), #ground.canvases.free }, { { "opaque" }, 6, 6 })

		-- One that goes meanwhile takes its canvas along, and so do the others that no chunk shows, when asked.
		assert.equal(ground:bake(first, { list }), true)
		ground:drop(first)
		assert.equal(service.count(), 6)
		frames(20)
		assert.equal(service.count(), 5)
		walls:rest()
		assert.equal({ service.count(), ground.canvases.count, #ground.canvases.free }, { 0, 0, 0 })

		-- Where nothing that stays can be made, each chunk keeps its canvas, as many as there is memory for.
		service.stays = false
		for i = 1, 8 do
			assert.equal(ground:bake(chunks[i], { list }), true)
			frames(20)
			assert.equal(shown(ground.floors[chunks[i]])[1], "object")
		end
		assert.equal(service.count(), 8)
		assert.equal(ground:bake(chunks[1], { list }), true)
		frames(20)
		assert.equal({ service.count(), #ground.canvases.free }, { 9, 1 })
		for i = 1, 8 do
			ground:drop(chunks[i])
		end
		ground:rest()
		assert.equal(service.count(), 0)
	end,
}
