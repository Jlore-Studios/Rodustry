--!strict
-- Rodustry: original file (GPL-3.0).
-- What stands on a player's screen as pixels: the frames, images and viewports of a gui, as Roblox shows them.
--
--   glass.draw(target, gui, find)      over what a target (space.luau) has already
--
-- find gives what there is of an image: { width, height, data } of an EditableImage, or nil for a sprite, which shows space.pattern in place
-- of its picture. A viewport shows its MeshParts, unlit, by the colors of their corners: what is nearer over what is farther, and then the clear ones, whose mesh
-- may have clear colors too, from the part whose middle is farthest to the nearest.
local space = require("./space")

local glass = {}

export type Pixels = { width: number, height: number, data: buffer }
export type Find = {
	-- The pixels of an ImageLabel's image, or nil.
	image: (object: any) -> Pixels?,
	-- An EditableMesh that a part was made of (tests/roblox/meshes.luau).
	mesh: (part: any) -> any,
}

local readu8 = buffer.readu8
local clamp, floor, ceil, min, max = math.clamp, math.floor, math.ceil, math.min, math.max
-- What is nearer to a viewport's camera isn't seen.
local NEAR = 0.05

-- Lune has no value for a property that wasn't set.
local function read(object: any, name: string, otherwise: any): any
	local ok, value = pcall(function(): any
		return object[name]
	end)
	return if ok and value ~= nil then value else otherwise
end

-- An image's pixel at a place, from 0 to 1, between the four around it, as much of each color as it is seen.
local function sample(pixels: Pixels, across: number, down: number): (number, number, number, number)
	local wide, high, data = pixels.width, pixels.height, pixels.data
	local x, y = across * wide - 0.5, down * high - 0.5
	local x0, y0 = floor(x), floor(y)
	local r, g, b, a = 0, 0, 0, 0
	for row = 0, 1 do
		for column = 0, 1 do
			local at = (clamp(y0 + row, 0, high - 1) * wide + clamp(x0 + column, 0, wide - 1)) * 4
			local much = (if row == 0 then 1 - (y - y0) else y - y0)
				* (if column == 0 then 1 - (x - x0) else x - x0)
				* readu8(data, at + 3)
				/ 255
			r += readu8(data, at) * much
			g += readu8(data, at + 1) * much
			b += readu8(data, at + 2) * much
			a += much
		end
	end
	if a <= 0 then
		return 0, 0, 0, 0
	end
	return r / a / 255, g / a / 255, b / a / 255, a
end

local function viewport(
	target: space.Target,
	object: any,
	find: Find,
	left: number,
	top: number,
	wide: number,
	high: number
)
	assert(
		left == 0 and top == 0 and wide == target.width and high == target.height,
		"a viewport as large as the screen"
	)
	space.clearDepth(target)
	local camera = object:FindFirstChildOfClass("Camera")
	local tall = 1 / math.tan(math.rad(camera.FieldOfView) / 2)
	local across = tall * high / wide
	local solid, clear = {}, {}
	-- Each is in a model of its own (roblox/client/render/Scene).
	for _, part in object:GetDescendants() do
		if part.ClassName == "MeshPart" then
			local transparency = read(part, "Transparency", 0)
			if transparency < 1 then
				table.insert(if transparency > 0 then clear else solid, part)
			end
		end
	end
	local eye = camera.CFrame.Position
	table.sort(clear, function(a, b)
		return (a.CFrame.Position - eye).Magnitude > (b.CFrame.Position - eye).Magnitude
	end)
	for _, parts in { solid, clear } do
		for _, part in parts do
			local mesh = find.mesh(part)
			local alpha = 1 - read(part, "Transparency", 0)
			local seen = camera.CFrame:Inverse() * part.CFrame
			local places: { [number]: { number } } = {}
			for i, vertex in mesh.vertices do
				local p = seen * vertex
				-- Any projection will do, as the depths are only held to each other.
				places[i] = { p.X * across, p.Y * tall, -p.Z - 2 * NEAR, -p.Z }
			end
			local paint: space.Paint = {
				shade = function(v)
					return v[1], v[2], v[3], if alpha < 1 then v[4] * alpha else 1
				end,
				varyings = 4,
				culls = true,
				tests = true,
				writes = alpha == 1,
				blends = alpha < 1,
				adds = false,
			}
			for face, of in mesh.faces do
				local ids = mesh.of[face]
				if mesh.alphas[ids[1]] > 0 or mesh.alphas[ids[2]] > 0 or mesh.alphas[ids[3]] > 0 then
					local corners = {}
					for n = 1, 3 do
						local color, at = mesh.colors[ids[n]], places[of[n]]
						corners[n] = { at[1], at[2], at[3], at[4], color.R, color.G, color.B, mesh.alphas[ids[n]] }
					end
					space.triangle(target, corners[1], corners[2], corners[3], paint)
				end
			end
		end
	end
end

