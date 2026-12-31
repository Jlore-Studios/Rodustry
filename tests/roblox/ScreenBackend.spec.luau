--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface on the screen, under Lune's Roblox datatypes (tests/roblox/host.luau): what ScreenBackend makes of
-- sprites, the fonts Faces measures, and a scene drawn by Screen with both.

local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local Actor = require("../../src/core/arc/scene/Element") :: any
local Assets = require("../../roblox/client/render/Assets")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local HostFonts = require("../../src/view/HostFonts") :: any
local Label = require("../../src/core/arc/scene/ui/Label") :: any
local Rect = require("../../src/core/arc/math/geom/Rect") :: any
local Scene = require("../../src/core/arc/scene/Scene") :: any
local ScissorStack = require("../../src/core/arc/graphics/g2d/ScissorStack") :: any
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local TextureAtlas = require("../../src/core/arc/graphics/g2d/TextureAtlas") :: any
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion") :: any
local scenes = require("../scenes") :: any

-- TextService's widths: an i is a quarter of a line wide, any other character a half.
local function textService(asked: { string }?): any
	return {
		GetTextSize = function(_self: any, text: string, size: number, font: any, frame: any): any
			assert.truthy(frame.X >= 1e5)
			if asked ~= nil then
				table.insert(asked, `{text} {font.Name}`)
			end
			local width = 0
			for _, code in utf8.codes(text) do
				width += if code == string.byte("i") then size / 4 else size / 2
			end
			return roblox.Vector2.new(width, size)
		end,
	}
end

local function setup(images: boolean?): (any, any, any)
	local world = host.new()
	world.services.TextService = textService()
	local written: any = {}
	world.services.AssetService = {
		CreateEditableImage = function(_self: any, options: any): any
			if images == false then
				error("not here")
			end
			written.size = options.Size
			written.images = (written.images or 0) + 1
			return {
				WritePixelsBuffer = function(_image: any, _at: any, size: any, pixels: buffer)
					assert.equal(buffer.len(pixels), size.X * size.Y * 4)
					written.pixels = pixels
				end,
			}
		end,
	}
	local assets = Assets.new()
	assets:add({
		duo = { image = "rbxassetid://7", width = 32, height = 64 },
		["icon-font/ok"] = { image = "rbxassetid://8", width = 48, height = 48 },
	})
	local parent = roblox.Instance.new("Folder")
	local backend = world.load("roblox/client/render/ScreenBackend").new(assets, parent)
	return backend, { world = world, assets = assets, parent = parent, written = written }, backend.gui
end

local function look(kind: string, image: string?): any
	return { kind = kind, image = image, u = 0, v = 0, u2 = 1, v2 = 1 }
end

local function put(backend: any, sprite: any, x: number, y: number, level: number, rotation: number?)
	backend:move({ sprite }, { x, y, level, rotation or 0 }, 1)
	backend:finish()
end

-- A box from the left and the bottom edge of what it is in: its left, bottom, width and height.
local function box(object: any): string
	local position, size = object.Position, object.Size
	assert.equal(position.X.Scale, 0)
	assert.equal(position.Y.Scale, 1)
	assert.equal(object.AnchorPoint, roblox.Vector2.new(0, 0))
	return `{position.X.Offset} {-position.Y.Offset - size.Y.Offset} {size.X.Offset} {size.Y.Offset}`
end

local function vector(v: any): string
	return `{v.X} {v.Y}`
end

local function font(parameter: any?, images: any?): any
	local all: any = { size = 10, borderWidth = 0, shadowOffsetY = 0 }
	for name, value in parameter or {} do
		all[name] = value
	end
	local face = {
		font = roblox.Enum.Font.RobotoMono,
		line = 1.2,
		images = images,
		boxHeight = function(size: number): number
			return size * 1.5
		end,
	}
	return { file = "a", face = face, parameter = all }
end

local function glyph(code: number, of: any): any
	local result = look("glyph")
	result.code, result.font = code, of
	return result
end

-- The interface's fonts as the game loads them, on Faces.
local function faces(world: any): any
	return world.load("roblox/client/Faces")
end

-- What a pane's text and an image beside it are on the screen, with letters that are one sprite where they can be (SpriteFrame.LINES) or without.
local function inPane(lines: boolean, want: { string })
	scenes.hosted(function()
		local _, made = setup()
		local world, screen = made.world, scenes.screen
		world.load("roblox/client/render/SpriteFrame").LINES = lines
		screen.width, screen.height = 200, 100
		Core.atlas = TextureAtlas.blankAtlas()
		local face = faces(world).text(roblox.Enum.Font.RobotoMono)
		local letters = HostFonts.new("fonts/font.woff", face, {
			size = 10,
			characters = "\0",
			borderWidth = 0,
			shadowOffsetY = 0,
			spaceX = 0,
			fallback = {},
		})
		Core.scene = Scene.new()
		local label = Label.new("ab c", Label.LabelStyle.new(letters, Color.white:cpy()))
		local pane = ScrollPane.new(label, ScrollPane.ScrollPaneStyle.new())
		pane:setBounds(20, 10, 10, 40)
		Core.scene:add(pane)
		local mark = Actor.new()
		function mark.draw(_self: any)
			local duo = TextureRegion.new(Texture.new("duo", 32, 64))
			Draw.color(1, 0, 0)
			Draw.rect(duo, 150, 50, 32, 64)
		end
		Core.scene:add(mark)

		local shown = world.load("roblox/client/Screen").new(made.assets, made.parent)
		local before = Core.batch
		shown:frame(function()
			Core.scene:act(0)
			Core.scene:draw()
		end)
		assert.equal(Core.batch, before)

		local gui = shown.backend.gui
		local seen = {}
		for _, object in gui:GetChildren() do
			local what = if object.ClassName == "Frame"
				then `cut {object:GetChildren()[1].Text}`
				elseif object.ClassName == "TextLabel" then object.Text
				else object.Image
			table.insert(seen, `{what} {box(object)}`)
		end
		table.sort(seen)
		assert.equal(table.concat(seen, "\n"), table.concat(want, "\n"))

		-- What a frame can't draw is an error, and the batch is put back.
		assert.errors(function()
			shown:frame(function()
				error("no")
			end)
		end, "no")
		assert.equal(Core.batch, before)
	end)
