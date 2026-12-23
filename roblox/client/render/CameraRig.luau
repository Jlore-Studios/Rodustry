--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts Roblox's camera where the game's camera (arc's Camera: a position and a view's size in world units) is, looking
-- straight down.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any

local CameraRig = {}
CameraRig.__index = CameraRig

export type CameraRig = typeof(setmetatable({} :: { camera: Camera }, CameraRig))

-- Takes over a camera, normally workspace.CurrentCamera.
function CameraRig.new(camera: Camera): CameraRig
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	camera.FieldOfView = Space.FIELD_OF_VIEW
	return setmetatable({ camera = camera }, CameraRig)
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
end

return CameraRig
