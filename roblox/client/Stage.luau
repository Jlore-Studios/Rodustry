--!strict
-- Rodustry: original file (GPL-3.0).
-- What the client draws on: the game's camera, atlas and draw list (Core's statics), and the Roblox camera and sprites
-- that show them.
--
--   stage:game()               a frame of the game's: Vars.renderer updates and draws, in a world or in the menu
--   stage:between(seconds, at) a frame of the screen's: what moves, and the camera, go on, whether the game has a frame or not
--   stage:frame(x, y, draw)    a frame of what draw draws, for a scene without a game
--
-- The game's frame can take several of the screen's (Pace, which stage.pace is then). Without one, game() ends with between().
--
-- What draws between two frames, as a world does when it loads, draws into the next frame's list.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local Breaks = require("./Breaks")
local CameraRig = require("./render/CameraRig")
local PartBackend = require("./render/PartBackend")
local SpriteFrame = require("./render/SpriteFrame")
local Detail = require("./Detail")
local Ease = require("./Ease")
local Longer = require("./Longer")
local Ready = require("./Ready")
local Slow = require("./Slow")
local Turns = require("./Turns")
local WorldView = require("./render/WorldView")

local Behind = require("./Behind")
local clean = require("./clean")
local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local arc = rodustry:WaitForChild("core"):WaitForChild("arc")
local graphics = arc:WaitForChild("graphics")
local Appearances = require(rodustry:WaitForChild("view"):WaitForChild("Appearances")) :: any
local Cells = require("./render/Cells")
local Paints = require(rodustry:WaitForChild("view"):WaitForChild("Paints")) :: any
local OwnerCampaign = require(rodustry:WaitForChild("view"):WaitForChild("OwnerCampaign")) :: any
local ArcCamera = require(graphics:WaitForChild("Camera")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Draw = require(graphics:WaitForChild("g2d"):WaitForChild("Draw")) :: any
local Overview = require(rodustry:WaitForChild("view"):WaitForChild("Overview")) :: any
local FarBuildings = require(rodustry:WaitForChild("view"):WaitForChild("FarBuildings")) :: any
local FarUnits = require(rodustry:WaitForChild("view"):WaitForChild("FarUnits")) :: any
local Horizon = require(rodustry:WaitForChild("view"):WaitForChild("Horizon")) :: any
local Glides = require(rodustry:WaitForChild("view"):WaitForChild("Glides")) :: any
local Board = require(rodustry:WaitForChild("view"):WaitForChild("Board")) :: any
local Turrets = require(rodustry:WaitForChild("view"):WaitForChild("Turrets")) :: any
local Pictures = require(rodustry:WaitForChild("view"):WaitForChild("Pictures")) :: any
local Lasers = require(rodustry:WaitForChild("view"):WaitForChild("Lasers")) :: any
local BasicBulletType = require(
	rodustry:WaitForChild("core"):WaitForChild("entities"):WaitForChild("bullet"):WaitForChild("BasicBulletType")
) :: any
local Conveyor = require(
	rodustry
		:WaitForChild("core")
		:WaitForChild("world")
		:WaitForChild("blocks")
		:WaitForChild("distribution")
		:WaitForChild("Conveyor")
) :: any
local FogRenderer = require(rodustry:WaitForChild("core"):WaitForChild("graphics"):WaitForChild("FogRenderer")) :: any
local OverlayRenderer =
	require(rodustry:WaitForChild("core"):WaitForChild("graphics"):WaitForChild("OverlayRenderer")) :: any
local Load = require(rodustry:WaitForChild("view"):WaitForChild("Load")) :: any
local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any
local Reach = require(rodustry:WaitForChild("view"):WaitForChild("Reach")) :: any
local Rough = require(rodustry:WaitForChild("view"):WaitForChild("Rough")) :: any
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local TextureAtlas = require(graphics:WaitForChild("g2d"):WaitForChild("TextureAtlas")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any
local Vars = require(rodustry:WaitForChild("core"):WaitForChild("Vars")) :: any
local Watching = require(rodustry:WaitForChild("view"):WaitForChild("Watching")) :: any

local Stage = {}
Stage.__index = Stage

-- False has the world drawn in every frame, as to compare pictures.
Stage.RESTS = true
-- Whether cells of sheets are shown in files (DrawList.File): off, each is a sprite like any other.
Stage.FILES = true
-- From which load on (src/view/Load) a client counts as late for its turrets (Turrets.late) though its frames don't hold more time (Longer) yet, or just
-- now: that comes and goes. math.huge: only while they do. It can change while the game runs.
Stage.LATE = 0.5
-- How many sprites of a place that nobody looks at any more go in a frame that rests: some 2 ms.
Stage.GOES = 60
-- How many degrees apart the marks around the player are that point at enemies out of view (OverlayRenderer.apart), and those of a client that is as
-- late. A mark is four wide where it stands, so then none lies on another.
Stage.MARKS, Stage.MARKS_LATE = 2, 4
-- Of how many pictures it is known how long one takes (Stage.took).
local TOOK = 4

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
		-- FogRenderer.stands for them.
		fogs: (frameBuffer: any) -> boolean,
		-- BasicBulletType.joined for the view.
		bolts: (kind: any) -> any,
		-- Conveyor.rows for the view.
		rows: (build: any, layer: number) -> (number, number),
		parent: Instance,
		-- Pixels to a world unit: upstream's renderer scale.
		scale: number,
		-- What the server of the client that was heard last gives units, buildings and players to look like.
		heard: any,
		appearances: any,
		-- The name styles that the place has (src/net/NameStyles), which are here before the first game is.
		nameStyles: any,
		-- And its skins (src/net/Skins), what paints them, and which images that has asked for.
		skins: any,
		paints: any,
		paintsOf: number,
		-- Whether the world wasn't drawn in this frame: what is drawn already moved. Drawing it is half of a frame, so it has
		-- every other one, and the interface the others (Turns).
		rests: boolean,
		-- The ticks since it was drawn, where the camera was in the last frame and how wide its view, and how the world was drawn last.
		ticks: number,
		x: number,
		y: number,
		width: number,
		last: Drawn,
		-- What says what time it is in the frame of the game's and what it is now, if its frames can take several of the screen's.
		pace: {
			clock: number,
			time: number,
			seconds: number,
			sliced: boolean,
			-- What the game's last frame cost, and what one does and how far apart they are of late (Pace).
			cost: number?,
			typical: number?,
			apart: number?,
			-- How much time each may hold.
			longest: number?,
			forget: ((self: any) -> ())?,
			-- Whether the player pressed something that no picture shows yet.
			hurries: string?,
		}?,
		-- What the last of the game's frames cost that Slow heard of.
		cost: number,
		-- Where all is shown, which the game doesn't know, and how far a shake has the camera from there.
		glides: any,
		shakeX: number,
		shakeY: number,
		-- The player's unit, and where it and the player are shown. They aren't late.
		unit: any,
		unitAhead: any,
		playerAhead: any,
		-- Where the game's camera was in its last frame.
		eyeX: number,
		eyeY: number,
		-- When the game's last frame began, and whether what is shown is being changed, as by a frame that waits.
		since: number,
		-- The time at which the world was shown last, or -1 while a picture is worked out, and the one that the glides are at.
		shown: number,
		advanced: number,
		-- How many seconds showing it takes of late, without those that it waits.
		took: number,
		showing: boolean,
		-- For how many ticks the world waits behind a dialog (Behind), and whether it was drawn since that is there. Then what is shown
		-- stands still.
		behind: number,
		stands: boolean,
		-- For how many ticks the fog's pictures have been as they are behind the map over the whole screen (Behind.fog).
		fogged: number,
		-- Whether nobody saw the world since it was drawn last (Behind.hides).
		hid: boolean,
		-- Whether the camera is turned away, since nobody sees the world (turnAway).
		away: boolean,
		-- Whether this frame would have drawn it but for that.
		skips: boolean,
		-- Whether the camera has to stay where the world was drawn (edged).
		bound: boolean,
		-- For as long as a core lands or starts: the map from far up.
		overview: any,
		-- The place that is made ready to be seen (Stage.prepare), and what places were shown with that nobody looks at any more (leaves).
		next: Ready.Ready?,
		old: { { view: WorldView.WorldView, list: any } },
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
	local self: any = {
		assets = assets,
		list = list,
		rig = CameraRig.new(camera, parent),
		sprites = nil :: SpriteFrame.SpriteFrame?,
		view = nil :: WorldView.WorldView?,
		images = WorldView.pictures(assets),
		fogs = nil :: any,
		bolts = nil :: any,
		rows = nil :: any,
		parent = parent,
		scale = 4,
		heard = nil :: any,
		appearances = nil :: any,
		nameStyles = nil :: any,
		skins = nil :: any,
		paints = nil :: any,
		paintsOf = 0,
		rests = false,
		ticks = 0,
		x = 0,
		y = 0,
		width = 0,
		last = { renderer = nil, world = nil, x = 0, y = 0, width = 0, height = 0, margin = 0 } :: Drawn,
		pace = nil,
		cost = 0,
		shakeX = 0,
		shakeY = 0,
		unit = nil,
		unitAhead = Glides.Ahead.new(),
		playerAhead = Glides.Ahead.new(),
		eyeX = 0,
		eyeY = 0,
		since = 0,
		shown = -1,
		advanced = -1,
		took = 0,
		showing = false,
		behind = 0,
		stands = false,
		fogged = 0,
		hid = false,
		away = false,
		skips = false,
		bound = false,
		overview = nil :: any,
		next = nil :: Ready.Ready?,
		old = {},
	}
	self.glides = Glides.new(function(entity: any): any
		if entity == self.unit then
			return self.unitAhead
		end
		return if entity == Vars.player then self.playerAhead else nil
	end)
	-- The fog's image is made anew in every sixth picture, so in the others nobody draws what goes into it.
	self.fogs = function(frameBuffer: any): boolean
		return self.images:stands(frameBuffer)
	end
	self.bolts = function(kind: any): any
		local view = self.view
		return if view ~= nil then view.bolts:of(kind) else nil
	end
	self.rows = function(build: any, layer: number): (number, number)
		local view = self.view
		if view == nil then
			return 0, 0
		end
		return view.rows:of(build, layer)
	end
	return setmetatable(self, Stage) :: any
end

-- A new game has begun, and the loading screen is still there: a core that lands in it is seen from far up at once.
function Stage.begins(self: Stage)
	if not Core.settings:getBool("skipcoreanimation") and not Vars.state.rules.pvp then
		self.overview = self.overview or Overview.new()
		self.overview:begin()
	end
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
	self.showing = false
	clean(self.list)
end

-- Has the camera see nothing of the world, whose sprites all stay as they are, or, in the same frame, what it saw last. For Roblox a sprite out of
-- its sight costs nothing, and none has to be moved for it.
function Stage.turnAway(self: Stage, away: boolean)
	local view, eye = self.view, self.glides.eye
	if self.away == away or view == nil then
		return
	end
	self.away, view.backend.seen = away, not away
	if away then
		self.rig:away()
	elseif eye.height ~= 0 then
		self.rig:look(eye.x + self.shakeX, eye.y + self.shakeY, eye.height)
	end
end

-- Gives a list all that the world is drawn into it with. view: what shows it, once there is one.
local function furnish(list: any, view: WorldView.WorldView?)
	if list.board == nil then
		-- Not the one from before a menu, which has missed what happened.
		list.board = Board.new()
	end
	local pictures = list.pictures or Pictures.new()
	list.pictures = pictures
	pictures.strides, pictures.bodies, pictures.wholes, list.bursts, list.spills = nil, nil, nil, nil, nil
	if view ~= nil then
		view.strides:begin()
		view.bodies:begin()
		view.wholes:begin()
		pictures.strides, pictures.bodies, pictures.wholes = view.strides, view.bodies, view.wholes
		list.bursts, list.spills = view.bursts, view.spills
	end
	list.lasers = list.lasers or Lasers.new()
	list.filed = Stage.FILES
	-- The rows of items are those of the view on the screen (draw): in a place that is made ready, each item is drawn by itself.
	Conveyor.rows = nil
end

-- Whether there is something behind the world that goes with the camera, or slower than the world does, or a core lands or starts,
-- whose size and clouds are the camera's. It is right only where it was drawn.
local function edged(): boolean
	local rules = Vars.state.rules
	return rules.backgroundTexture ~= nil
		or rules.planetBackground ~= nil
		or rules.customBackgroundCallback ~= nil
		or Vars.renderer.landTime > 0
end

-- How far apart two places have to be to stand side by side, in world units: what is drawn in one reaches out of it.
local APART = 80

local function touch(a: Ready.Spot, x: number, y: number, width: number, height: number): boolean
	return math.abs(a.x - x) < (a.width + width) / 2 + APART and math.abs(a.y - y) < (a.height + height) / 2 + APART
end

-- Has another place of the world made ready, one piece in each of the game's frames that doesn't draw (Ready), or none any more. Another one than
-- before takes its place. Returns false if it can't be: where it is too near to what is on the screen, its sprites would be seen there.
function Stage.prepare(self: Stage, spot: Ready.Spot?): boolean
	local next, tiles = self.next, Vars.world.tiles
	if next ~= nil then
		local old = next.spot
		if
			spot ~= nil
			and next.tiles == tiles
			and old.name == spot.name
			and old.x == spot.x
			and old.y == spot.y
			and old.width == spot.width
			and old.height == spot.height
		then
			return true
		end
		self.next, Horizon.beside = nil, nil
		table.insert(self.old, { view = next.view, list = next.list })
	end
	if spot == nil then
		return false
	end
	local last, much = self.last, Space.exceeds(spot.width, spot.height)
	if
		self.view == nil
		or last.world ~= tiles
		or much > 1
		or edged()
		or touch(spot, last.x, last.y, last.width, last.height)
	then
		return false
	end
	local list = DrawList.new()
	list:begin()
	self.next = Ready.new(spot, (self.view :: WorldView.WorldView):beside(), list, furnish)
	-- What is there goes on as if it was seen, and the server says what is on its belts.
	local wide, high = spot.width / 2 + FarBuildings.MARGIN, spot.height / 2 + FarBuildings.MARGIN
	Horizon.beside = { spot.x - wide, spot.x + wide, spot.y - high, spot.y + high }
	return true
end

-- Lets go of some sprites of a place that nobody looks at any more, if there is one. As long as they stand, Roblox sorts them with those that are seen, which
-- cost 1.5 ms of each frame, and all at once they were one of 50 to 75 ms.
local function leaves(self: Stage): boolean
	local old = self.old[1]
	if old == nil then
		return false
	elseif old.view:release(Stage.GOES) then
		table.remove(self.old, 1)
		clean(old.list)
		local isAlone = #self.old == 0 and self.next == nil
		old.view:leave(old.list, if isAlone then self.view else nil)
	end
	return true
end

-- Makes a piece of the next place, if there is one, once what was left is gone. For a frame in which nothing of the world is drawn.
function Stage.piece(self: Stage)
	local next = self.next
	if leaves(self) then
		return
	elseif next ~= nil and not next.whole and next.tiles == Vars.world.tiles then
		next:piece()
	end
end

-- Whether a place is there, all of it, for the camera to turn to.
function Stage.ready(self: Stage, name: string): boolean
	local next = self.next
	return next ~= nil and next.whole and next.spot.name == name and next.tiles == Vars.world.tiles
end

-- Has the next frame show the place that is ready. The camera has to be put there before that. What was on the screen goes piece by piece (Stage.piece).
function Stage.swap(self: Stage)
	local next, view, last = self.next, self.view, self.last
	if next == nil or view == nil then
		return
	end
	local list = self.list
	self.view, self.list, self.next = next.view, next.list, nil
	Horizon.beside = nil
	next.view:makes(nil)
	next.view.backend.seen, view.backend.seen = not self.away, false
	next.list:begin()
	Core.batch = next.list
	local x, y, width = next.spot.x, next.spot.y, next.spot.width
	table.insert(self.old, { view = view, list = list })
	-- It is drawn at once.
	last.renderer, self.rests, self.stands = nil, false, false
	-- The camera is there at once, and didn't fly: nothing around the view is drawn for it to go on.
	self.x, self.y, self.width = x, y, width
end

-- Whether the world was drawn as a whole for what the camera sees.
function Stage.whole(self: Stage): boolean
	local view, last = self.view, self.last
	return view ~= nil and view.settled and last.renderer ~= nil and last.world == Vars.world.tiles
end

-- Whether a dialog is over the world that lets nothing through, and nothing was drawn into the list that has to go somewhere.
local function hidden(self: Stage, renderer: any): boolean
	local list, last = self.list, self.last
	return Stage.RESTS
		and self.view ~= nil
		and last.renderer == renderer
		and last.world == Vars.world.tiles
		and list.records == 0
		and list.numRequests == 0
		and renderer.landTime <= 0
		and Behind.hides()
end

-- Whether a dialog is over the world that this frame doesn't have to draw it behind. Wherever the camera goes meanwhile, what is shown stays.
local function stands(self: Stage, renderer: any): boolean
	local view, list, camera, last = self.view, self.list, Core.camera, self.last
	return Stage.RESTS
		and self.stands
		and self.behind > 0
		and self.ticks < self.behind
		and last.renderer == renderer
		and last.world == Vars.world.tiles
		and view ~= nil
		-- One that is never drawn again has to be whole.
		and (view.settled or self.behind ~= math.huge)
		and list.records == 0
		and list.numRequests == 0
		-- The window is as large as it was.
		and math.abs(camera.width / camera.height - last.width / last.height) < 1e-3
		and renderer.landTime <= 0
end

-- Whether this frame can go without drawing the world: the last one drew it, and the camera, which is where this one has it, sees nothing
-- that wasn't drawn then.
local function canRest(self: Stage, renderer: any): boolean
	local view, list, camera, last = self.view, self.list, Core.camera, self.last
	local opens = Behind.opens()
	return Stage.RESTS
		and not self.stands
		and not self.hid
		and self.behind == 0
		and (not self.rests or self.ticks < math.max(opens, Behind.leaves(), Slow.waits()))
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
		and (opens > 0 or not Turns.pressed())
end

-- Draws the fog's pictures (FogRenderer) by themselves, for a map that shows them while the world stands.
local function drawFog(self: Stage, renderer: any)
	local view, list = self.view, self.list
	local waits = Behind.fog()
	if waits == nil or view == nil or view.hidden then
		return
	end
	self.fogged += Time.delta
	if self.fogged < waits then
		return
	end
	self.fogged = 0
	self.images:anew()
	FogRenderer.stands = nil
	Draw.reset()
	Draw.proj(Core.camera)
	local ok, fault = xpcall(renderer.fog.drawFog, debug.traceback, renderer.fog)
	Draw.reset()
	FogRenderer.stands = self.fogs
	list:finish()
	if ok then
		view:buffers(list)
	end
	list:begin()
	if not ok then
		error(fault, 0)
	end
end

-- What renderer.draw is in Stage.game: it draws the world, or has it rest.
local function draw(self: Stage, renderer: any)
	local camera, last = Core.camera, self.last
	local much = Space.exceeds(camera.width, camera.height)
	if much > 1 then
		-- A core that lands comes from farther up than Roblox can show. It is as large on the screen from anywhere, and so are its flames
		-- and the clouds: only the map, a dot below it then, is larger than it would be.
		camera.width /= much
		camera.height /= much
		renderer.camerascale *= much
	end
	if renderer.landTime > 0 then
		self.overview = self.overview or Overview.new()
		self.overview:frame(renderer)
	elseif self.overview ~= nil then
		-- One that starts leaves the camera far up, for as long as the next sector takes to begin.
		if self.overview:left(renderer) then
			self.overview:frame(renderer)
		else
			self.overview:finish(renderer)
			self.overview = nil
		end
	end
	local x, y = camera.position.x, camera.position.y
	self.ticks += Time.delta
	self.behind = Behind.waits()
	local hides = hidden(self, renderer)
	self:turnAway(hides)
	self.hid = self.hid or hides
	-- What waits for a picture (Turns) has its turn as often as if there was one.
	self.skips = hides and self.ticks >= self.behind
	if self.skips then
		self.ticks = 0
	end
	if hides or stands(self, renderer) then
		self.rests = true
		self.x, self.y, self.width = x, y, camera.width
		camera:update()
		drawFog(self, renderer)
		return
	end
	self.fogged = 0
	if canRest(self, renderer) then
		self.rests = true
		self.x, self.y, self.width = x, y, camera.width
		camera:update()
		return
	end
	self.rests, self.stands, self.hid = false, self.behind > 0, false
	-- Of a world that a page of the place's own dims, which has no dialog, all is drawn.
	Reach.plain = self.stands and Behind.cover() ~= nil
	-- It may have come unexpected.
	FarUnits.settle()
	Slow.pictured()
	-- As far as it will go until the next frame, and as far again. Drawing so much more costs less than drawing it again, up to
	-- a quarter of the view's height.
	local far = (math.max(math.abs(x - self.x), math.abs(y - self.y)) + math.max(0, camera.width - self.width) / 2) * 2
	local waits = math.max(Slow.waits(), Behind.leaves())
	if waits > 0 then
		-- For as many of the game's frames as the world waits then.
		far = math.min(far * math.max(1, math.ceil(waits / Time.delta) / 2), camera.height / 4)
	end
	if self.pace ~= nil and self.pace.sliced then
		-- The camera goes on for longer until the world is drawn again: for two of the game's frames, and as long as they take.
		far = math.min(far * 1.5, camera.height / 4)
	end
	last.margin = if far > camera.height / 4 or edged() then 0 else far
	local forget = if self.pace ~= nil then self.pace.forget else nil
	if last.world ~= Vars.world.tiles and forget ~= nil then
		forget(self.pace)
	end
	last.renderer, last.world = renderer, Vars.world.tiles
	last.x, last.y, last.width, last.height = x, y, camera.width, camera.height
	self.x, self.y, self.width = x, y, camera.width
	furnish(self.list, self.view)
	FogRenderer.stands = self.fogs
	BasicBulletType.joined = self.bolts
	Conveyor.rows = if self.view ~= nil and self.view.rows:asks() then self.rows else nil
	-- What changes as it is drawn changes by what went by since it was.
	local ticks = Time.delta
	Time.delta, camera.margin = self.ticks, last.margin
	self.ticks = 0
	local ok, fault = xpcall(getmetatable(renderer).draw, debug.traceback, renderer)
	Time.delta, camera.margin = ticks, 0
	Reach.plain = false
	if not ok then
		error(fault, 0)
	end
end

-- The game has its places as of its frame's beginning.
local function aim(self: Stage)
	local pace, camera = self.pace, Core.camera
	local at, now = 0, 0
	if pace ~= nil then
		at, now = pace.clock, pace.time
	else
		at = self.since + Core.graphics:getDeltaTime()
		now = at
	end
	local x, y = camera.position.x, camera.position.y
	local moveX, moveY = x - self.eyeX, y - self.eyeY
	self.eyeX, self.eyeY = x, y

	local player = Vars.player
	local unit = if player ~= nil and not player:dead() then player.unit else nil
	local ahead, along, went = self.unitAhead, self.playerAhead, at - self.since
	self.since = at
	local FAR = Glides.far(went)
	if unit ~= self.unit then
		self.unit = unit
		ahead:forget()
		along:forget()
	end
	if unit == nil then
		if player ~= nil then
			along:set(player.x, player.y, 0, 0, at, now)
		end
		self.glides:aim(at, now, x, y, camera.height, nil)
		return
	end
	-- A camera that went more as the unit did than it stood goes along with it.
	local unitX, unitY = unit.x - ahead.x, unit.y - ahead.y
	local follows = ahead.known
		and (moveX - unitX) ^ 2 + (moveY - unitY) ^ 2 <= moveX * moveX + moveY * moveY
		and unitX * unitX + unitY * unitY <= FAR * FAR
	local vx, vy = 0, 0
	if Vars.state:isPaused() then
		vx, vy = 0, 0
	elseif unit:isFlying() then
		vx, vy = unit.vel.x * 60, unit.vel.y * 60
	elseif ahead.known and went > 0 then
		-- One on the ground may stand before a wall, however fast it means to go.
		vx, vy = (unit.x - ahead.x) / went, (unit.y - ahead.y) / went
		if math.abs(vx * went) > FAR or math.abs(vy * went) > FAR then
			vx, vy = 0, 0
		end
	end
	ahead:set(unit.x, unit.y, vx, vy, at, now)
	along:set(player.x, player.y, vx, vy, at, now)
	self.glides:aim(at, now, x, y, camera.height, if follows then ahead else nil)
end

-- A frame of the screen's, so many seconds after the last, at a time. It touches nothing of the game's, whose frame may be under
-- way, and reads nothing of it either.
function Stage.between(self: Stage, seconds: number, at: number)
	Detail.frame(seconds)
	local pace = self.pace
	local typical, apart = if pace ~= nil then pace.typical else nil, if pace ~= nil then pace.apart else nil
	Load.frame(seconds, apart)
	if typical ~= nil and apart ~= nil and apart > 0 then
		if pace ~= nil and pace.cost ~= nil and pace.cost ~= self.cost then
			self.cost = pace.cost
			Slow.cost(not self.rests, pace.cost)
		end
		Slow.frame(seconds, typical, apart)
		Rough.frame(seconds, typical / apart, apart)
		Longer.frame(apart)
		Ease.frame(seconds, typical, apart)
		Turrets.late = Longer.longest() == Longer.LONGEST or Load.level >= Stage.LATE
		OverlayRenderer.apart = if Load.level >= Stage.LATE then Stage.MARKS_LATE else Stage.MARKS
		if pace ~= nil and pace.longest ~= nil then
			pace.longest = Longer.longest()
		end
	end
	local view, glides = self.view, self.glides
	if view == nil or view.hidden or self.showing or self.away or glides.eye.height == 0 then
		return
	elseif self.stands and self.shown ~= at then
		-- Behind a dialog it goes on when it is drawn.
		return
	end
	local eye = glides.eye
	local x, y, height = eye.x, eye.y, eye.height
	if self.shown ~= at then
		if self.advanced ~= at then
			glides:advance(at, seconds)
			self.advanced = at
		end
		view:glide(glides.x, glides.y)
	end
	if self.bound then
		glides:put(x, y, height, at)
		return
	end
	self.rig:look(eye.x + self.shakeX, eye.y + self.shakeY, eye.height)
end

export type Seen = { x: number, y: number, height: number }

-- What the player sees now, or nil if the game's camera is just there.
function Stage.sees(self: Stage): Seen?
	local eye, camera = self.glides.eye, Core.camera
	if self.pace == nil or eye.height == 0 or self.view == nil or self.view.hidden then
		return nil
	end
	local at = camera.position
	if eye.x == at.x and eye.y == at.y and eye.height == camera.height then
		return nil
	end
	return { x = eye.x, y = eye.y, height = eye.height }
end

-- Runs what goes by the camera with what the player saw then, as a click: it means what was under it. As far as that moves the
-- camera, the game's goes.
function Stage.through(_self: Stage, seen: Seen, run: () -> ())
	local camera = Core.camera
	local position = camera.position
	local x, y, width, height = position.x, position.y, camera.width, camera.height
	if height <= 0 then
		run()
		return
	end
	position:set(seen.x, seen.y)
	local fromX, fromY = position.x, position.y
	camera.width, camera.height = width * seen.height / height, seen.height
	camera:update()
	local ok, fault = xpcall(run :: () -> any, debug.traceback)
	position:set(x + (position.x - fromX), y + (position.y - fromY))
	camera.width, camera.height = width, height
	camera:update()
	if not ok then
		error(fault, 0)
	end
end

-- Where a picture can wait while it is worked out: the frames of the screen go on with the one before it. Then, as it is laid down, where all of it is by
-- now.
local function slicesOf(self: Stage): WorldView.Slices
	return {
		wait = function(name: string?)
			self.showing = false
			Breaks.slice(name)
			self.showing = true
		end,
		places = function(): ({ number }?, { number }?)
			local pace, glides = self.pace :: any, self.glides
			if self.advanced ~= pace.time then
				-- Nothing has moved in this frame of the screen's yet.
				glides:advance(pace.time, pace.seconds)
				self.advanced = pace.time
			end
			self.shown = pace.time
			return glides.x, glides.y
		end,
	}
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
		if self.skins ~= nil and self.paints == nil then
			self.paints = Paints.new(self.skins, Cells.reader(view.sources), Cells.make)
		end
		self.appearances = if Vars.netClient ~= nil
			then Appearances.listen(Vars.netClient, self.nameStyles, self.paints)
			else nil
		if Vars.netClient ~= nil then
			OwnerCampaign.listen(Vars.netClient)
			Watching.listen(Vars.netClient)
		end
	end
	if self.paints ~= nil and self.paintsOf ~= self.assets.version then
		self.paintsOf = self.assets.version
		self.paints:retry()
	end
	if self.appearances ~= nil then
		self.appearances:update()
	end
	local renderer = Vars.renderer
	local camera, glides = Core.camera, self.glides
	local menu = Vars.state:isMenu()
	self.rests = self.rests and not menu
	if not menu then
		aim(self)
	end
	-- With pixelate, something else than draw has the camera.
	if renderer.pixelate or menu then
		if self.overview ~= nil then
			self.overview:finish(renderer)
			self.overview = nil
		end
		self.rests, self.ticks, self.last.renderer = false, 0, nil
		self.stands, self.behind = false, 0
		self:turnAway(false)
		self.skips = false
		self.x, self.y = camera.position.x, camera.position.y
		list.board, list.pictures, list.bursts, list.lasers, list.filed = nil, nil, nil, nil, false
		list.spills, BasicBulletType.joined, Conveyor.rows = nil, nil, nil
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
	-- What waits for the world to be drawn has its turns too while that waits for longer (Behind).
	-- A slow client's world waits for a known time (Slow): the frame that draws it is one of those too.
	local waits = Slow.waits()
	Turns.draws = self.rests and (not Turns.draws or (waits > 0 and self.ticks + Time.delta >= waits))
	Turns.next(self.rests and not self.skips, self.ticks, Time.delta, math.max(self.behind, waits))
	if not Vars.state:isMenu() then
		-- The renderer has changed how much is seen, may have moved the camera, and has shaken what draws.
		glides:look(camera.position.x, camera.position.y, camera.height)
		self.shakeX, self.shakeY = self.x - camera.position.x, self.y - camera.position.y
	end
	local whole = true
	if not self.rests then
		Breaks.slice()
		list:finish()
		if not Vars.state:isMenu() then
			view:ready(list, self.last.margin, Breaks.slice)
			-- A world's first pictures are its longest.
			Breaks.rest(true)
		end
		-- From here on it is shown: all at once, or worked out in slices first if that takes longer than one. What the player pressed is seen as soon
		-- as it can be, and what goes along with the camera is right only where it was drawn.
		local pace = self.pace
		whole = not WorldView.LATER
			or pace == nil
			or pace.hurries ~= nil
			or Vars.state:isMenu()
			or renderer.overview ~= nil
			or self.bound
			or edged()
			or Breaks.fits(self.took)
		Breaks.slice(if whole then "the world" else nil)
	end
	self.showing = true
	if not self.rests then
		if Vars.state:isMenu() then
			view:hide(list)
			glides:clear()
			self.unit = nil
		else
			-- Where it is in this frame of the screen's, so that nothing has to move once more.
			local now, seconds = self.since, Core.graphics:getDeltaTime()
			if self.pace ~= nil then
				now, seconds = self.pace.time, self.pace.seconds
			end
			glides:advance(now, seconds)
			glides:adopt(list, now)
			self.shown, self.advanced = if whole then now else -1, now
			view.slow = self.pace ~= nil and self.pace.sliced
			view.calm = renderer.overview ~= nil
			local began, waited = os.clock(), Breaks.gone()
			local slices = if whole then nil else slicesOf(self)
			local seen = view:show(list, Core.graphics:getWidth(), self.last.margin, slices)
			self.took += (os.clock() - began - (Breaks.gone() - waited) - self.took) / TOOK
			if self.shown == -1 then
				-- It was shown at once after all.
				self.shown = now
			end
			self.bound = self.pace ~= nil and edged()
			if seen ~= nil and self.bound then
				glides:put(camera.position.x, camera.position.y, camera.height, now)
				self.rig:look(seen.x, seen.y, seen.height)
			end
		end
		list:begin()
	end
	self.showing = false
	if self.rests then
		self:piece()
	end
	if self.pace == nil then
		self:between(Core.graphics:getDeltaTime(), self.since)
	end
end

return Stage
