--!strict
-- Rodustry: original file (GPL-3.0).
-- PartBackend's groups (Groups.luau): a label on a group's part lies where a part of its own would, and shows the same.
local Assets = require("../../roblox/client/render/Assets")
local Rand = require("../../src/core/arc/math/Rand")
local assert = require("../assert")
local host = require("./host")
local roblox: any = require("@lune/roblox")

local function setup(): (any, any)
	local world = host.new()
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	local assets = Assets.new()
	assets:add({
		page = { image = "rbxassetid://page", width = 32, height = 16, left = 64, top = 128 },
		whole = { image = "rbxassetid://whole", width = 32, height = 32 },
	} :: any)
	local folder = roblox.Instance.new("Folder")
	return world.load("roblox/client/render/PartBackend").new(assets, folder), folder
end

type Seen = { x: number, y: number, rightX: number, rightY: number, width: number, height: number, what: string }

-- How large the images are, in pixels, of which a Decal says its part in images and a label in pixels.
local SIDES: { [string]: number } = { ["rbxassetid://page"] = 1024, ["rbxassetid://whole"] = 32 }

-- An image's part that shows, by its left top corner and its size in pixels. One that is mirrored runs backwards.
local function shows(image: string, x: number, y: number, width: number, height: number): string
	return string.format("%s %.2f %.2f %.2f %.2f", image, x + 0, y + 0, width, height)
end

local function what(object: any): string
	if object.ClassName == "Decal" then
		local offset, scale, side = object.UVOffset, object.UVScale, SIDES[object.Texture]
		local part = shows(object.Texture, offset.X * side, offset.Y * side, scale.X * side, scale.Y * side)
		return `{part} {object.Color3} {math.round(object.Transparency * 100)}`
	elseif object.ImageTransparency == 1 then
		return `plain {object.BackgroundColor3} {math.round(object.BackgroundTransparency * 100)}`
	end
	local offset, size = object.ImageRectOffset, object.ImageRectSize
	local part = shows(object.Image, offset.X, offset.Y, size.X, size.Y)
	return `{part} {object.ImageColor3} {math.round(object.ImageTransparency * 100)}`
end

-- A sprite with a part of its own.
local function alone(part: any): Seen
	local at = part.CFrame
	local label = part:FindFirstChildWhichIsA("ImageLabel", true)
	local decal = part:FindFirstChildOfClass("Decal")
	local right = if label ~= nil then at.LookVector elseif decal ~= nil then -at.RightVector else at.RightVector
	local wide, high = part.Size.X, part.Size.Z
	if label ~= nil then
		wide, high = high, wide
	end
	return {
		x = at.X,
		y = -at.Z,
		rightX = right.X,
		rightY = -right.Z,
		width = wide,
		height = high,
		what = if label ~= nil
			then what(label)
			elseif decal ~= nil then what(decal)
			else `plain {part.Color} {math.round(part.Transparency * 100)}`,
	}
end

-- A label on a group's: the gui's left top is at the part's -X +Z corner, its width runs to -Z and its height to +X (TopFace).
local function within(part: any, label: any): Seen
	local at, size = part.CFrame, part.Size
	local position, scale = label.Position, label.Size
	assert.equal({ label.AnchorPoint.X, label.AnchorPoint.Y }, { 0.5, 0.5 })
	local place = at * roblox.CFrame.new((position.Y.Scale - 0.5) * size.X, 0, (0.5 - position.X.Scale) * size.Z)
	-- Clockwise as it is seen.
	local angle = math.rad(label.Rotation)
	local right = at.LookVector * math.cos(angle) + at.RightVector * math.sin(angle)
	return {
		x = place.X,
		y = -place.Z,
		rightX = right.X,
		rightY = -right.Z,
		width = scale.X.Scale * size.Z,
		height = scale.Y.Scale * size.X,
		what = what(label),
	}
end

local function labels(part: any): { any }
	local gui = part:FindFirstChildOfClass("SurfaceGui")
	local out = {}
	for _, label in gui:GetChildren() do
		if label.Visible then
			table.insert(out, label)
		end
	end
	table.sort(out, function(a, b): boolean
		return a.ZIndex < b.ZIndex
	end)
	return out