end

-- Has a label say one text after another, and gives its sprites from the left, "text left width". The letters of a font of 10 pixels are 6 wide here, and V
-- is closer to an A before it, and as much further from a T after it. wide: Roblox has each this much as wide. objects: how many labels there are.
local function written(options: any, run: (say: (text: string) -> { string }, objects: () -> number) -> ())
	scenes.hosted(function()
		local _, made = setup()
		local world, screen = made.world, scenes.screen
		local plainly = textService()
		world.services.TextService = {
			GetTextSize = function(self: any, text: string, size: number, of: any, frame: any): any
				local all = plainly.GetTextSize(self, text, size, of, frame)
				local _, closer = string.gsub(text, "AV", "")
				local _, further = string.gsub(text, "VT", "")
				return roblox.Vector2.new(all.X * (options.wide or 1) + (further - closer) * size * 0.45, all.Y)
			end,
		}
		world.load("roblox/client/render/SpriteFrame").LINES = options.off ~= true
		screen.width, screen.height = 200, 100
		Core.atlas = TextureAtlas.blankAtlas()
		local letters = HostFonts.new("fonts/font.woff", faces(world).text(roblox.Enum.Font.RobotoMono), {
			size = 10,
			characters = "\0",
			borderWidth = options.borderWidth or 0,
			borderColor = options.borderColor,
			shadowOffsetY = 0,
			spaceX = 0,
			fallback = {},
		})
		Core.scene = Scene.new()
		local label = Label.new("", Label.LabelStyle.new(letters, Color.white:cpy()))
		Core.scene:add(label)
		local shown = world.load("roblox/client/Screen").new(made.assets, made.parent)
		local gui = shown.backend.gui
		run(function(text: string): { string }
			label:setText(text)
			label:setBounds(0, 10, 200, 40)
			shown:frame(function()
				Core.scene:act(0)
				Core.scene:draw()
			end)
			local seen = {}
			for _, object in gui:GetChildren() do
				if object.ClassName == "TextLabel" and object.Visible then
					table.insert(seen, object)
				end
			end
			table.sort(seen, function(a, b): boolean
				return a.Position.X.Offset < b.Position.X.Offset
			end)
			local out = {}
			for i, object in seen do
				out[i] = `{object.Text} {object.Position.X.Offset} {object.Size.X.Offset}`
			end
			return out
		end, function(): number
			return #gui:GetChildren()
		end)
	end)
end

