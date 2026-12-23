--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts Roblox's camera where the game's camera (arc's Camera: a position and a view's size in world units) is, looking
-- straight down, at a world in its images' own colors on black, as upstream clears its screen.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any

local CameraRig = {}
CameraRig.__index = CameraRig

-- How far below the world the black lies, in studs, and how wide it is: a part is no wider than 2048, but its mesh is.
local DEPTH = 1
local WIDE, STRETCH = 2048, 8

export type CameraRig = typeof(setmetatable({} :: { camera: Camera, ground: BasePart }, CameraRig))

-- Shows parts and decals in their own colors. Roblox's light darkens them, its fog pales what is as far away as this
-- camera is, and its tone curve makes white grey and the dark darker.
local function ownColors()
	Lighting.Ambient = Color3.new(1, 1, 1)
	Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
	Lighting.Brightness = 0
	Lighting.FogStart = 1e9
	Lighting.FogEnd = 1e9
	local grading = Instance.new("ColorGradingEffect")
	grading.TonemapperPreset = Enum.TonemapperPreset.Retro
	grading.Parent = Lighting
end

-- What is seen where the world isn't. Without it, that's Roblox's sky.
local function black(): BasePart
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.CanCollide = false
	ground.CanTouch = false
	ground.CanQuery = false
	ground.CastShadow = false
	ground.Material = Enum.Material.SmoothPlastic
	ground.Color = Color3.new(0, 0, 0)
	ground.Size = Vector3.new(WIDE, 0.05, WIDE)
	local mesh = Instance.new("BlockMesh")
	mesh.Scale = Vector3.new(STRETCH, 1, STRETCH)
	mesh.Parent = ground
	return ground
end

-- Takes over a camera, normally workspace.CurrentCamera, and the light.
function CameraRig.new(camera: Camera, parent: Instance): CameraRig
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	camera.FieldOfView = Space.FIELD_OF_VIEW
	ownColors()
	local ground = black()
	ground.Parent = parent
	return setmetatable({ camera = camera, ground = ground }, CameraRig)
end

-- A view's width and height in world units on this screen, at so many pixels to a world unit.
function CameraRig.viewSize(self: CameraRig, pixelsPerUnit: number): (number, number)
	local size = self.camera.ViewportSize
	return size.X / pixelsPerUnit, size.Y / pixelsPerUnit
end

-- Looks at a world position with viewHeight world units from the screen's top to its bottom.
function CameraRig.look(self: CameraRig, x: number, y: number, viewHeight: number)
	local studsX, studsZ = Space.toStuds(x, y)
	local position = Vector3.new(studsX, Space.cameraHeight(viewHeight), studsZ)
	-- Right is +X, up on the screen is -Z, and a camera looks along its own -Z: down.
	local frame = CFrame.fromMatrix(position, Vector3.new(1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(0, 1, 0))
	self.camera.CFrame = frame
	self.camera.Focus = CFrame.new(studsX, 0, studsZ)
	self.ground.CFrame = CFrame.new(studsX, -DEPTH, studsZ)
end

return CameraRig