end

local LOOKS: { any } = {
	{ kind = "image", image = "page", u = 0, v = 0, u2 = 1, v2 = 1 },
	{ kind = "image", image = "page", u = 0.25, v = 0, u2 = 0.75, v2 = 0.5 },
	{ kind = "image", image = "whole", u = 0, v = 0, u2 = 0.5, v2 = 1 },
	{ kind = "rect", u = 0, v = 0, u2 = 1, v2 = 1 },
	{ kind = "image", image = "none", u = 0, v = 0, u2 = 1, v2 = 1 },
}

return {
	["what is in a group lies and looks as it would by itself"] = function()
		local rand: any = Rand.new(3)
		local groups = setup()
		local group = groups:createGroup()
		for turn = 1, 40 do
			local count = rand:randomInt(1, 7)
			local singles = setup()
			local x, y, rotation = rand:range(100), rand:range(100), rand:random(360)
			local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
			groups:sizeGroup(group, 40, 30, count)
			local sprites, places = {}, {}
			for n = 1, count do
				local look = LOOKS[rand:randomInt(1, #LOOKS)]
				local dx, dy, own = rand:range(10), rand:range(8), rand:random(360)
				local width, height = 1 + rand:random(9), 1 + rand:random(9)
				local flipX, flipY = rand:chance(0.5), rand:chance(0.5)
				if look.kind == "rect" or look.image == "none" then
					flipX, flipY = false, false
				end
				local color, alpha = rand:randomInt(0xffffff), rand:random(1)
				groups:setInGroup(group, n, look, dx, dy, own, width, height, flipX, flipY)
				groups:colorInGroup(group, n, color, alpha)
				local sprite = singles:create(look)
				singles:setSize(sprite, width, height)
				if flipX or flipY then
					singles:setFlip(sprite, flipX, flipY)
				end
				singles:setColor(sprite, color % 256 / 255, color // 256 % 256 / 255, color // 65536 / 255, alpha)
				sprites[n] = sprite
				table.insert(places, x + cos * dx - sin * dy)
				table.insert(places, y + sin * dx + cos * dy)
				table.insert(places, n)
				table.insert(places, own + rotation)
			end
			singles:move(sprites, places, count)
			groups:move({ group }, { x, y, 2, rotation }, 1)
			local all = labels(group.part)
			assert.equal(#all, count)
			for n, label in all do
				local a, b = alone(sprites[n].part), within(group.part, label)
				assert.equal(b.what, a.what, `turn {turn}`)
				for _, field in { "x", "y", "rightX", "rightY", "width", "height" } do
					local had, has = (a :: any)[field], (b :: any)[field]
					assert.truthy(math.abs(had - has) < 2e-3, `turn {turn}, {field}: {has}, not {had}`)
				end
			end
		end
	end,

	["a group that is done with is switched off, and is the next one"] = function()
		local backend, folder = setup()
		local group = backend:createGroup()
		backend:sizeGroup(group, 10, 10, 2)
		for n = 1, 2 do
			backend:setInGroup(group, n, LOOKS[n], 0, 0, 0, 5, 5, false, false)
			backend:colorInGroup(group, n, 0xffffff, 1)
		end
		backend:move({ group }, { 5, 5, 1, 0 }, 1)
		backend:dropGroup(group)
		assert.equal(group.gui.Enabled, false)
		local next = backend:createGroup()
		assert.equal(next, group)
		assert.equal(group.gui.Enabled, true)
		backend:sizeGroup(group, 20, 10, 1)
		backend:setInGroup(group, 1, LOOKS[2], 0, 0, 0, 5, 5, false, false)
		backend:colorInGroup(group, 1, 0x0000ff, 0.5)
		assert.equal(#labels(group.part), 1)
		assert.equal(labels(group.part)[1].Size.X.Scale, 0.25)
		assert.equal(#folder:FindFirstChild("Sprites"):GetChildren(), 1)
		-- The world is gone.
		backend:dropGroup(group)
		backend:clear()
		assert.equal(#folder:FindFirstChild("Sprites"):GetChildren(), 0)
	end,
}