local function rectangle(
	target: space.Target,
	object: any,
	find: Find,
	left: number,
	top: number,
	wide: number,
	high: number,
	turn: number
)
	local image, clear, color = object.ClassName == "ImageLabel", nil, nil
	if image then
		clear, color = read(object, "ImageTransparency", 0), read(object, "ImageColor3", nil)
	else
		clear, color = read(object, "BackgroundTransparency", 0), object.BackgroundColor3
	end
	if clear >= 1 or wide <= 0 or high <= 0 then
		return
	end
	-- What a color runs from, at the left, and to.
	local gradient = if image then nil else object:FindFirstChildOfClass("UIGradient")
	local ends, clears = nil :: any, nil :: any
	if gradient ~= nil then
		ends, clears = gradient.Color.Keypoints, gradient.Transparency.Keypoints
		assert(#ends == 2 and #clears == 2 and gradient.Rotation == 0, "glass: a gradient of another kind")
	end
	local red, green, blue = 1, 1, 1
	if color ~= nil then
		red, green, blue = color.R, color.G, color.B
	end
	local pixels = if image then find.image(object) else nil
	local u, v, spanU, spanV = 0, 0, 1, 1
	if image then
		local offset, size = read(object, "ImageRectOffset", nil), read(object, "ImageRectSize", nil)
		if size ~= nil and (size.X ~= 0 or size.Y ~= 0) then
			if pixels ~= nil then
				u, v, spanU, spanV =
					offset.X / pixels.width, offset.Y / pixels.height, size.X / pixels.width, size.Y / pixels.height
			else
				-- The pattern is the sprite's own, whatever part of an image it is, but for how it is mirrored.
				u, spanU = if size.X < 0 then 1 else 0, if size.X < 0 then -1 else 1
				v, spanV = if size.Y < 0 then 1 else 0, if size.Y < 0 then -1 else 1
			end
		end
	end
	local angle = math.rad(turn)
	local cos, sin = math.cos(angle), math.sin(angle)
	local middleX, middleY = left + wide / 2, top + high / 2
	local reachX = (math.abs(cos) * wide + math.abs(sin) * high) / 2
	local reachY = (math.abs(sin) * wide + math.abs(cos) * high) / 2
	for row = max(0, floor(middleY - reachY)), min(target.height, ceil(middleY + reachY)) - 1 do
		for column = max(0, floor(middleX - reachX)), min(target.width, ceil(middleX + reachX)) - 1 do
			local dx, dy = column + 0.5 - middleX, row + 0.5 - middleY
			-- Clockwise, y down.
			local across, down = (dx * cos + dy * sin) / wide + 0.5, (dy * cos - dx * sin) / high + 0.5
			if across < 0 or down < 0 or across >= 1 or down >= 1 then
				continue
			end
			local r, g, b, a = 1, 1, 1, 1
			if pixels ~= nil then
				r, g, b, a = sample(pixels, u + across * spanU, v + down * spanV)
			elseif image then
				r, g, b = space.pattern(u + across * spanU, v + down * spanV)
			elseif ends ~= nil then
				local run = ends[1].Value:Lerp(ends[2].Value, across)
				r, g, b = run.R, run.G, run.B
				a = 1 - clears[1].Value - (clears[2].Value - clears[1].Value) * across
			end
			a *= 1 - clear
			if a > 0 then
				space.put(target, row * target.width + column, r * red, g * green, b * blue, a, true, false)
			end
		end
	end
end

-- What is in an object lies over it by ZIndex and then by who came first, and turns with it around its middle.
local function draw(
	target: space.Target,
	object: any,
	find: Find,
	left: number,
	top: number,
	wide: number,
	high: number,
	turn: number
)
	local children = {}
	for i, child in object:GetChildren() do
		if child:IsA("GuiObject") and read(child, "Visible", true) then
			table.insert(children, { child = child, level = read(child, "ZIndex", 1), at = i })
		end
	end
	table.sort(children, function(a, b)
		return if a.level ~= b.level then a.level < b.level else a.at < b.at
	end)
	local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	for _, one in children do
		local child: any = one.child
		local position, size = read(child, "Position", nil), child.Size
		local x, y = left, top
		if position ~= nil then
			x += position.X.Scale * wide + position.X.Offset
			y += position.Y.Scale * high + position.Y.Offset
		end
		local w, h = size.X.Scale * wide + size.X.Offset, size.Y.Scale * high + size.Y.Offset
		if child.ClassName == "ViewportFrame" then
			viewport(target, child, find, x, y, w, h)
			continue
		end
		local dx, dy = x + w / 2 - left - wide / 2, y + h / 2 - top - high / 2
		x = left + wide / 2 + dx * cos - dy * sin - w / 2
		y = top + high / 2 + dx * sin + dy * cos - h / 2
		local all = turn + read(child, "Rotation", 0)
		rectangle(target, child, find, x, y, w, h, all)
		draw(target, child, find, x, y, w, h, all)
	end
end

function glass.draw(target: space.Target, gui: any, find: Find)
	draw(target, gui, find, 0, 0, target.width, target.height, 0)
end

return glass
