--!strict
-- Rodustry: original file (GPL-3.0).
-- The things (items.luau) that a ScreenGui of the client shows, by Roblox's own rules:
--   - What is in an object lies over it, by ZIndex among those beside it. Which of two with the same one is in front, only Roblox knows: here it
--     is the one that is older, so that it is seen when it matters.
--   - An object turns around its middle, with all that is in it. ClipsDescendants cuts nothing that is turned, or in something turned.
--   - Roblox's letters are others than the game's, so a letter is a pattern of its own in the box of its line, as in listed.luau. Its shadow and
--     its border aren't there, nor an icon's: they are checked by Letters' own specs. A label with several has each where Roblox sets it, one after
--     the other, in the middle of the label.
--
--   gui.items(screenGui, width, height, find)     find gives an ImageLabel's pixels, a letter's, and how wide Roblox sets a label's text
local items = require("./items")
local paint = require("./paint")

local gui = {}

export type Find = {
	image: (object: any) -> paint.Pixels?,
	letter: (text: string) -> paint.Pixels?,
	wide: (label: any, text: string) -> number,
}

-- Lune has no value for a property that wasn't set.
local function read(object: any, name: string, otherwise: any): any
	local ok, value = pcall(function(): any
		return object[name]
	end)
	return if ok and value ~= nil then value else otherwise
end

type Box = { left: number, top: number, wide: number, high: number, turn: number }

