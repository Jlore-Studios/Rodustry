--!strict
-- Rodustry: original file (GPL-3.0).
-- What the client draws on: the game's camera, atlas and draw list (Core's statics), and the Roblox camera and sprites
-- that show them. Each frame: draw into the list, then show it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local CameraRig = require("./render/CameraRig")
local PartBackend = require("./render/PartBackend")
local SpriteFrame = require("./render/SpriteFrame")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local arc = rodustry:WaitForChild("core"):WaitForChild("arc")
local graphics = arc:WaitForChild("graphics")
local ArcCamera = require(graphics:WaitForChild("Camera")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Draw = require(graphics:WaitForChild("g2d"):WaitForChild("Draw")) :: any
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local TextureAtlas = require(graphics:WaitForChild("g2d"):WaitForChild("TextureAtlas")) :: any

local Stage = {}
Stage.__index = Stage

export type Stage = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		list: any,
		rig: CameraRig.CameraRig,
		sprites: SpriteFrame.SpriteFrame,
		-- Pixels to a world unit: upstream's renderer scale.
		scale: number,
	},
	Stage
))

function Stage.new(camera: Camera, parent: Instance): Stage
	local assets = Assets.new()
	local list = DrawList.new()
	Core.batch = list
	Core.camera = ArcCamera.new()
	-- One white pixel, which plain shapes draw with. The sprites come with the manifest.
	Core.atlas = TextureAtlas.blankAtlas()
	return setmetatable({
		assets = assets,
		list = list,
		rig = CameraRig.new(camera),
		sprites = SpriteFrame.new(PartBackend.new(assets, parent) :: any),
		scale = 4,
	}, Stage)
end

-- Draws a frame with what draw does, centered on a world position.
function Stage.frame(self: Stage, x: number, y: number, draw: () -> ())
	local width, height = self.rig:viewSize(self.scale)
	local camera = Core.camera
	camera.position:set(x, y)
	camera:resize(width, height)
	self.rig:look(x, y, height)

	local list = self.list
	list:begin()
	Draw.reset()
	list:setSort(true)
	draw()
	list:setSort(false)
	list:finish()
	self.sprites:show(list, x - width / 2, y - height / 2, x + width / 2, y + height / 2, self.scale)
end

return Stage
