--!strict
-- Rodustry: original file (GPL-3.0).
-- What the client draws on: the game's camera, atlas and draw list (Core's statics), and the Roblox camera and sprites
-- that show them.
--
--   stage:game()               a frame of the game's: Vars.renderer updates and draws, in a world or in the menu
--   stage:frame(x, y, draw)    a frame of what draw draws, for a scene without a game
--
-- What draws between two frames, as a world does when it loads, draws into the next frame's list.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local CameraRig = require("./render/CameraRig")
local PartBackend = require("./render/PartBackend")
local SpriteFrame = require("./render/SpriteFrame")
local WorldView = require("./render/WorldView")

local clean = require("./clean")
local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local arc = rodustry:WaitForChild("core"):WaitForChild("arc")
local graphics = arc:WaitForChild("graphics")
local Appearances = require(rodustry:WaitForChild("view"):WaitForChild("Appearances")) :: any
local OwnerCampaign = require(rodustry:WaitForChild("view"):WaitForChild("OwnerCampaign")) :: any
local ArcCamera = require(graphics:WaitForChild("Camera")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Draw = require(graphics:WaitForChild("g2d"):WaitForChild("Draw")) :: any
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local TextureAtlas = require(graphics:WaitForChild("g2d"):WaitForChild("TextureAtlas")) :: any
local Vars = require(rodustry:WaitForChild("core"):WaitForChild("Vars")) :: any

local Stage = {}
Stage.__index = Stage

export type Stage = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		list: any,
		rig: CameraRig.CameraRig,
		-- What shows a scene and what shows the game, each made on first use.
		sprites: SpriteFrame.SpriteFrame?,
		view: WorldView.WorldView?,
		-- What is drawn into buffers, there and in the interface (Screen.new).
		images: any,
		parent: Instance,
		-- Pixels to a world unit: upstream's renderer scale.
		scale: number,
		-- What the server of the client that was heard last gives units, buildings and players to look like.
		heard: any,
		appearances: any,
	},
	Stage
))

function Stage.new(camera: Camera, parent: Instance): Stage
	local assets = Assets.new()
	local list = DrawList.new()
	Core.batch = list
	list:begin()
	Core.camera = ArcCamera.new()
	-- One white pixel, which plain shapes draw with. The sprites come with the manifest.
	Core.atlas = TextureAtlas.blankAtlas()
	return setmetatable({
		assets = assets,
		list = list,
		rig = CameraRig.new(camera, parent),
		sprites = nil :: SpriteFrame.SpriteFrame?,
		view = nil :: WorldView.WorldView?,
		images = WorldView.pictures(assets),
		parent = parent,
		scale = 4,
		heard = nil :: any,
		appearances = nil :: any,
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
	local sprites = self.sprites
	if sprites == nil then
		sprites = SpriteFrame.new(PartBackend.new(self.assets, self.parent) :: any)
		self.sprites = sprites
	end
	assert(sprites, "Stage: no sprites")
	sprites:show(list, x - width / 2, y - height / 2, x + width / 2, y + height / 2, self.scale)
	list:begin()
end

-- After a frame that failed.
function Stage.recover(self: Stage)
	clean(self.list)
end

-- Draws a frame of the game, which Vars.renderer makes, and shows it. A menu has no world: its own picture is the
-- interface's.
function Stage.game(self: Stage)
	local sprites = self.sprites
	if sprites ~= nil then
		sprites:destroy()
		self.sprites = nil
	end
	local view = self.view
	if view == nil then
		view = WorldView.new(self.assets, self.parent, task.wait :: any, self.images)
		self.view = view
	end
	assert(view, "Stage: no view")
	local list = self.list
	Core.batch = list
	-- A game makes its client anew when it starts.
	if self.heard ~= Vars.netClient then
		self.heard = Vars.netClient
		self.appearances = if Vars.netClient ~= nil then Appearances.listen(Vars.netClient) else nil
		if Vars.netClient ~= nil then
			OwnerCampaign.listen(Vars.netClient)
		end
	end
	if self.appearances ~= nil then
		self.appearances:update()
	end
	Vars.renderer:update()
	list:finish()
	if Vars.state:isMenu() then
		view:hide(list)
	else
		local seen = view:show(list, Core.graphics:getWidth())
		if seen ~= nil then
			self.rig:look(seen.x, seen.y, seen.height)
		end
	end
	list:begin()
end

return Stage
