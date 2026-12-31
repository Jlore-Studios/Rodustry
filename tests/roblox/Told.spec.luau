--!strict
-- Rodustry: original file (GPL-3.0).
-- What Roblox is told of a sprite's color and of its part of an image: only what is another than before. Every property that is set costs
-- it time, so a text that fades isn't told its color in each picture, nor one that flashes how clear it is.
local Assets = require("../../roblox/client/render/Assets")
local assert = require("../assert")
local host = require("./host")
local roblox: any = require("@lune/roblox")
local standins = require("../../tools/frame/standins") :: any

local CLASSES = {
	"Part",
	"Decal",
	"SurfaceGui",
	"ScreenGui",
	"ImageLabel",
	"TextLabel",
	"Frame",
	"UIStroke",
	"UICorner",
	"UIListLayout",
}

-- A backend whose objects count what they are told.
local function setup(name: string): any
	local world = host.new()
	world.workspace.BulkMoveTo = function() end
	world.services.AssetService = {}
	for _, class in CLASSES do
		world.makers[class] = function(): any
			return standins.Instance.new(class)
		end
	end
	local assets = Assets.new()
	assets:add({
		page = { image = "rbxassetid://page", width = 32, height = 16, left = 64, top = 128 },
		other = { image = "rbxassetid://page", width = 32, height = 16, left = 96, top = 128 },
		whole = { image = "rbxassetid://whole", width = 32, height = 32 },
	} :: any)
	return world.load(`roblox/client/render/{name}`).new(assets, roblox.Instance.new("Folder"))
end

local function look(kind: string, image: string?): any
	return { kind = kind, image = image, u = 0, v = 0, u2 = 1, v2 = 1 }
end

-- A character with a shadow and a border. image: it is an icon, which is that.
local function glyph(border: number, shadow: number, image: string?): any
	local what = look("glyph")
	what.code = 65
	what.font = {
		face = {
			font = roblox.Enum.Font.RobotoMono,
			line = 1.2,
			boxHeight = function(size: number): number
				return size * 1.6
			end,
			images = function(): string?
				return image
			end,
		},
		parameter = {
			size = 10,
			borderWidth = border,
			borderColor = { r = 0, g = 0, b = 1, a = 1 },
			shadowOffsetY = shadow,
			shadowColor = { r = 1, g = 0, b = 0, a = 0.5 },
		},
	}
	return what
end

-- What was told while something was done: "Decal.Color3 1, Part.Size 1".
local function told(does: () -> ()): string
	table.clear(standins.told)
	does()
	local all = {}
	for name, count in standins.told do
		table.insert(all, `{name} {count}`)
	end
	table.sort(all)
	return table.concat(all, ", ")
end

-- What a sprite is told when it is as before, when it fades, and when it is another color.
local function colors(backend: any, what: any, fades: string, flashes: string)
	local sprite = backend:create(what)
	backend:setColor(sprite, 1, 0.5, 0, 1)
	local function to(red: number, green: number, blue: number, alpha: number): string
		return told(function()
			backend:setColor(sprite, red, green, blue, alpha)
		end)
	end
	assert.equal(to(1, 0.5, 0, 1), "", "as before")
	assert.equal(to(1, 0.5, 0, 0.5), fades, "it fades")
	assert.equal(to(0, 0.5, 0, 0.5), flashes, "another color")
	assert.equal(to(0, 0.5, 0, 0.5), "", "as before")
end