local tests = {
	["the gui covers the window and sorts by level"] = function()
		local _, _, gui = setup()
		assert.equal(gui.ScreenInsets, roblox.Enum.ScreenInsets.None)
		assert.equal(gui.ZIndexBehavior, roblox.Enum.ZIndexBehavior.Sibling)
		assert.equal(gui.ResetOnSpawn, false)
	end,

	["a rectangle is a frame, from the bottom of the screen"] = function()
		local backend, _, gui = setup()
		local sprite = backend:create(look("rect"))
		assert.equal(#gui:GetChildren(), 1)
		local frame = gui:GetChildren()[1]
		assert.equal(frame.ClassName, "Frame")
		assert.equal(frame.Visible, false)
		assert.equal(frame.BorderSizePixel, 0)
		backend:setSize(sprite, 30, 10)
		backend:setColor(sprite, 1, 0.5, 0, 0.25)
		put(backend, sprite, 100, 50, 7)
		assert.equal(frame.Visible, true)
		assert.equal(frame.ZIndex, 7)
		assert.equal(box(frame), "85 45 30 10")
		assert.equal(frame.BackgroundTransparency, 0.75)
		assert.near(frame.BackgroundColor3.G, 0.5, 1e-6)
		-- Its edges are rounded each by itself, so its neighbor's fall on them.
		backend:setSize(sprite, 10.5, 10)
		put(backend, sprite, 5.25, 5, 7)
		assert.equal(box(frame), "0 0 11 10")
		put(backend, sprite, 15.75, 5, 7)
		assert.equal(box(frame), "11 0 10 10")
		-- A thin line is still there.
		backend:setSize(sprite, 0.2, 10)
		backend:finish()
		assert.equal(string.split(box(frame), " ")[3], "1")
		backend:hide(sprite)
		assert.equal(frame.Visible, false)
		backend:destroy(sprite)
		assert.equal(#gui:GetChildren(), 0)
	end,

	["an image shows its part, mirrored and cut"] = function()
		local backend, _, gui = setup()
		local whole = backend:create(look("image", "duo"))
		local label = gui:GetChildren()[1]
		assert.equal(label.ClassName, "ImageLabel")
		assert.equal(label.Image, "rbxassetid://7")
		assert.equal(label.BackgroundTransparency, 1)
		backend:setSize(whole, 64, 64)
		put(backend, whole, 100, 100, 1)
		assert.equal(vector(label.ImageRectSize), "0 0")
		assert.equal(box(label), "68 68 64 64")
		backend:setColor(whole, 0, 1, 0, 0.5)
		assert.equal(label.ImageTransparency, 0.5)
		assert.equal(label.ImageColor3, roblox.Color3.new(0, 1, 0))
		assert.equal(label.BackgroundTransparency, 1)

		-- A quarter off its left and an eighth off its top: of the image's left and top, y going down.
		backend:setCut(whole, 0.25, 0, 0, 0.125)
		backend:finish()
		assert.equal(vector(label.ImageRectOffset), "8 8")
		assert.equal(vector(label.ImageRectSize), "24 56")
		assert.equal(box(label), "84 68 48 56")
		-- Mirrored, what is cut on the left was on the image's right.
		backend:setFlip(whole, true, false)
		backend:finish()
		assert.equal(vector(label.ImageRectOffset), "24 8")
		assert.equal(vector(label.ImageRectSize), "-24 56")
		backend:setFlip(whole, false, true)
		backend:finish()
		assert.equal(vector(label.ImageRectOffset), "8 56")
		assert.equal(vector(label.ImageRectSize), "24 -56")
		backend:setCut(whole, 0, 0, 0, 0)
		backend:setFlip(whole, false, false)
		backend:finish()
		assert.equal(vector(label.ImageRectOffset), "0 0")
		assert.equal(vector(label.ImageRectSize), "0 0")

		local part = look("image", "duo")
		part.u, part.v2 = 0.5, 0.25
		local sprite = backend:create(part)
		backend:setSize(sprite, 16, 16)
		put(backend, sprite, 8, 8, 1)
		local second = gui:GetChildren()[2]
		assert.equal(vector(second.ImageRectOffset), "16 0")
		assert.equal(vector(second.ImageRectSize), "16 16")
	end,

	["a nine patch is one image, sliced, whose corners are as large as they are told"] = function()
		local backend, given, gui = setup()
		given.assets:add({ button = { image = "rbxassetid://9", width = 40, height = 20, left = 100, top = 200 } })
		local patch = look("image", "button")
		patch.u, patch.v, patch.u2, patch.v2 = 1 / 40, 1 / 20, 39 / 40, 19 / 20
		patch.cells, patch.slice = true, { 6 / 40, 3 / 20, 8 / 40, 5 / 20 }
		local sprite = backend:create(patch)
		backend:setPart(sprite, 40 * 1.5, 0, 0, 0)
		backend:setSize(sprite, 100, 60)
		put(backend, sprite, 60, 50, 1)
		assert.equal(#gui:GetChildren(), 1)
		local label = gui:GetChildren()[1]
		assert.equal(box(label), "10 20 100 60")
		assert.equal(vector(label.ImageRectOffset), "101 201")
		assert.equal(vector(label.ImageRectSize), "38 18")
		assert.equal(label.ScaleType, roblox.Enum.ScaleType.Slice)
		-- From the corner of the part that is shown, in the image's pixels.
		assert.equal(label.SliceCenter, roblox.Rect.new(6, 3, 30, 13))
		assert.near(label.SliceScale, 1.5, 1e-6)
	end,

	["an image on a page shows its place there"] = function()
		local backend, scene, gui = setup()
		scene.assets:add({ duo = { image = "rbxassetid://7", width = 32, height = 64, left = 100, top = -2 } })
		local whole = backend:create(look("image", "duo"))
		backend:setSize(whole, 32, 64)
		put(backend, whole, 100, 100, 1)
		local label = gui:GetChildren()[1]
		assert.equal(vector(label.ImageRectOffset), "100 -2")
		assert.equal(vector(label.ImageRectSize), "32 64")
		backend:setCut(whole, 0.25, 0, 0, 0.125)
		backend:setFlip(whole, true, false)
		backend:finish()
		assert.equal(vector(label.ImageRectOffset), "124 6")
		assert.equal(vector(label.ImageRectSize), "-24 56")
	end,

	["a turned sprite turns around its middle, counterclockwise"] = function()
		local backend, _, gui = setup()
		local sprite = backend:create(look("rect"))
		backend:setSize(sprite, 30, 10)
		put(backend, sprite, 100, 50, 1, 30)
		local frame = gui:GetChildren()[1]
		assert.equal(frame.Rotation, -30)
		assert.equal(box(frame), "85 45 30 10")
		put(backend, sprite, 100, 50, 1, 0)
		assert.equal(frame.Rotation, 0)
	end,

	["one that turns a little is told once its edge is a quarter of a pixel off"] = function()
		local backend, _, gui = setup()
		local sprite = backend:create(look("rect"))
		backend:setSize(sprite, 30, 10)
		put(backend, sprite, 100, 50, 1, 30)
		local frame = gui:GetChildren()[1]
		local told = { frame.Rotation }
		for i = 1, 100 do
			local rotation = 30 + i / 10
			put(backend, sprite, 100, 50, 1, rotation)
			if frame.Rotation ~= told[#told] then
				table.insert(told, frame.Rotation)
			end
			assert.truthy(math.abs(frame.Rotation + rotation) * math.pi / 180 * 15 <= 0.2501, `at {rotation}`)
		end
		assert.equal(#told, 11)
		-- What is upright again is exactly that.
		put(backend, sprite, 100, 50, 1, 0.1)
		put(backend, sprite, 100, 50, 1, 0)
		assert.equal(frame.Rotation, 0)
	end,

	["a missing image is a rectangle of its own color"] = function()
		local backend, _, gui = setup()
		local sprite = backend:create(look("image", "nope"))
		backend:setSize(sprite, 4, 4)
		backend:setColor(sprite, 0, 1, 0, 0.5)
		put(backend, sprite, 2, 2, 1)
		local frame = gui:GetChildren()[1]
		assert.equal(frame.ClassName, "Frame")
		assert.equal(frame.BackgroundColor3, roblox.Color3.new(1, 0, 1))
		assert.equal(frame.BackgroundTransparency, 0.5)
	end,

	["triangles share one image, made once"] = function()
		local backend, made, gui = setup()
		for _ = 1, 2 do
			local sprite = backend:create(look("triangle"))
			backend:setSize(sprite, 20, 10)
			backend:setFlip(sprite, false, true)
			backend:setColor(sprite, 1, 0, 0, 1)
			put(backend, sprite, 10, 5, 1)
		end
		assert.equal(made.written.images, 1)
		local label = gui:GetChildren()[2]
		assert.equal(vector(label.ImageRectOffset), "0 64")
		assert.equal(vector(label.ImageRectSize), "64 -64")
		assert.equal(label.ImageColor3, roblox.Color3.new(1, 0, 0))
		-- The top left is clear, the bottom right and the diagonal white.
		local pixels, side = made.written.pixels, made.written.size.X
		local function alpha(x: number, y: number): number
			return buffer.readu8(pixels, (y * side + x) * 4 + 3)
		end
		assert.equal(alpha(0, 0), 0)
		assert.equal(alpha(side - 1, side - 1), 255)
		assert.equal(alpha(0, side - 1), 255)
		assert.equal(alpha(0, side - 2), 0)
	end,

	["a rectangle's color runs from one side to the other, as the color picker's bars do"] = function()
		scenes.hosted(function()
			local _, made = setup()
			local world, screen = made.world, scenes.screen
			screen.width, screen.height = 200, 100
			Core.atlas = TextureAtlas.blankAtlas()
			local shown = world.load("roblox/client/Screen").new(made.assets, made.parent)
			local black, red = Color.valueOf("000000"):toFloatBits(), Color.valueOf("ff0000"):toFloatBits()
			local clear = Color.valueOf("ff000000"):toFloatBits()
			local function seen(draw: () -> ()): string
				shown:frame(draw)
				local out = {}
				for _, object in shown.backend.gui:GetChildren() do
					if not object.Visible then
						continue
					end
					local gradient = object:FindFirstChildOfClass("UIGradient")
					if gradient == nil then
						table.insert(out, `{box(object)} {string.lower(object.BackgroundColor3:ToHex())}`)
						continue
					end
					local ends = {}
					for i, point in gradient.Color.Keypoints do
						ends[i] = `{string.lower(point.Value:ToHex())} {string.format(
							"%.2f",
							gradient.Transparency.Keypoints[i].Value
						)}`
					end
					table.insert(out, `{box(object)} turned {object.Rotation}: {table.concat(ends, " to ")}`)
				end
				table.sort(out)
				return table.concat(out, "; ")
			end
			-- As ColorPicker draws one: the first and the last corner have one color. It lies on its side, so it is turned.
			local function bar(first: number, second: number)
				Fill.quad(20, 10, first, 120, 10, second, 120, 30, second, 20, 30, first)
			end
			assert.equal(
				seen(function()
					bar(black, red)
				end),
				"20 10 100 20 turned 0: 000000 0.00 to ff0000 0.00"
			)
			-- The same one hears its new colors.
			assert.equal(
				seen(function()
					bar(clear, red)
				end),
				"20 10 100 20 turned 0: ff0000 1.00 to ff0000 0.00"
			)
			-- Up and down, and the other way around.
			assert.equal(
				seen(function()
					Fill.quad(20, 10, red, 60, 10, red, 60, 50, black, 20, 50, black)
				end),
				"20 10 40 40 turned -90: ff0000 0.00 to 000000 0.00"
			)
			-- A pane shows a quarter of the way.
			assert.equal(
				seen(function()
					ScissorStack.push(Rect.new(45, 0, 25, 100))
					bar(black, red)
					Draw.flush()
					ScissorStack.pop()
				end),
				"45 10 25 20 turned 0: 400000 0.00 to 800000 0.00"
			)
			-- One color is a plain one.
			assert.equal(
				seen(function()
					Fill.quad(20, 10, red, 20, 30, red, 120, 30, red, 120, 10, red)
				end),
				"20 10 100 20 ff0000"
			)
		end)
	end,

	["where Roblox makes no images, triangles aren't seen, and it says so once"] = function()
		local backend, made, gui = setup(false)
		for _ = 1, 2 do
			local sprite = backend:create(look("triangle"))
			backend:setSize(sprite, 20, 10)
			backend:setColor(sprite, 1, 0, 0, 1)
			put(backend, sprite, 10, 5, 1)
		end
		assert.equal(#made.world.warnings, 1)
		assert.equal(gui:GetChildren()[1].BackgroundTransparency, 1)
	end,

	["a character is a label of its font's size"] = function()
		local backend, _, gui = setup()
		local sprite = backend:create(glyph(string.byte("A"), font()))
		backend:setSize(sprite, 8, 30)
		backend:setColor(sprite, 1, 1, 0, 0.5)
		put(backend, sprite, 14, 25, 3)
		local label = gui:GetChildren()[1]
		assert.equal(label.ClassName, "TextLabel")
		assert.equal(label.Text, "A")
		assert.equal(label.Font, roblox.Enum.Font.RobotoMono)
		-- Its box is twice as tall as the font's (15), and a line is 1.2 of its size (10).
		assert.equal(label.TextSize, 24)
		assert.equal(label.TextTransparency, 0.5)
		assert.equal(label.TextColor3, roblox.Color3.new(1, 1, 0))
		assert.equal(box(label), "10 10 8 30")
		assert.equal(#label:GetChildren(), 0)
		backend:create(glyph(0, font()))
		assert.equal(gui:GetChildren()[2].Text, "□")
		backend:create(glyph(0x4E2D, font()))
		assert.equal(gui:GetChildren()[3].Text, "中")
	end,

	["a character has its font's border and shadow"] = function()
		local backend, _, gui = setup()
		local parameter = { borderWidth = 2, borderColor = Color.new(0, 0, 1, 1) }
		local bordered = backend:create(glyph(65, font(parameter)))
		backend:setSize(bordered, 8, 30)
		backend:setColor(bordered, 1, 1, 1, 0.25)
		put(backend, bordered, 4, 15, 1)
		local stroke = gui:GetChildren()[1]:GetChildren()[1]
		assert.equal(stroke.ClassName, "UIStroke")
		assert.equal(stroke.Thickness, 4)
		assert.equal(stroke.Color, roblox.Color3.new(0, 0, 1))
		assert.equal(stroke.Transparency, 0.75)
		-- Upstream has both in the glyph's own pixels (FreeTypeFontGenerator), which the batch's shader multiplies by the
		-- text's color.
		backend:setColor(bordered, 1, 0, 0.5, 1)
		assert.equal(stroke.Color, roblox.Color3.new(0, 0, 0.5))

		parameter = { shadowOffsetY = 2, shadowColor = Color.new(1, 0, 0, 0.5) } :: any
		local shaded = backend:create(glyph(65, font(parameter)))
		backend:setSize(shaded, 8, 30)
		backend:setColor(shaded, 0, 1, 0, 0.5)
		put(backend, shaded, 4, 15, 9)
		-- The shadow holds the character, and lies as far below it as the font asks, at this scale.
		local shadow = gui:GetChildren()[2]
		assert.equal(shadow.ZIndex, 9)
		assert.equal(shadow.TextColor3, roblox.Color3.new(0, 0, 0))
		backend:setColor(shaded, 0.5, 1, 0, 0.5)
		assert.equal(shadow.TextColor3, roblox.Color3.new(0.5, 0, 0))
		backend:setColor(shaded, 0, 1, 0, 0.5)
		assert.equal(shadow.TextTransparency, 0.75)
		assert.equal(box(shadow), "0 -4 8 30")
		local text = shadow:GetChildren()[1]
		assert.equal(text.Visible, true)
		assert.equal(text.TextColor3, roblox.Color3.new(0, 1, 0))
		assert.equal(text.TextTransparency, 0.5)
		assert.equal(text.Position, roblox.UDim2.fromOffset(0, -4))
		assert.equal(text.Size, roblox.UDim2.fromScale(1, 1))
		assert.equal(text.TextSize, shadow.TextSize)
	end,

	["an icon in a font with a border has one"] = function()
		local backend, _, gui = setup()
		local icon = glyph(
			1,
			font({ borderWidth = 2, borderColor = Color.new(0.5, 0.5, 0.5, 1) }, function(): string?
				return "icon-font/ok"
			end)
		)
		local sprite = backend:create(icon)
		backend:setSize(sprite, 20, 30)
		backend:setColor(sprite, 1, 0, 0.5, 0.5)
		put(backend, sprite, 10, 15, 3)
		local frame = gui:GetChildren()[1]
		assert.equal({ frame.ClassName, frame.BackgroundTransparency, frame.ZIndex }, { "Frame", 1, 3 } :: { any })
		assert.equal(box(frame), "0 5 20 20")
		-- The icon on every side in the border's color, as far as a letter's border is wide, and itself in front.
		local function around(): (number, number)
			local count, far = 0, 0
			for _, image in frame:GetChildren() do
				assert.equal({ image.Size, image.Visible }, { roblox.UDim2.fromScale(1, 1), true } :: { any })
				assert.equal({ image.Image, image.ImageTransparency }, { "rbxassetid://8", 0.5 } :: { any })
				if image.ZIndex == 1 then
					count += 1
					far = math.max(far, image.Position.X.Offset)
					assert.equal(image.ImageColor3, roblox.Color3.new(0.5, 0, 0.25))
				else
					assert.equal(image.ZIndex, 2)
					assert.equal(image.ImageColor3, roblox.Color3.new(1, 0, 0.5))
					assert.equal(image.Position, roblox.UDim2.fromOffset(0, 0))
				end
			end
			return count, far
		end
		assert.equal({ around() }, { 8, 4 })
		-- Where a scissor cuts it, no border lies beyond.
		backend:setCut(sprite, 0, 0.5, 0, 0)
		backend:finish()
		assert.equal(box(frame), "0 15 20 10")
		assert.equal({ around() }, { 8, 0 })
	end,

	["a cut character is seen through a window"] = function()
		local backend, _, gui = setup()
		local sprite = backend:create(glyph(65, font()))
		backend:setSize(sprite, 8, 30)
		put(backend, sprite, 14, 25, 3)
		backend:setCut(sprite, 0.5, 0, 0, 0.1)
		backend:finish()
		assert.equal(#gui:GetChildren(), 1)
		local frame = gui:GetChildren()[1]
		assert.equal(frame.ClassName, "Frame")
		assert.equal(frame.ClipsDescendants, true)
		assert.equal(frame.BackgroundTransparency, 1)
		assert.equal(frame.ZIndex, 3)
		assert.equal(frame.Visible, true)
		assert.equal(box(frame), "14 10 4 27")
		local label = frame:GetChildren()[1]
		assert.equal(label.Visible, true)
		assert.equal(label.Position, roblox.UDim2.fromOffset(-4, -3))
		assert.equal(label.Size, roblox.UDim2.fromOffset(8, 30))

		backend:hide(sprite)
		assert.equal(frame.Visible, false)
		put(backend, sprite, 24, 25, 5)
		assert.equal(frame.Visible, true)
		assert.equal(frame.ZIndex, 5)
		assert.equal(box(frame), "24 10 4 27")
		backend:setCut(sprite, 0, 0, 0, 0)
		backend:finish()
		assert.equal(#gui:GetChildren(), 1)
		assert.equal(gui:GetChildren()[1], label)
		assert.equal(label.ZIndex, 5)
		assert.equal(box(label), "20 10 8 30")

		-- One that is cut and then turned is whole again.
		backend:setCut(sprite, 0.5, 0, 0, 0)
		backend:finish()
		backend:setCut(sprite, 0, 0, 0, 0)
		put(backend, sprite, 24, 25, 5, 90)
		assert.equal(gui:GetChildren()[1], label)
		assert.equal(label.Rotation, -90)
		backend:setCut(sprite, 0.5, 0, 0, 0)
		put(backend, sprite, 24, 25, 5)
		backend:destroy(sprite)
		assert.equal(#gui:GetChildren(), 0)
	end,

	["a character of an icon font is a sprite"] = function()
		local backend, _, gui = setup()
		local of = font(nil, function(code: number): string?
			return if code == 1 then "icon-font/ok" elseif code == 2 then "icon-font/nope" else nil
		end)
		local sprite = backend:create(glyph(1, of))
		backend:setSize(sprite, 30, 30)
		backend:setColor(sprite, 1, 0, 0, 0.5)
		put(backend, sprite, 15, 15, 1)
		local label = gui:GetChildren()[1]
		assert.equal(label.Image, "rbxassetid://8")
		assert.equal(label.ScaleType, roblox.Enum.ScaleType.Fit)
		assert.equal(label.ImageTransparency, 0.5)
		assert.equal(box(label), "0 0 30 30")
		local missing = backend:create(glyph(2, of))
		backend:setColor(missing, 1, 1, 1, 1)
		assert.equal(gui:GetChildren()[2].BackgroundColor3, roblox.Color3.new(1, 0, 1))
		assert.equal(gui:GetChildren()[2].BackgroundTransparency, 0)
	end,

	["an icon among a text's letters is as high as it is wide"] = function()
		local backend, _, gui = setup()
		local sprite = backend:create(
			glyph(
				1,
				font({ shadowOffsetY = 2, shadowColor = Color.new(0.5, 0.5, 0.5, 0.5) }, function(code: number): string?
					return if code == 1 then "icon-font/ok" else nil
				end)
			)
		)
		backend:setSize(sprite, 20, 30)
		put(backend, sprite, 10, 15, 1)
		local label = gui:GetChildren()[1]
		assert.equal(label.ClassName, "ImageLabel")
		-- The shadow holds the icon, and lies as far below it as a letter's.
		local function icon(): string
			local inner = label:GetChildren()[1]
			assert.equal({ inner.Size, inner.ImageRectSize }, { roblox.UDim2.fromScale(1, 1), label.ImageRectSize })
			assert.equal({ inner.ImageRectOffset, inner.Visible }, { label.ImageRectOffset, true } :: { any })
			local x, y, width, height = string.match(box(label), "^(%S+) (%S+) (%S+) (%S+)$")
			return `{x} {tonumber(y) :: number - inner.Position.Y.Offset} {width} {height}`
		end
		assert.equal(icon(), "0 5 20 20")
		assert.equal(box(label), "0 1 20 20")
		backend:setColor(sprite, 1, 0, 0.5, 0.5)
		assert.equal(label.ImageColor3, roblox.Color3.new(0.5, 0, 0.25))
		assert.equal(label.ImageTransparency, 0.75)
		local color = label:GetChildren()[1]
		assert.equal({ color.ImageColor3, color.ImageTransparency }, { roblox.Color3.new(1, 0, 0.5), 0.5 } :: { any })
		assert.equal(label.ImageRectSize, roblox.Vector2.zero)
		-- What is cut of the line may be above the icon, or some of it too.
		backend:setCut(sprite, 0, 0, 0, 5 / 30)
		backend:finish()
		assert.equal(icon(), "0 5 20 20")
		backend:setCut(sprite, 0, 0, 0, 0.5)
		backend:finish()
		assert.equal(icon(), "0 5 20 10")
		backend:setCut(sprite, 0, 0.5, 0, 0)
		backend:finish()
		assert.equal(icon(), "0 15 20 10")
		-- Where a scissor cuts the icon's foot, no shadow lies beyond.
		assert.equal(box(label), "0 15 20 10")
	end,

	["Faces measures a font's characters once, spaces too"] = function()
		local world = host.new()
		local asked: { string } = {}
		world.services.TextService = textService(asked)
		local face = faces(world).text(roblox.Enum.Font.RobotoMono)
		-- Half a line, and a line is 1.2 ems.
		assert.near(face.advance(65, 20), 12, 1e-9)
		assert.near(face.advance(32, 20), 12, 1e-9)
		assert.near(face.advance(105, 10), 3, 1e-9)
		assert.near(face.advance(0, 10), 6, 1e-9)
		local count = #asked
		assert.near(face.advance(65, 40), 24, 1e-9)
		assert.equal(#asked, count)
		-- The last two are the halves of an emoji's, as another player's ping may have.
		for _, code in { 1, 10, 31, 0x7F, 0x9F, 0xE000, 0xF8FF, 0xD83C, 0xDF89 } do
			assert.equal(face.advance(code, 10), nil, tostring(code))
		end
		local icons = faces(world).icons({ [0xE800] = "ok" })
		assert.equal(icons.advance(0xE800, 30), 30)
		assert.equal(icons.advance(0, 30), 30)
		assert.equal(icons.advance(65, 30), nil)
		assert.equal(icons.images(0xE800), "icon-font/ok")
		assert.equal(icons.images(65), nil)
		-- Upstream's text font has the icons too.
		local all = faces(world).all({ [0xE800] = "ok" })
		for _, file in { "font.woff", "font_jp.woff" } do
			local main = all[`fonts/{file}`]
			assert.equal({ main.advance(0xE800, 18), main.advance(0xE801, 18) }, { 18, nil })
			assert.equal({ main.images(0xE800), main.images(65) }, { "icon-font/ok", nil })
			assert.near(main.advance(65, 20), 12, 1e-9)
		end
		assert.equal(all["fonts/monospace.woff"].advance(0xE800, 18), nil)
		assert.equal(all["fonts/monospace.woff"].images, nil)
	end,

	["the runes of upstream's font are letters that Roblox's fonts have"] = function()
		local world = host.new()
		local asked: { string } = {}
		world.services.TextService = textService(asked)
		local face = faces(world).text(roblox.Enum.Font.BuilderSansMedium)
		local Letters = world.load("roblox/client/render/Letters")
		-- sector.sector-serpulo-27.name and threat.unreasonable in upstream's global.properties: all of its texts that have any.
		local shown: { string } = {}
		for _, text in { "ᒆᐴᑫᑈᐴᐾᐶᒅᑜᒆ", "ᐰᐬᑀᐲᑚᑓᐭ" } do
			for _, code in utf8.codes(text) do
				assert.truthy(face.advance(code, 20) > 0)
				local rune = { font = { face = face, parameter = { borderWidth = 0, shadowOffsetY = 0 } }, code = code }
				local letter = Letters.new(rune).text.Text
				for _, of in utf8.codes(letter) do
					assert.truthy(of > 32 and of < 0x100, `{utf8.char(code)} is {letter}`)
				end
				-- Different runes are different letters.
				shown[code] = letter
			end
		end
		local seen: { [string]: boolean } = {}
		for _, letter in shown do
			assert.equal(seen[letter], nil, letter)
			seen[letter] = true
		end
		-- As wide as what is shown.
		for _, text in asked do
			for _, of in utf8.codes(text) do
				assert.truthy(of < 0x100, text)
			end
		end
	end,

	["the letters are as large and as far apart as the game wants them, whatever size of texts Roblox shows"] = function()
		local world = host.new()
		-- About what Roblox does: more for a larger choice, and less of it for larger texts.
		local more: { [string]: number } = { Medium = 0, Large = 4, Larger = 7, Largest = 10 }
		local gui = world.services.GuiService
		local function shown(size: number): number
			local added = more[gui.PreferredTextSize.Name]
			return size + added * (1 - size / 200)
		end
		local plainly = textService()
		world.services.TextService = {
			GetTextSize = function(_self: any, text: string, size: number, of: any, frame: any): any
				assert.equal(size, math.floor(size))
				return plainly:GetTextSize(text, shown(size), of, frame)
			end,
		}
		local TextSize = world.load("roblox/client/TextSize")
		local face = faces(world).text(roblox.Enum.Font.RobotoMono)
		assert.equal(TextSize.of(17.3), 17.3)
		assert.near(face.advance(65, 20), 12, 1e-9)

		local parent = roblox.Instance.new("Folder")
		local root, other = roblox.Instance.new("ScreenGui"), roblox.Instance.new("ScreenGui")
		root.Name, other.Name = "Rodustry", "Theirs"
		root.Parent, other.Parent = parent, parent
		local label, theirs = roblox.Instance.new("TextLabel"), roblox.Instance.new("TextLabel")
		label.TextSize, theirs.TextSize = 20, 20
		label.Parent, theirs.Parent = root, other
		-- A layer has a gui of its own.
		local layer, within = roblox.Instance.new("ScreenGui"), roblox.Instance.new("TextLabel")
		layer.Name, layer.Parent = "RodustryLayer", parent
		within.TextSize, within.Parent = 20, layer
		TextSize.follow(parent)
		for i, name in { "Large", "Larger", "Largest", "Medium" } do
			gui.PreferredTextSize = { Name = name }
			for _, size in { 11.5, 16, 17.3, 20, 48, 99 } do
				assert.near(shown(TextSize.of(size)), size, 0.05, name)
				assert.near(TextSize.shown(TextSize.of(size)), size, 1e-6, name)
			end
			-- Letters that no text had before too.
			assert.near(face.advance(65 + i, 20), 12, 1e-4)
			assert.near(faces(world).text(roblox.Enum.Font.Michroma).advance(65, 20), 12, 1e-4)
			assert.near(shown(label.TextSize), 20, 0.05, name)
			assert.near(shown(within.TextSize), 20, 0.05, name)
			assert.equal(theirs.TextSize, 20)
			assert.truthy(TextSize.of(1000) >= 100)
			assert.truthy(TextSize.of(1) >= 0)
		end
		assert.near(label.TextSize, 20, 1e-3)
	end,

	["every font file of upstream's has a face whose box is its font's"] = function()
		local world = host.new()
		world.services.TextService = textService()
		local all = faces(world).all({})
		for _, file in { "font.woff", "font_jp.woff", "tech.ttf", "monospace.woff", "logic.ttf", "icon.ttf" } do
			local face = all[`fonts/{file}`]
			for _, size in { 16, 18, 30, 48 } do
				local parameter = {
					size = size,
					characters = "\0",
					borderWidth = 0,
					shadowOffsetY = 0,
					spaceX = 0,
					fallback = {},
				}
				local data = HostFonts.new(file, face, parameter):getData()
				assert.equal(data.boxHeight, face.boxHeight(size), `{file} {size}`)
			end
		end
	end,

	["a scene's text shows in its place, cut where its pane is"] = function()
		-- A character is 6 wide and 13 high: a whole, four pixels of b, and c outside of the pane.
		inPane(false, { "a 20 24 6 13", "cut b 26 24 4 13", "rbxassetid://7 134 18 32 64" })
	end,

	["a scene's text that is one sprite is cut where its pane is"] = function()
		inPane(true, { "cut ab c 20 24 10 13", "rbxassetid://7 134 18 32 64" })
	end,

	["a text is one sprite where the host sets it as wide as the game does, and as few as it can be elsewhere"] = function()
		written({}, function(say)
			assert.equal(say("ab c"), { "ab c 0 24" })
			-- No sprite is as wide as the spaces around a text, and a single letter is as it was.
			assert.equal(say(" a b "), { "a b 6 18" })
			assert.equal(say("a"), { "a 0 6" })
			-- A and V stand closer together than each is wide, by more than anybody would overlook.
			assert.equal(say("abAVcd"), { "abA 0 18", "Vcd 18 18" })
			-- As wide as it should be as a whole, but the letter in the middle isn't where it should be.
			assert.equal(say("AVT"), { "A 0 6", "V 6 6", "T 12 6" })
			-- At a space, if there is one.
			assert.equal(say("ab AV cdefg"), { "ab 0 12", "A 18 6", "V 24 6", "cdefg 36 30" })
			-- A mark stands on the letter before it.
			local mark = utf8.char(0x301)
			assert.equal(say(`ae{mark}bc`), { "ae 0 12", `{mark} 12 6`, "bc 18 12" })
		end)
		-- What has a border is wider than its letters are.
		written({ borderWidth = 1, borderColor = Color.black }, function(say)
			assert.equal(#say("abc"), 3)
		end)
		-- The game rounds how wide each letter is, here from 5.6 pixels to 6 (an i is half as wide). A word that is off by that alone isn't cut in two.
		written({ wide = 5.6 / 6 }, function(say)
			assert.equal(say("following"), { "following 0 51" })
			assert.equal(say("the following"), { "the 0 18", "following 24 51" })
			assert.equal(say("follAVing"), { "follA 0 30", "Ving 30 21" })
		end)
		written({ off = true }, function(say)
			assert.equal(say("ab c"), { "a 0 6", "b 6 6", "c 18 6" })
		end)
	end,

	["a text that changes keeps its sprite, and a clock makes no more of them"] = function()
		written({}, function(say, objects)
			say("0:00")
			for second = 1, 50 do
				local text = string.format("0:%02d", second)
				assert.equal(say(text), { `{text} 0 24` })
			end
			assert.truthy(objects() <= 3, `{objects()} objects`)
			-- One that comes back, and two of the same at once.
			assert.equal(say("0:07\n0:07"), { "0:07 0 24", "0:07 0 24" })
			assert.equal(say("0:07"), { "0:07 0 24" })
			assert.equal(say(""), {})
		end)
	end,

	["a character that only moves is told nothing but its place"] = function()
		local backend, _, gui = setup()
		local shaded = font({ shadowOffsetY = 1, shadowColor = Color.black }, function(code: number): string?
			return if code == 0xE800 then "icon-font/ok" else nil
		end)
		for i, code in { 65, 0xE800 } do
			local sprite = backend:create(glyph(code, shaded))
			backend:setSize(sprite, 10, 15)
			put(backend, sprite, 14, 25, 3)
			local outer = gui:GetChildren()[i]
			local inner = outer:GetChildren()[1]
			-- Whoever tells it again would take these away.
			local mark, place = roblox.Vector2.new(7, 7), inner.Position
			inner.Position = roblox.UDim2.fromOffset(9, 9)
			if code == 65 then
				inner.TextSize = 99
			else
				outer.ImageRectOffset, inner.ImageRectSize = mark, mark
			end
			local before = box(outer)
			put(backend, sprite, 14, 45, 3)
			assert.truthy(box(outer) ~= before)
			assert.equal(inner.Position, roblox.UDim2.fromOffset(9, 9))
			if code == 65 then
				assert.equal(inner.TextSize, 99)
			else
				assert.equal({ outer.ImageRectOffset, inner.ImageRectSize }, { mark, mark })
			end
			-- Another size is news.
			backend:setSize(sprite, 20, 30)
			backend:setCut(sprite, 0, 0.1, 0, 0)
			backend:setCut(sprite, 0, 0, 0, 0)
			backend:finish()
			assert.equal(inner.Position, roblox.UDim2.fromOffset(0, place.Y.Offset * 2))
			if code == 65 then
				assert.truthy(inner.TextSize < 99)
			else
				assert.truthy(outer.ImageRectOffset ~= mark and inner.ImageRectSize ~= mark)
			end
		end
	end,

	["a shape of several triangles has no gaps, and shows no more than itself"] = function()
		scenes.hosted(function()
			local _, made = setup()
			local world, screen = made.world, scenes.screen
			screen.width, screen.height = 200, 100
			Core.atlas = TextureAtlas.blankAtlas()
			local shown = world.load("roblox/client/Screen").new(made.assets, made.parent)

			-- What says whether an object covers a point of the screen, down from its top.
			local function covering(object: any): (x: number, y: number) -> boolean
				local position, size, turn = object.Position, object.Size, math.rad(object.Rotation)
				local w, h = size.X.Offset, size.Y.Offset
				local middleX, middleY = position.X.Offset + w / 2, 100 + position.Y.Offset + h / 2
				local cos, sin = math.cos(turn), math.sin(turn)
				local whole = object.ClassName == "Frame"
				local up = not whole and object.ImageRectSize.Y < 0
				return function(x: number, y: number): boolean
					local dx, dy = x - middleX, y - middleY
					local across, down = (dx * cos + dy * sin) / w + 0.5, (dy * cos - dx * sin) / h + 0.5
					if across < 0 or across > 1 or down < 0 or down > 1 then
						return false
					end
					return whole or (if up then across >= down else across + down >= 1)
				end
			end

			-- The bars beside a player's health lean by as much as they are high (HudFragment's SideBar), and one that is long
			-- and thin has a rectangle and two ends. The other half are the loading screen's stripes (WarningBar) as it fades:
			-- there a gap is a point that has less than half of what it should.
			local gaps, over, faded = 0, 0, 0
			for n = 0, 79 do
				local alpha = if n < 40 then 1 else (n - 39) / 41
				local x, y = 20 + n * 0.13, 20 + n * 0.21
				local thick, lean, high = 10 + n % 7, (n % 5) * 8 - 16, 14 + n
				if alpha < 1 then
					thick, lean, high = 40, 40, 24
				end
				local corners = { x, y, x + thick, y, x + thick + lean, y + high, x + lean, y + high }
				shown:frame(function()
					Draw.color(1, 0, 0, alpha)
					Fill.quad(table.unpack(corners))
				end)
				local objects = {}
				for _, object in shown.backend.gui:GetDescendants() do
					if object.Visible and object.Name ~= "Layer" then
						table.insert(objects, { covering(object), object })
					end
				end
				assert.truthy(#objects > 0)
				local steep = math.sqrt(1 + (lean / high) ^ 2)
				for py = 95.5 - math.floor(y + high), 104.5 - math.floor(y) do
					for px = math.floor(x + math.min(lean, 0)) - 4.5, x + thick + math.max(lean, 0) + 5 do
						-- How far within the shape's sides it is.
						local up = 100 - py - y
						local left = px - x - lean * up / high
						local within = math.min(up, high - up, left / steep, (thick - left) / steep)
						if math.abs(within) < 1.5 then
							continue
						end
						local clear = 1
						for _, object in objects do
							if object[1](px, py) then
								local o = object[2]
								clear *= if o.ClassName == "Frame"
									then o.BackgroundTransparency
									else o.ImageTransparency
							end
						end
						if within > 0 and 1 - clear < alpha / 2 then
							if alpha < 1 then
								faded += 1
							else
								gaps += 1
							end
						elseif within < 0 and clear < 1 then
							over += 1
						end
					end
				end
			end
			assert.equal(`{gaps} gaps, {over} over`, "0 gaps, 0 over")
			-- Six points in a stripe at most. Without what covers them there are 45.
			assert.truthy(faded <= 240, `{faded} gaps in 40 stripes that fade`)
		end)
	end,
}

return keep({ Core }, tests)