local function thing(object: any, box: Box, clip: { number }?, find: Find): items.Item?
	local class = object.ClassName
	local angle = math.rad(box.turn)
	local cos, sin = math.cos(angle), math.sin(angle)
	if box.turn == 0 then
		cos, sin = 1, 0
	end
	local wide, high = box.wide, box.high
	local middleX, middleY = box.left + wide / 2, box.top + high / 2
	local item: items.Item = {
		name = class,
		pixels = nil,
		x = 0,
		y = 0,
		sx = 0,
		sy = 0,
		tx = 0,
		ty = 0,
		half = false,
		u = 0,
		v = 0,
		us = 0,
		vs = 0,
		ut = 0,
		vt = 0,
		repeats = false,
		r = 1,
		g = 1,
		b = 1,
		a = 1,
		shades = nil,
		mix = nil,
		adds = false,
		clip = if box.turn == 0 then clip else nil,
	}
	local color
	if class == "TextLabel" then
		color = read(object, "TextColor3", nil)
		item.a = 1 - read(object, "TextTransparency", 0)
		item.name = `"{object.Text}" {math.round(read(object, "TextSize", 0) * 10) / 10}`
		item.pixels = find.letter(object.Text)
	elseif class == "ImageLabel" then
		color = read(object, "ImageColor3", nil)
		item.a = 1 - read(object, "ImageTransparency", 0)
		item.pixels = find.image(object)
		local pixels = item.pixels
		if pixels == nil then
			-- One without an image is a color, if anything.
			color = read(object, "BackgroundColor3", nil)
			item.a = 1 - read(object, "BackgroundTransparency", 0)
			item.name = "an image that isn't there"
		else
			local offset, size = read(object, "ImageRectOffset", nil), read(object, "ImageRectSize", nil)
			local u, v, spanU, spanV = 0, 0, pixels.width, pixels.height
			if size ~= nil and (size.X ~= 0 or size.Y ~= 0) then
				u, v, spanU, spanV = offset.X, offset.Y, size.X, size.Y
			end
			local mode = read(object, "ScaleType", nil)
			mode = if mode == nil then "Stretch" else mode.Name
			if mode == "Tile" then
				local tile = object.TileSize
				spanU *= wide / (tile.X.Scale * wide + tile.X.Offset)
				spanV *= high / (tile.Y.Scale * high + tile.Y.Offset)
				item.repeats = true
			elseif mode == "Fit" and wide > 0 and high > 0 then
				local scale = math.min(wide / math.abs(spanU), high / math.abs(spanV))
				wide, high = math.abs(spanU) * scale, math.abs(spanV) * scale
			else
				-- One that is sliced is put in its place by slices.
				assert(mode == "Stretch" or mode == "Slice", `gui: ScaleType.{mode}`)
			end
			item.u, item.v, item.us, item.vt = u, v, spanU, spanV
		end
	elseif class == "Frame" then
		color = read(object, "BackgroundColor3", nil)
		item.a = 1 - read(object, "BackgroundTransparency", 0)
	else
		error(`gui: a {class}`)
	end
	if item.a <= 0.001 or wide <= 0 or high <= 0 then
		return nil
	end
	if color ~= nil then
		item.r, item.g, item.b = color.R, color.G, color.B
	end
	local gradient = if class == "Frame" then object:FindFirstChildOfClass("UIGradient") else nil
	if gradient ~= nil then
		-- From the left edge to the right one.
		local colors, clears = gradient.Color.Keypoints, gradient.Transparency.Keypoints
		assert(#colors == 2 and #clears == 2 and gradient.Rotation == 0, "gui: a gradient of another kind")
		local from, to = colors[1].Value, colors[2].Value
		item.r, item.g, item.b, item.a = item.r * from.R, item.g * from.G, item.b * from.B, 1 - clears[1].Value
		item.shades = { to.R - from.R, to.G - from.G, to.B - from.B, clears[1].Value - clears[2].Value, 0, 0, 0, 0 }
	end
	if class == "TextLabel" and item.pixels ~= nil then
		item.us, item.vt = (item.pixels :: paint.Pixels).width, (item.pixels :: paint.Pixels).height
	end
	item.sx, item.sy, item.tx, item.ty = wide * cos, wide * sin, -high * sin, high * cos
	item.x, item.y = middleX - (item.sx + item.tx) / 2, middleY - (item.sy + item.ty) / 2
	return item
end

-- An image that is sliced is nine: its corners are as large as SliceScale says, or smaller where they wouldn't fit, and what is between them is stretched.
local function slices(out: { items.Item }, object: any, whole: items.Item, box: Box)
	assert(box.turn == 0, "gui: a turned slice")
	local center, scale = object.SliceCenter, read(object, "SliceScale", 1)
	local left, top = center.Min.X, center.Min.Y
	local right, bottom = whole.us - center.Max.X, whole.vt - center.Max.Y
	scale = math.min(scale, box.wide / (left + right), box.high / (top + bottom))
	local xs = { 0, left * scale, box.wide - right * scale, box.wide }
	local ys = { 0, top * scale, box.high - bottom * scale, box.high }
	local us, vs = { 0, left, center.Max.X, whole.us }, { 0, top, center.Max.Y, whole.vt }
	for row = 1, 3 do
		for column = 1, 3 do
			local item = table.clone(whole)
			item.x, item.y = whole.x + xs[column], whole.y + ys[row]
			item.sx, item.ty = xs[column + 1] - xs[column], ys[row + 1] - ys[row]
			item.u, item.v = whole.u + us[column], whole.v + vs[row]
			item.us, item.vt = us[column + 1] - us[column], vs[row + 1] - vs[row]
			if item.sx > 0 and item.ty > 0 then
				table.insert(out, item)
			end
		end
	end
end

-- A label with several letters is as many things, and a space is none. Each is in the middle of a box of whole pixels, as one that has a label to itself is,
-- and the box is on a whole pixel, as listed.luau has all that isn't turned: between two of them a pattern would be another one. exact says where it was.
local function letters(out: { items.Item }, object: any, whole: items.Item, box: Box, find: Find)
	assert(box.turn == 0, "gui: a turned text")
	local text: string = object.Text
	local left = whole.x + (box.wide - find.wide(object, text)) / 2
	for first, code in utf8.codes(text) do
		local letter = utf8.char(code)
		local pixels = find.letter(letter)
		if pixels ~= nil then
			local item = table.clone(whole)
			local from, to =
				find.wide(object, string.sub(text, 1, first - 1)),
				find.wide(object, string.sub(text, 1, first + #letter - 1))
			item.name = `"{letter}" of {whole.name}`
			item.sx = math.ceil(to - from - 1e-6)
			item.exact = left + (from + to - item.sx) / 2
			item.x = math.round(item.exact :: number)
			item.pixels, item.us, item.vt = pixels, pixels.width, pixels.height
			table.insert(out, item)
		end
	end
end

local function has(object: any, class: string): any
	return object:FindFirstChildOfClass(class)
end

local function walk(out: { items.Item }, object: any, box: Box, clip: { number }?, find: Find)
	local children = {}
	for i, child in object:GetChildren() do
		if child:IsA("GuiObject") and read(child, "Visible", true) then
			table.insert(children, { child = child, level = read(child, "ZIndex", 1), at = i })
		end
	end
	table.sort(children, function(a, b)
		return if a.level ~= b.level then a.level < b.level else a.at > b.at
	end)
	local cos, sin = math.cos(math.rad(box.turn)), math.sin(math.rad(box.turn))
	for _, one in children do
		local child: any = one.child
		local position, size = read(child, "Position", nil), child.Size
		local x, y = box.left, box.top
		if position ~= nil then
			x += position.X.Scale * box.wide + position.X.Offset
			y += position.Y.Scale * box.high + position.Y.Offset
		end
		local w, h = size.X.Scale * box.wide + size.X.Offset, size.Y.Scale * box.high + size.Y.Offset
		if box.turn ~= 0 then
			local dx, dy = x + w / 2 - box.left - box.wide / 2, y + h / 2 - box.top - box.high / 2
			x = box.left + box.wide / 2 + dx * cos - dy * sin - w / 2
			y = box.top + box.high / 2 + dx * sin + dy * cos - h / 2
		end
		local own: Box = { left = x, top = y, wide = w, high = h, turn = box.turn + read(child, "Rotation", 0) }
		if child.ClassName == "ViewportFrame" then
			-- The planets: tools/sight/globe has them.
			continue
		end
		-- A shadow holds what it is the shadow of, and an icon's border lies around it.
		local shadow = child.ClassName ~= "Frame" and has(child, child.ClassName) ~= nil
		local rim = child.ClassName == "Frame"
			and child.Name ~= "Layer"
			and #child:GetChildren() == 9
			and has(child, "ImageLabel") ~= nil
		if not shadow and not rim then
			local item = thing(child, own, clip, find)
			local mode = if item ~= nil and child.ClassName == "ImageLabel" then read(child, "ScaleType", nil) else nil
			if item ~= nil and mode ~= nil and mode.Name == "Slice" and item.pixels ~= nil then
				slices(out, child, item, own)
			elseif item ~= nil and child.ClassName == "TextLabel" and utf8.len(child.Text) ~= 1 then
				letters(out, child, item, own, find)
			elseif item ~= nil then
				table.insert(out, item)
			end
		end
		local inside = clip
		if read(child, "ClipsDescendants", false) and own.turn == 0 then
			inside = { x, y, x + w, y + h }
			if clip ~= nil then
				inside =
					{ math.max(x, clip[1]), math.max(y, clip[2]), math.min(x + w, clip[3]), math.min(y + h, clip[4]) }
			end
		end
		if rim then
			for _, icon in child:GetChildren() do
				if read(icon, "ZIndex", 1) == 2 then
					local item = thing(icon, own, inside, find)
					if item ~= nil then
						table.insert(out, item)
					end
				end
			end
		else
			walk(out, child, own, inside, find)
		end
	end
end

function gui.items(screen: any, width: number, height: number, find: Find): { items.Item }
	local out: { items.Item } = {}
	walk(out, screen, { left = 0, top = 0, wide = width, high = height, turn = 0 }, nil, find)
	return out
end

return gui
