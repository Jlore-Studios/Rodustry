--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole scenes of sprites for tools/probe's probes: so many of one way (Ways), of so many pages, standing, moving or far away.
--# selene: allow(undefined_variable)
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")

local Meter = require("./Meter")
local Ways = require("./Ways")

local Scenes = {}

export type Make = (page: Ways.Page, cell: number, size: number) -> Ways.Sprite

-- Where parts of the game wait, out of sight.
Scenes.AWAY = CFrame.new(0, -10000, 0)

local function frameOf(sprite: Ways.Sprite, x: number, y: number, z: number, turned: number): CFrame
	local frame = CFrame.new(x, y, z) * CFrame.Angles(0, sprite.turn + turned, 0)
	return if sprite.tilt ~= nil then frame * sprite.tilt else frame
end

-- count sprites in a folder, where they belong.
function Scenes.fill(
	folder: Folder,
	make: Make,
	count: number,
	pages: number
): ({ Ways.Sprite }, { BasePart }, { CFrame })
	local all = Ways.pages(pages)
	local sprites: { Ways.Sprite }, parts: { BasePart }, frames: { CFrame } = {}, {}, {}
	for n = 1, count do
		local sprite = make(all[n % pages + 1], n * 37 % Ways.PICTURES, Meter.TILE)
		local x, y, z = Ways.at(n, count, Meter.HIGH)
		sprites[n], parts[n], frames[n] = sprite, sprite.part, frameOf(sprite, x, y, z, 0)
		sprite.part.CFrame = frames[n]
		sprite.part.Parent = folder
	end
	return sprites, parts, frames
end

function Scenes.standing(name: string, make: Make, count: number, pages: number): Meter.Way
	return {
		name = `{name}, {count}, {pages} {if pages == 1 then "image" else "images"}`,
		make = function(folder)
			Scenes.fill(folder, make, count, pages)
			return nil
		end,
	}
end

-- moved of count sprites go around small circles in each frame, by BulkMoveTo.
function Scenes.moving(name: string, make: Make, count: number, pages: number, moved: number): Meter.Way
	return {
		name = `{name}, {moved} of {count} move, {pages} {if pages == 1 then "image" else "images"}`,
		make = function(folder)
			local sprites, parts, _ = Scenes.fill(folder, make, count, pages)
			local movers, places = table.move(parts, 1, moved, 1, {}), {}
			return function(frame)
				local dx, dz = 0.2 * math.cos(frame / 10), 0.2 * math.sin(frame / 10)
				for n = 1, moved do
					local x, y, z = Ways.at(n, count, Meter.HIGH)
					places[n] = frameOf(sprites[n], x + dx, y, z + dz, frame / 50)
				end
				workspace:BulkMoveTo(movers, places, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end,
	}
end

-- One EditableMesh for all of a page's sprites. moved of them move, each by its four corners.
function Scenes.merged(count: number, pages: number, moved: number, fixed: boolean): Meter.Way
	return {
		name = `one mesh an image{if fixed then ", not editable" else ""}, {count}, {pages} {if pages == 1
			then "image"
			else "images"}{if moved > 0 then `, {moved} move` else ""}`,
		make = function(folder)
			local all = Ways.pages(pages)
			local meshes: { EditableMesh }, corners: { { number } } = {}, {}
			-- One after the other: 50 that can be edited at once are more than a client has room for.
			for at = 1, pages do
				local mesh = AssetService:CreateEditableMesh()
				meshes[at], corners[at] = mesh, {}
				for n = 1, count do
					if n % pages + 1 ~= at then
						continue
					end
					local x, y, z = Ways.at(n, count, Meter.HIGH)
					for _, corner in Ways.square(mesh, x, y, z, Meter.TILE, n * 37 % Ways.PICTURES) do
						if n <= moved then
							table.insert(corners[at], corner)
						end
					end
				end
				local middle = mesh:GetCenter()
				local part = Ways.meshPart(mesh, fixed)
				part.TextureContent = all[at].content
				part.Transparency = 0.02
				part.CFrame = CFrame.new(middle)
				part.Parent = folder
			end
			if moved == 0 then
				return nil
			end
			local half = Meter.TILE / 2
			return function(frame)
				local dx, dz = 0.2 * math.cos(frame / 10), 0.2 * math.sin(frame / 10)
				local places: { { Vector3 } } = {}
				for n = 1, pages do
					places[n] = {}
				end
				for n = 1, moved do
					local x, y, z = Ways.at(n, count, Meter.HIGH)
					x, z = x + dx, z + dz
					local list = places[n % pages + 1]
					local at = #list
					list[at + 1] = Vector3.new(x - half, y + 0.0005, z - half)
					list[at + 2] = Vector3.new(x - half, y - 0.0005, z + half)
					list[at + 3] = Vector3.new(x + half, y - 0.0005, z + half)
					list[at + 4] = Vector3.new(x + half, y + 0.0005, z - half)
				end
				for n, mesh in meshes do
					mesh:BatchSetValues(corners[n], places[n])
				end
			end
		end,
	}
end

-- Labels that share a gui: one SurfaceGui over all of the view, or the screen's own (ScreenGui).
function Scenes.shared(onScreen: boolean, count: number, pages: number, moved: number): Meter.Way
	return {
		name = `{if onScreen then "labels of a ScreenGui" else "labels of one SurfaceGui"}, {count}, {pages} {if pages
				== 1
			then "image"
			else "images"}{if moved > 0 then `, {moved} move` else ""}`,
		make = function(folder)
			local all = Ways.pages(pages)
			local wide, high = Meter.HIGH * 2.19, Meter.HIGH
			local holder: any
			if onScreen then
				holder = Instance.new("ScreenGui")
				holder.IgnoreGuiInset = true
			else
				local part = Ways.part(1)
				part.Transparency = 1
				-- Turned as TopFace has it, the picture's width is along Z.
				part.Size = Vector3.new(high, 0.001, wide)
				part.CFrame = CFrame.Angles(0, -math.pi / 2, 0)
				part.Parent = folder
				holder = Instance.new("SurfaceGui")
				holder.Face = Enum.NormalId.Top
				holder.LightInfluence = 0
				holder.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
				holder.CanvasSize = Vector2.new(wide * 100, high * 100)
				holder.Parent = part
			end
			local labels: { ImageLabel } = {}
			for n = 1, count do
				local label = Ways.label(all[n % pages + 1], n * 37 % Ways.PICTURES)
				local x, y, z = Ways.at(n, count, Meter.HIGH)
				label.AnchorPoint = Vector2.new(0.5, 0.5)
				label.Size = UDim2.fromScale(Meter.TILE / wide, Meter.TILE / high)
				label.Position = UDim2.fromScale(x / wide + 0.5, z / high + 0.5)
				label.ZIndex = math.round(y / 0.03) + 1
				label.Parent = holder
				labels[n] = label
			end
			if onScreen then
				holder.Parent = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
			end
			local step = if moved == 0
				then nil
				else function(frame: number)
					local dx, dz = 0.2 * math.cos(frame / 10), 0.2 * math.sin(frame / 10)
					for n = 1, moved do
						local x, _, z = Ways.at(n, count, Meter.HIGH)
						labels[n].Position = UDim2.fromScale((x + dx) / wide + 0.5, (z + dz) / high + 0.5)
					end
				end
			return step, function()
				holder:Destroy()
			end
		end,
	}
end

return Scenes
