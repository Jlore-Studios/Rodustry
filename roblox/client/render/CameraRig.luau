--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts Roblox's camera where the game's camera (arc's Camera: a position and a view's size in world units) is, looking
-- straight down, at a world in its images' own colors on black, as upstream clears its screen.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any

local CameraRig = {}
CameraRig.__index = CameraRig

-- How far below the world the black lies, and how wide it is, in studs: as wide as a part can be.
local DEPTH = 1
local WIDE = 2048
-- Where the camera is while nobody sees the world, in studs: under it, right over that black, so that nothing of the world is in its view.
local UNDER, OVER = -50, 10

export type CameraRig = typeof(setmetatable(
	{} :: {
		camera: Camera,
		ground: BasePart,
		-- Over which place of the world it is, in studs.
		studsX: number,
		studsZ: number,
	},
	CameraRig
))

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
	return ground
end

-- Takes over a camera, normally workspace.CurrentCamera, and the light.
function CameraRig.new(camera: Camera, parent: Instance): CameraRig
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	ownColors()
	local ground = black()
	ground.Parent = parent
	return setmetatable({ camera = camera, ground = ground, studsX = 0, studsZ = 0 }, CameraRig)
end

-- A view's width and height in world units on this screen, at so many pixels to a world unit.
function CameraRig.viewSize(self: CameraRig, pixelsPerUnit: number): (number, number)
	local size = self.camera.ViewportSize
	return size.X / pixelsPerUnit, size.Y / pixelsPerUnit
end

-- Looks at a world position with viewHeight world units from the screen's top to its bottom.
function CameraRig.look(self: CameraRig, x: number, y: number, viewHeight: number)
	local studsX, studsZ = Space.toStuds(x, y)
	self.studsX, self.studsZ = studsX, studsZ
	local studsY, fieldOfView = Space.camera(viewHeight)
	local position = Vector3.new(studsX, studsY, studsZ)
	-- Right is +X, up on the screen is -Z, and a camera looks along its own -Z: down.
	local frame = CFrame.fromMatrix(position, Vector3.new(1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(0, 1, 0))
	self.camera.CFrame = frame
	self.camera.FieldOfView = fieldOfView
	self.camera.Focus = CFrame.new(studsX, 0, studsZ)
	self.ground.CFrame = CFrame.new(studsX, -DEPTH, studsZ)
end

-- Sees nothing of the world but black, until it looks somewhere again. All that stands there stays, and is seen again in the same frame.
function CameraRig.away(self: CameraRig)
	local studsX, studsZ = self.studsX, self.studsZ
	self.camera.CFrame = CFrame.fromMatrix(
		Vector3.new(studsX, UNDER, studsZ),
		Vector3.new(1, 0, 0),
		Vector3.new(0, 0, -1),
		Vector3.new(0, 1, 0)
	)
	self.ground.CFrame = CFrame.new(studsX, UNDER - OVER, studsZ)
end

return CameraRig
