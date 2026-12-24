--!strict
-- Rodustry: original file (GPL-3.0).
-- How each way of showing a sprite looks. It times nothing: it puts a row for each way on the screen and leaves it there,
-- for somebody to look at and take a picture of. Each row has six sprites: three cells of a page, one of them mirrored left to right, one tinted red and
-- one half clear. All rows should look like the first, which is what the game does today: a colored disc with clear corners
-- and a white mark at its left top (at its right top where it is mirrored).
--# selene: allow(undefined_variable)
local AssetService = game:GetService("AssetService")

local Meter = require("../Meter")
local Ways = require("../Ways")

local function flip(sprite: Ways.Sprite)
	local label = sprite.label
	if label ~= nil then
		label.ImageRectOffset += Vector2.new(label.ImageRectSize.X, 0)
		label.ImageRectSize *= Vector2.new(-1, 1)
	end
end

local ROWS: { { any } } = {
	{ "ImageLabel on a SurfaceGui (today)", Ways.gui, flip },
	{ "Decal with UVScale", Ways.decal },
	{ "Texture with a large tile", Ways.texture },
	{ "MeshPart with texture, Transparency 0.02", Ways.mesh },
	{ "MeshPart with texture, Transparency 0", Ways.meshSolid },
	{ "MeshPart with a Decal", Ways.meshDecal },
}

return function(): { text: string, notes: { string } }
	Meter.stage()
	local before = workspace:FindFirstChild("ProbeLooks")
	if before ~= nil then
		before:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ProbeLooks"
	folder.Parent = workspace
	local page = Ways.pages(1)[1]
	local notes: { string } = {}
	local function row(at: number, name: string, make: any, mirror: any?)
		local z = -4.2 + (at - 1) * 1.2
		for n = 1, 6 do
			local ok, why = pcall(function()
				local cell = if n <= 3 then n * 17 else 17
				local sprite: Ways.Sprite = make(page, cell, 1, n == 4)
				if n == 4 and mirror ~= nil then
					mirror(sprite)
				end
				local part, decal, label = sprite.part, sprite.decal, sprite.label
				if n == 5 then
					local red = Color3.new(1, 0.3, 0.3)
					if decal ~= nil then
						decal.Color3 = red
					elseif label ~= nil then
						label.ImageColor3 = red
					else
						part.Color = red
					end
				elseif n == 6 then
					if decal ~= nil then
						decal.Transparency = 0.5
					elseif label ~= nil then
						label.ImageTransparency = 0.5
					else
						part.Transparency = 0.5
					end
				end
				-- Over a plain part, half of which it covers, to see what is clear.
				local under = Ways.plain(page, n, 1)
				under.part.Color = Color3.new(0.3, 0.3, 0.6)
				under.part.CFrame = CFrame.new(-7.5 + n * 1.2 + 0.5, 0, z)
				under.part.Parent = folder
				part.CFrame = CFrame.new(-7.5 + n * 1.2, 0.03, z) * CFrame.Angles(0, sprite.turn, 0)
				part.Parent = folder
			end)
			if not ok then
				table.insert(notes, `{name}, sprite {n}: {why}`)
			end
		end
		local sign = Ways.part(1)
		sign.Transparency = 1
		sign.Size = Vector3.new(0.6, 0.001, 9)
		sign.CFrame = CFrame.new(5.5, 0, z) * CFrame.Angles(0, -math.pi / 2, 0)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.LightInfluence = 0
		gui.CanvasSize = Vector2.new(900, 60)
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.TextColor3 = Color3.new(1, 1, 1)
		text.TextXAlignment = Enum.TextXAlignment.Left
		text.TextSize = 40
		text.Text = `{at}. {name}`
		text.Parent = gui
		gui.Parent = sign
		sign.Parent = folder
	end
	for n, way in ROWS do
		row(n, way[1], way[2], way[3])
	end

	-- A mesh of several squares, with a color and an alpha for each: what one mesh for many would need.
	local ok, why = pcall(function()
		local mesh = AssetService:CreateEditableMesh()
		for n = 1, 6 do
			local corners = Ways.square(mesh, n * 1.2, 0, 0, 1, if n <= 3 then n * 17 else 17, n == 4)
			local color = mesh:AddColor(
				if n == 5 then Color3.new(1, 0.3, 0.3) else Color3.new(1, 1, 1),
				if n == 6 then 0.5 else 1
			)
			for _, face in mesh:GetVertexFaces(corners[1]) do
				mesh:SetFaceColors(face, { color, color, color })
			end
		end
		local middle = mesh:GetCenter()
		local part = Ways.meshPart(mesh, false)
		part.TextureContent = page.content
		part.Transparency = 0.02
		part.CFrame = CFrame.new(middle.X - 7.5, 0.03, -4.2 + 6 * 1.2)
		part.Parent = folder
	end)
	if not ok then
		table.insert(notes, `one mesh for six: {why}`)
	end
	row(7, "one mesh for the six, colors by its vertices", function()
		error("made at once", 0)
	end)
	for n = #notes, 1, -1 do
		if string.find(notes[n], "made at once", 1, true) ~= nil then
			table.remove(notes, n)
		end
	end
	-- What an EditableMesh says of itself, which a mesh has for its budget.
	local text = `### Looks\n\n{if #notes == 0 then "nothing failed" else table.concat(notes, "\n")}`
	print(text)
	return { text = text, notes = notes }
end
