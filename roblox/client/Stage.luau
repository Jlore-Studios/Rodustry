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
local Detail = require("./Detail")
local Turns = require("./Turns")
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
local Board = require(rodustry:WaitForChild("view"):WaitForChild("Board")) :: any
local Pictures = require(rodustry:WaitForChild("view"):WaitForChild("Pictures")) :: any
local Stands = require(rodustry:WaitForChild("view"):WaitForChild("Stands")) :: any
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local Groups = require(rodustry:WaitForChild("core"):WaitForChild("gen"):WaitForChild("Groups")) :: any
local TextureAtlas = require(graphics:WaitForChild("g2d"):WaitForChild("TextureAtlas")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any
local Vars = require(rodustry:WaitForChild("core"):WaitForChild("Vars")) :: any
local Watching = require(rodustry:WaitForChild("view"):WaitForChild("Watching")) :: any

local Stage = {}
Stage.__index = Stage

-- False has the world drawn in every frame, as to compare pictures.
Stage.RESTS = true

-- How the world was drawn: by which renderer and of which world, where the camera was and how large its view, and how far
-- outside that it was drawn too, which is how far the camera may go before it is drawn again.
type Drawn = { renderer: any, world: any, x: number, y: number, width: number, height: number, margin: number }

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
		-- The name styles that the place has (src/net/NameStyles), which are here before the first game is.
		nameStyles: any,
		-- Whether the world wasn't drawn in this frame: what is drawn already moved. Drawing it is half of a frame, so it has
		-- every other one, and the interface the others (Turns).
		rests: boolean,
		-- The ticks since it was drawn, where the camera was in the last frame and how wide its view, and how the world was drawn last.
		ticks: number,
		x: number,
		y: number,
		width: number,
		last: Drawn,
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
		nameStyles = nil :: any,
		rests = false,
		ticks = 0,
		x = 0,
		y = 0,
		width = 0,
		last = { renderer = nil, world = nil, x = 0, y = 0, width = 0, height = 0, margin = 0 } :: Drawn,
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

-- Whether what the renderer draws goes by the view's edge, which a margin (Camera.margin) doesn't reach.
local function edged(renderer: any): boolean
	local rules = Vars.state.rules
	return (rules.lighting and renderer.drawLight)
		or rules.backgroundTexture ~= nil
		or rules.planetBackground ~= nil
		or rules.customBackgroundCallback ~= nil
		or rules.weather.size > 0
		or Groups.weather:size() > 0
end

-- Whether this frame can go without drawing the world: the last one drew it, and the camera, which is where this one has
-- it, sees nothing that wasn't drawn then.
local function canRest(self: Stage, renderer: any): boolean
	local view, list, camera, last = self.view, self.list, Core.camera, self.last
	return Stage.RESTS
		and not self.rests
		and view ~= nil
		and view.settled
		and last.renderer == renderer
		and last.world == Vars.world.tiles
		-- It was drawn into since then, as by a world that loads.
		and list.records == 0
		and list.numRequests == 0
		and math.abs(camera.position.x - last.x) + (camera.width - last.width) / 2 <= last.margin
		and math.abs(camera.position.y - last.y) + (camera.height - last.height) / 2 <= last.margin
		and renderer.landTime <= 0
		and not Turns.pressed()
end

-- What renderer.draw is in Stage.game: it draws the world, or has it rest.
local function draw(self: Stage, renderer: any)
	local camera, last = Core.camera, self.last
	local x, y = camera.position.x, camera.position.y
	self.ticks += Time.delta
	if canRest(self, renderer) then
		self.rests = true
		self.x, self.y, self.width = x, y, camera.width
		camera:update()
		return
	end
	self.rests = false
	-- As far as it will go until the next frame, and as far again. Drawing so much more costs less than drawing it again, up to
	-- a quarter of the view's height.
	local far = (math.max(math.abs(x - self.x), math.abs(y - self.y)) + math.max(0, camera.width - self.width) / 2) * 2
	last.margin = if far > camera.height / 4 or edged(renderer) then 0 else far
	last.renderer, last.world = renderer, Vars.world.tiles
	last.x, last.y, last.width, last.height = x, y, camera.width, camera.height
	self.x, self.y, self.width = x, y, camera.width
	if self.list.board == nil then
		-- Not the one from before a menu, which has missed what happened.
		self.list.board = Board.new()
	end
	self.list.pictures = self.list.pictures or Pictures.new()
	self.list.stands = self.list.stands or Stands.new()
	-- What changes as it is drawn changes by what went by since it was.
	local ticks = Time.delta
	Time.delta, camera.margin = self.ticks, last.margin
	self.ticks = 0
	local ok, fault = xpcall(getmetatable(renderer).draw, debug.traceback, renderer)
	Time.delta, camera.margin = ticks, 0
	if not ok then
		error(fault, 0)
	end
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
	Detail.frame(Core.graphics:getDeltaTime())
	local list = self.list
	Core.batch = list
	-- A game makes its client anew when it starts.
	if self.heard ~= Vars.netClient then
		self.heard = Vars.netClient
		self.appearances = if Vars.netClient ~= nil then Appearances.listen(Vars.netClient, self.nameStyles) else nil
		if Vars.netClient ~= nil then
			OwnerCampaign.listen(Vars.netClient)
			Watching.listen(Vars.netClient)
		end
	end
	if self.appearances ~= nil then
		self.appearances:update()
	end
	local renderer = Vars.renderer
	self.rests = self.rests and not Vars.state:isMenu()
	-- With pixelate, something else than draw has the camera.
	if renderer.pixelate or Vars.state:isMenu() then
		self.rests, self.ticks, self.last.renderer = false, 0, nil
		list.board, list.pictures, list.stands = nil, nil, nil
		renderer:update()
	else
		function renderer.draw(own: any)
			draw(self, own)
		end
		local ok, fault = pcall(renderer.update, renderer)
		renderer.draw = nil
		if not ok then
			error(fault, 0)
		end
	end
	if self.rests then
		Turns.draws = true
		view:glide()
		self.rig:look(self.x, self.y, Core.camera.height)
		return
	end
	Turns.draws = false
	list:finish()
	if Vars.state:isMenu() then
		view:hide(list)
	else
		local seen = view:show(list, Core.graphics:getWidth(), self.last.margin)
		if seen ~= nil then
			self.rig:look(seen.x, seen.y, seen.height)
		end
	end
	list:begin()
end

return Stage