return {
	["a sprite of the interface is told what is another of its color"] = function()
		local backend = setup("ScreenBackend")
		colors(backend, look("rect"), "Frame.BackgroundTransparency 1", "Frame.BackgroundColor3 1")
		colors(backend, look("image", "whole"), "ImageLabel.ImageTransparency 1", "ImageLabel.ImageColor3 1")
		colors(backend, look("image", "none"), "Frame.BackgroundTransparency 1", "")
		colors(backend, glyph(0, 0), "TextLabel.TextTransparency 1", "TextLabel.TextColor3 1")
		colors(
			backend,
			glyph(1, 2),
			"TextLabel.TextTransparency 2, UIStroke.Transparency 1",
			"TextLabel.TextColor3 2, UIStroke.Color 1"
		)
	end,

	["so is one of the world"] = function()
		local backend = setup("PartBackend")
		colors(backend, look("rect"), "Part.Transparency 1", "Part.Color 1")
		colors(backend, look("image", "page"), "Decal.Transparency 1", "Decal.Color3 1")
		colors(backend, look("image", "none"), "Part.Transparency 1", "")
		colors(backend, glyph(0, 0), "TextLabel.TextTransparency 1", "TextLabel.TextColor3 1")
		colors(backend, glyph(0, 0, "whole"), "ImageLabel.ImageTransparency 1", "ImageLabel.ImageColor3 1")
	end,

	["one that took the part of an image that is missing has its own color"] = function()
		local backend = setup("PartBackend")
		local sprite = backend:create(look("image", "none"))
		backend:setColor(sprite, 1, 0.5, 0, 1)
		backend:spare(sprite)
		local next = backend:create(look("rect"))
		assert.equal(next, sprite)
		backend:setColor(next, 1, 0.5, 0, 1)
		assert.equal(next.part.Color, roblox.Color3.new(1, 0.5, 0))
	end,

	["a sheet's sprite is told its cell only if it is another"] = function()
		local backend = setup("PartBackend")
		local what = look("image")
		what.object, what.cells = { Size = roblox.Vector2.new(64, 32), content = "sheet" }, true
		local sprite = backend:create(what)
		backend:setPart(sprite, 0, 0, 0.25, 0.5)
		local function to(u: number, v: number, u2: number, v2: number): string
			return told(function()
				backend:setPart(sprite, u, v, u2, v2)
			end)
		end
		assert.equal(to(0, 0, 0.25, 0.5), "", "the same")
		assert.equal(to(0.25, 0.5, 0.5, 1), "Decal.UVOffset 1", "another of its size")
		assert.equal(to(0.25, 0.5, 0.75, 1), "Decal.UVScale 1", "a wider one")
	end,

	["a label of a group is told what is another of its look and its color"] = function()
		local backend = setup("PartBackend")
		local group = backend:createGroup()
		backend:sizeGroup(group, 10, 10, 1)
		local function to(image: string?, color: number, alpha: number): string
			return told(function()
				backend:setInGroup(
					group,
					1,
					look(if image == nil then "rect" else "image", image),
					0,
					0,
					0,
					5,
					5,
					false,
					false
				)
				backend:colorInGroup(group, 1, color, alpha)
			end)
		end
		to("page", 0xffffff, 1)
		assert.equal(to("page", 0xffffff, 1), "")
		-- Another picture of the same page, as large.
		assert.equal(to("other", 0xffffff, 1), "ImageLabel.ImageRectOffset 1")
		assert.equal(to("other", 0xffffff, 0.5), "ImageLabel.ImageTransparency 1")
		assert.equal(to("other", 0x0000ff, 0.5), "ImageLabel.ImageColor3 1")
		-- One color: its background has it, and its image isn't seen.
		assert.equal(
			to(nil, 0x0000ff, 0.5),
			"ImageLabel.BackgroundColor3 1, ImageLabel.BackgroundTransparency 1, ImageLabel.ImageTransparency 1"
		)
		-- And back: the image was told that it is clear.
		assert.equal(
			to("other", 0x0000ff, 0.5),
			"ImageLabel.BackgroundTransparency 1, ImageLabel.ImageColor3 1, ImageLabel.ImageTransparency 1"
		)
		assert.equal(group.members[1].label.ImageTransparency, 0.5)
		assert.equal(group.members[1].label.BackgroundTransparency, 1)
	end,
}
