--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface: what the game's scene draws, each frame, in a draw list of its own, and the sprites on the screen that
-- show it. Upstream draws both the world and the interface into one batch. Here the world's list is Stage's.
--
-- Once the game is loaded, each fragment and each dialog is a pane (src/view/Panes): a list of its own, with sprites of its own in
-- a layer of the backend's. One that shows what it did costs nothing here. What draws beside the scene is in the list that is the
-- whole interface's before.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local Behind = require("./Behind")
local Breaks = require("./Breaks")
local Charts = require("./render/Charts")
local Ease = require("./Ease")
local Images = require("./render/Images")
local Prints = require("./render/Prints")
local Scene = require("./render/Scene")
local ScreenBackend = require("./render/ScreenBackend")
local ScreenDots = require("./render/ScreenDots")
local ScreenMarks = require("./render/ScreenMarks")
local ScreenSlide = require("./render/ScreenSlide")
local Sheets = require("./render/Sheets")
local SpriteFrame = require("./render/SpriteFrame")
local Turns = require("./Turns")
local Whites = require("./render/Whites")
local clean = require("./clean")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local arc = core:WaitForChild("arc")
local CacheLayer = require(core:WaitForChild("graphics"):WaitForChild("CacheLayer")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Events = require(arc:WaitForChild("Events")) :: any
local EventType = require(core:WaitForChild("game"):WaitForChild("EventType")) :: any
local Draw = require(arc:WaitForChild("graphics"):WaitForChild("g2d"):WaitForChild("Draw")) :: any
local Dialog = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("Dialog")) :: any
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local HostFonts = require(rodustry:WaitForChild("view"):WaitForChild("HostFonts")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local Panes = require(rodustry:WaitForChild("view"):WaitForChild("Panes")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any

local Screen = {}
Screen.__index = Screen

-- The width of the cells that sprites are asked in whether they touch (Levels), in pixels.
local CELL = 32
-- How long, in seconds, the interface stands while nobody touches it and nothing in it moves: its bars, numbers and the
-- minimap's dots change too little for more. It has 30 frames a second at most, and every other one of the game's.
local STANDS = 1 / 30
-- How long after it was held or scrolled a list may still slide.
local SETTLES = 1
-- How long the small map stands, in seconds, while the camera does and while it moves.
local MAP_STANDS, MAP_MOVES = 1 / 7, 1 / 15
-- How far the camera may be from where it was for the small map to stand, in world units: about a pixel of it. In a fight the player's
-- unit is pushed about, and the camera with it. It stands once the camera was within that for as long as MAP_SETTLES.
local MAP_SHAKES = 4
-- How long the map of the planets rests between two frames, in seconds, while the player leaves it as it is: a planet turns by less than a
-- pixel in that time. And while another dialog lies over it.
local MAP_RESTS, MAP_UNDER = 1 / 15, 1
-- By how much its camera, its zoom or its lines' alpha change in a frame while they still move.
local MAP_MOVED = 1e-3
-- And for how long after that it still has every frame, in seconds: not all of them draw the interface.
local MAP_SETTLES = 1 / 4
-- The same at each step of a client that has much to do (Ease), and how long a pane that shows the same waits at most and one whose numbers
-- run at least. What the player does has all of it as soon as ever, and for BRISK seconds after that.
type Eased = { stands: number, mapStands: number, mapMoves: number, longest: number, tells: number }
local EASED: { Eased } = {
	{ stands = 1 / 15, mapStands = 1 / 5, mapMoves = 1 / 12, longest = 1 / 3, tells = 1 / 6 },
	{ stands = 1 / 10, mapStands = 1 / 4, mapMoves = 1 / 10, longest = 1 / 2, tells = 1 / 4 },
}
local BRISK = 1 / 2
-- How long a dialog waits that shows the same again and that nobody does anything to, in seconds.
local DIALOG_STANDS = 1 / 10
-- How many layers that no pane has any more are kept, each for what it showed: a dialog that opens once more finds all of it made. They are off, and so cost
-- Roblox nothing. A dialog that has none makes its own, or once there are this many has the one that was left longest ago.
local SPARES = 10
-- How many sprites of layers that are over go in a frame: 200 took Roblox up to 12 ms.
local GOES = 45
-- What a layer hasn't shown lately goes too, once it has shown the same for so long, in seconds, but for so many. Roblox lays out what is hidden with the
-- rest, and a layer has had several dialogs, or all of a long list that was scrolled.
local CALMS, LEAVES = 1, 60

-- What a pane is shown with. dots: the small map's units, once there were some. marks: the places on it that are under attack.
type Layer = {
	backend: ScreenBackend.ScreenBackend,
	sprites: SpriteFrame.SpriteFrame,
	dots: ScreenDots.ScreenDots?,
	marks: ScreenMarks.ScreenMarks?,
	slides: { ScreenSlide.ScreenSlide },
	-- What it was shown for last, how long ago that was, in seconds, and whether what it doesn't show is gone since.
	element: any,
	calm: number,
	trimmed: boolean,
}

export type Screen = typeof(setmetatable(
	{} :: {
		list: any,
		sprites: SpriteFrame.SpriteFrame,
		options: SpriteFrame.Options,
		-- Whether a world was left since the last frame.
		left: boolean,
		-- Whether the list had anything in the last frame.
		filled: boolean,
		-- What shows a picture that will never come again (frame's passes), and the layers that are over, whose sprites go by and by.
		passing: Layer?,
		over: { Layer },
		panes: any,
		-- What stands in for a dialog that another one is over: how large it is and by which style's black, and whose view it is now, with that
		-- one's own.
		shade: Layer?,
		shaded: any,
		covered: { pane: any, view: Layer }?,
		-- Those that no pane has, the one that was left last at the end.
		spares: { Layer },
		-- The screen's size in the last frame, in pixels.
		width: number,
		height: number,
		-- What the pointer was on in the world: a building's id, or, below 0, what the ground there is, if it has something to take.
		pointed: number,
		-- Where the camera was.
		cameraX: number,
		-- Where the small map takes it to be, and when that was somewhere else.
		mapX: number,
		mapY: number,
		mapMoved: number,
		cameraY: number,
		-- Where the camera of the planets' map was, with its zoom and its lines' alpha.
		orbit: { number },
		-- For how long it still counts as moving.
		orbits: number,
		scenes: Scene.Scene,
		backend: ScreenBackend.ScreenBackend,
		charts: Charts.Charts?,
		sheets: Sheets.Sheets?,
		-- The white images of the units on the maps, and how many there were in the last frame.
		whites: Whites.Whites?,
		whitesMade: number,
		assets: Assets.Assets,
		version: number,
		-- What went by since its last frame: in seconds, and in ticks (Time.delta).
		seconds: number,
		ticks: number,
		-- Whether it stood in the last one of the game's frames.
		stood: boolean,
		-- Whether the world rested in that.
		rested: boolean,
		-- Where the mouse was, and how long what was held may still slide.
		mouseX: number,
		mouseY: number,
		settles: number,
		-- How long ago the player did something, the step of Ease that it is at, and whether something on the screen goes with the world.
		calm: number,
		ease: number,
		follows: boolean,
		-- What the player's unit had left, and whether the core was under attack, as the panes were last acted.
		health: number,
		attacked: boolean,
		told: string,
	},
	Screen
))

-- parent: the player's PlayerGui. images: Stage's, for what is drawn into buffers, there and here, and for pixels made as
-- the game runs (the minimap). Without them neither shows.
function Screen.new(assets: Assets.Assets, parent: Instance, images: Images.Images?): Screen
	local backend = ScreenBackend.new(assets, parent)
	local list = DrawList.new()
	list:begin()
	-- The editor's floor, and its buildings and the menu.
	local room = Prints.room()
	local sources = if images ~= nil then images.sources else nil
	local charts = if sources ~= nil
		then Charts.new(assets, sources, function(): any
			return CacheLayer.walls
		end, function(): (number, number)
			return Vars.world:width(), Vars.world:height()
		end, task.wait :: any, room)
		else nil
	local sheets = if sources ~= nil then Sheets.new(assets, sources, task.wait :: any, room) else nil
	local scenes = Scene.new(assets, task.wait :: any)
	-- A map of the planets that was open once is there at once for a minute, for some 18 MB of 80, unless the world goes (spare).
	scenes.keeps = 3600
	local whites = if sources ~= nil then Whites.new(sources) else nil
	local options: SpriteFrame.Options = {
		find = HostFonts.find,
		cell = CELL,
		images = images :: any,
		charts = charts :: any,
		sheets = sheets :: any,
		rest = Breaks.rest,
		scenes = scenes :: any,
		whites = whites :: any,
	}
	local self: Screen = setmetatable({
		list = list,
		left = false,
		scenes = scenes,
		sprites = SpriteFrame.new(backend :: any, options),
		options = options,
		filled = false,
		passing = nil :: Layer?,
		over = {},
		panes = Panes.new(),
		shade = nil :: Layer?,
		shaded = nil :: any,
		covered = nil :: any,
		spares = {},
		width = 0,
		height = 0,
		pointed = 0,
		cameraX = 0,
		mapX = 0,
		mapY = 0,
		mapMoved = -math.huge,
		cameraY = 0,
		orbit = { 0, 0, 0, 0, 0 },
		orbits = 0,
		backend = backend,
		charts = charts,
		sheets = sheets,
		whites = whites,
		whitesMade = 0,
		assets = assets,
		version = assets.version,
		seconds = 0,
		ticks = 0,
		stood = false,
		rested = false,
		mouseX = 0,
		mouseY = 0,
		settles = 0,
		calm = 0,
		ease = 0,
		follows = false,
		health = 0,
		attacked = false,
		told = "",
	}, Screen)
	Events.on(EventType.ResetEvent, function()
		scenes:spare()
		self.left = true
	end)
	return self
end

-- Runs what draws into the interface's list apart from a frame, as the menu's world does while the interface is made: it
-- comes first in the next frame's. Core.batch is the interface's as it draws, and what it was afterwards.
function Screen.into(self: Screen, run: () -> ())
	local before = Core.batch
	Core.batch = self.list
	local ok, err = xpcall(run :: () -> any, debug.traceback)
	Core.batch = before
	if not ok then
		error(err, 0)
	end
end

-- Whether a dialog is up, or whatever else has the keyboard.
local function opened(): boolean
	local scene = Core.scene
	return scene:getKeyboardFocus() ~= nil or scene:getDialog() ~= nil
end

-- Whether the player does something with the interface: something was pressed in this frame, a finger is on it, or a field is written in. In a dialog
-- that is something held as well, or what is drawn anew by itself.
local function touched(self: any): boolean
	local scene = Core.scene
	if Turns.pressed() or scene.touchFocuses.size > 0 then
		return true
	elseif not opened() then
		return false
	end
	local focus = scene:getKeyboardFocus()
	return (focus ~= nil and not Obj.instanceOf(focus, Dialog))
		or Core.input:getKeyboard().pressed.size > 0
		or self.panes:works()
end

-- Whether something in the interface moves under the pointer: the mouse over it, or what was held or scrolled a moment ago.
local function lively(self: any, seconds: number): boolean
	local input, scene = Core.input, Core.scene
	local x, y = input:mouseX(), input:mouseY()
	local over = scene:hasMouse()
	if scene.touchFocuses.size > 0 or (over and input:getKeyboard().axes.size > 0) then
		self.settles = SETTLES
	else
		self.settles -= seconds
	end
	local moved = x ~= self.mouseX or y ~= self.mouseY
	self.mouseX, self.mouseY = x, y
	return (moved and over) or self.settles > 0
end

-- What the pointer is on is told above the blocks to build.
local function point(self: any)
	local input = Core.input
	local tile = Vars.world:tileWorld(input:mouseWorldX(), input:mouseWorldY())
	local pointed = 0
	if tile ~= nil then
		pointed = if tile.build ~= nil
			then tile.build.id
			elseif tile:displayable() then -1 - tile:floorID() - tile:overlayID() * 65536
			else 0
	end
	if pointed ~= self.pointed then
		self.pointed = pointed
		self.panes:hurry(Vars.ui.hudfrag.blockfrag.toggler, 0)
	end
end

-- What stands at a place in the world, as a building's options, moves on the screen with the camera, and so does the part of the map
-- that the small one shows. Without that, the units on it move by less than a pixel in that time.
local function follow(self: any)
	local at, input = Core.camera.position, Vars.control.input
	local still = at.x == self.cameraX and at.y == self.cameraY
	local eased = EASED[self.ease]
	local mapStands = if eased ~= nil then eased.mapStands else MAP_STANDS
	local mapMoves = if eased ~= nil then eased.mapMoves else MAP_MOVES
	self.follows = false
	for _, pane in self.panes.panes do
		if pane.element.name == "minimap/position" then
			local now = self.panes.clock
			if math.abs(at.x - self.mapX) > MAP_SHAKES or math.abs(at.y - self.mapY) > MAP_SHAKES then
				self.mapX, self.mapY, self.mapMoved = at.x, at.y, now
			end
			self.panes:slow(pane.element, if now - self.mapMoved > MAP_SETTLES then mapStands else mapMoves)
			break
		end
	end
	-- On the map over the whole screen a unit moves by a pixel in that time. As a player drags or zooms it, it is drawn at once.
	local map = Vars.ui.minimapfrag
	if map ~= nil and map.shownField then
		self.panes:slow(map.elem, mapMoves)
	end
	self.cameraX, self.cameraY = at.x, at.y
	-- The options of a building, what is in it and a plan's options: they say when they are done with, which decides what a tap in
	-- the world does, and how long an item is held.
	local group = input.group
	if group then
		local children = group.children
		for i = 1, children.size do
			local element = children.items[i]
			if element.visibleField then
				self.follows = true
				self.panes:hurry(element, STANDS)
			end
		end
	end
	local over = input.uiGroup
	if over and not still then
		local children = over.children
		for i = 1, children.size do
			self.panes:hurry(children.items[i], STANDS)
		end
	end
end

-- The dialog that lies over all others, whatever has the keyboard.
local function topmost(): any
	local children = Core.scene.root.children
	for i = children.size, 1, -1 do
		local one = children.items[i]
		if one.visibleField and Obj.instanceOf(one, Dialog) then
			return one
		end
	end
	return nil
end

-- The map of the planets is the dearest dialog there is, and it always turns. So it has every frame only while the player turns it, it
-- goes to a sector or something of it fades.
local function turnPlanets(self: any, seconds: number)
	local dialog = if Vars.ui ~= nil then Vars.ui.planet else nil
	if dialog == nil or dialog.stage == nil then
		return
	end
	local state, was = dialog.state, self.orbit
	local at, top = state.camPos, dialog.sectorTop
	local moves = state.otherCamPos ~= nil
		or dialog.launching
		or dialog:showing()
		or math.abs(dialog.zoom - state.zoom) > MAP_MOVED
		or (top ~= nil and top.color.a < 1 - MAP_MOVED * 10)
	for n, value in { at.x, at.y, at.z, state.zoom, state.uiAlpha } do
		if math.abs(value - was[n]) > MAP_MOVED then
			moves = true
		end
		was[n] = value
	end
	self.orbits = if moves then MAP_SETTLES else self.orbits - seconds
	local under = topmost() ~= dialog
	self.panes:rest(dialog, if self.orbits > 0 then 0 elseif under then MAP_UNDER else MAP_RESTS)
end

-- What may not wait though the client has much to do: how the player's unit is, and warnings.
local function warn(self: any)
	local unit, hud = Vars.player.unit, Vars.ui.hudfrag
	local health = if unit ~= nil and not Vars.player:dead() then unit.health + unit.shield else 0
	local hurt = health ~= self.health
	self.health = health
	local attacked, told = hud.coreAttackTime > 0, if hud.showHudText then hud.hudText else ""
	local warned = attacked ~= self.attacked or told ~= self.told
	self.attacked, self.told = attacked, told
	if self.ease == 0 then
		return
	end
	local panes = self.panes
	for _, pane in panes.panes do
		local name = pane.element.name
		if name == "nearpoint" then
			panes:hurry(pane.element, Panes.LONG)
		elseif (hurt and name == "overlaymarker") or (warned and name == "coreinfo") then
			panes:hurry(pane.element, 0)
		end
	end
end

-- A layer that nothing will be shown in any more. It is off, and its sprites go by and by.
local function drop(self: any, layer: Layer)
	layer.backend:stack(false, 0)
	if layer.dots ~= nil then
		layer.dots:leave()
	end
	if layer.marks ~= nil then
		layer.marks:leave()
	end
	table.insert(self.over, layer)
end

-- Lets go of some of what a layer had for something else. Those that stand say so.
local function trim(layer: Layer?, seconds: number, most: number): number
	if layer == nil or layer.trimmed then
		return most
	end
	layer.calm += seconds
	if layer.calm < CALMS or most <= 0 then
		return most
	end
	if layer.marks ~= nil then
		most = layer.marks:release(most)
	end
	local leaves = LEAVES // (1 + #layer.slides)
	most = layer.sprites:trim(most, leaves)
	for _, slide in layer.slides do
		if most > 0 then
			most = slide.own:trim(most, leaves)
		end
	end
	layer.trimmed = most > 0
	return most
end

-- Lets go of some of what layers that are over had, and then of what the others don't show any more.
local function clear(self: any, seconds: number)
	local over, most = self.over, GOES
	while #over > 0 do
		local layer: Layer = over[1]
		if layer.dots ~= nil then
			most = layer.dots:release(most)
		end
		if layer.marks ~= nil then
			most = layer.marks:release(most)
		end
		for _, slide in layer.slides do
			most = slide.own:release(most)
		end
		most = layer.sprites:release(most)
		if most <= 0 then
			break
		end
		layer.sprites:destroy()
		for _, slide in layer.slides do
			slide.own:destroy()
		end
		layer.backend:destroyLayer()
		table.remove(over, 1)
	end
	-- Not of the spares: a dialog that has faded away showed next to nothing in the end, and what it had is for the next time.
	for _, pane in self.panes.panes do
		most = trim(pane.view, seconds, most)
	end
end

-- Whether one element most likely shows much of what another did: a question that is asked anew is another dialog with the same title each time, and so is
-- what tells of a button.
local function alike(a: any, b: any): boolean
	if getmetatable(a) ~= getmetatable(b) then
		return false
	end
	return not Obj.instanceOf(a, Dialog) or a.title.text == b.title.text
end

-- A layer for a pane: the one that it had before if that is still there, or one that a pane like it had, or else the one that was left longest ago, once
-- there are enough.
local function take(self: any, element: any): Layer?
	local spares, near = self.spares, nil :: number?
	for i, layer: Layer in spares do
		if layer.element == element then
			return table.remove(spares, i)
		elseif alike(layer.element, element) then
			near = i
		end
	end
	local at = near or if #spares >= SPARES then 1 else nil
	return if at ~= nil then table.remove(spares, at) else nil
end

-- frame, of the game's interface: not in every one of the game's frames. While it stands, what it last drew stays on the
-- screen. When its turn comes, Time.delta and the frame's length are those of all the frames since its last. rests: whether
-- the world is not drawn in this frame. If they take turns, the interface waits for one of those.
function Screen.turn(self: Screen, draw: () -> (), rests: boolean?)
	local graphics = Core.graphics
	local seconds, ticks = graphics.deltaTime, Time.delta
	clear(self, seconds)
	self.seconds += seconds
	self.ticks += ticks
	local turns = self.rested and not rests
	self.rested = rests == true
	local scene, panes = Core.scene, self.panes
	local moved = scene ~= nil and lively(self, seconds)
	self.calm = if moved or (scene ~= nil and touched(self)) then 0 else self.calm + seconds
	self.ease = if self.calm < BRISK or Vars.state:isMenu() then 0 else math.min(Ease.level(), #EASED)
	local eased = EASED[self.ease]
	local stands = if eased ~= nil and not self.follows then eased.stands else STANDS
	local due = self.seconds + seconds / 2 >= stands and self.stood and not turns
	if scene ~= nil then
		turnPlanets(self, seconds)
	end
	if
		not due
		and scene ~= nil
		and not moved
		and not panes:moves(scene.root)
		and not Vars.state:isMenu()
		and self.calm > 0
		-- A dialog is what the player looks at, so it has every frame unless the client has much to do.
		and (self.ease > 0 or not opened())
	then
		self.stood = true
		return
	end
	self.stood = false
	graphics.deltaTime, Time.delta = self.seconds, self.ticks
	self.seconds, self.ticks = 0, 0
	if scene ~= nil then
		scene.panes = panes
		-- A word that is a little too wide for its button gets smaller, and isn't broken (TextButton).
		scene.wholeWords = true
		panes.pressed, panes.lively = Turns.pressed(), moved
		panes:next(graphics.deltaTime, Time.delta)
		local playing = not Vars.state:isMenu()
		panes.longest = if not playing then Panes.SHORT elseif eased ~= nil then eased.longest else Panes.LONG
		panes.tells = if eased ~= nil then eased.tells else 0
		panes.eased = eased ~= nil
		panes.cover, panes.stands = Behind.cover(), DIALOG_STANDS
		-- A screen may be there without a world to look at.
		if playing and Core.camera ~= nil then
			follow(self)
			point(self)
			warn(self)
		end
	end
	self:frame(draw)
	graphics.deltaTime, Time.delta = seconds, ticks
end

-- Once a world was left: a layer that isn't seen has its images until something else is shown in it.
local function letGo(self: any)
	for _, pane in self.panes.panes do
		if pane.view ~= nil and not pane.seen then
			drop(self, pane.view)
			pane.view = nil
		end
	end
	for _, layer in self.spares do
		drop(self, layer)
	end
	table.clear(self.spares)
	self.panes:release()
end

local function newLayer(backend: ScreenBackend.ScreenBackend, options: SpriteFrame.Options): Layer
	local layer: Layer = {
		backend = backend,
		sprites = SpriteFrame.new(backend :: any, options),
		dots = nil,
		marks = nil,
		slides = {},
		element = nil :: any,
		calm = 0,
		trimmed = false,
	}
	layer.sprites.onStep = function(list: any, i: number)
		local step = list:source(i)
		if step ~= nil and step.name == "dots" then
			local dots = layer.dots or ScreenDots.new(backend, layer.sprites)
			layer.dots = dots
			dots:show(step)
		elseif step ~= nil and step.name == "marks" then
			local marks = layer.marks or ScreenMarks.new(backend, layer.sprites)
			layer.marks = marks
			marks:show(step)
		elseif step ~= nil and step.name == "slide" then
			local slide = ScreenSlide.of(layer.slides, step) or ScreenSlide.new(backend, layer.sprites, options)
			if table.find(layer.slides, slide) == nil then
				table.insert(layer.slides, slide)
			end
			slide:show(step)
		end
	end
	return layer
end

-- A dialog that another one is over shows through it, and behind that one the world, and on it are texts that lie across the other's. So only its
-- black is there, by itself: what it shows stays made, and is back in one frame. pane: which that is, and it has a view.
local function shade(self: any, pane: any)
	local layer = self.shade
	if layer == nil then
		layer = newLayer(self.backend:layer(), self.options)
		self.shade = layer
	end
	local element = pane.element
	local by = `{self.width} {self.height}`
	if self.shaded == nil or self.shaded.by ~= by or self.shaded.style ~= element.style then
		self.shaded = { by = by, style = element.style }
		local list = DrawList.new()
		local before = Core.batch
		Core.batch = list
		list:begin()
		Draw.reset()
		Draw.proj(Core.scene:getCamera())
		element:drawStageBackground(0, 0, Core.scene:getWidth(), Core.scene:getHeight())
		Draw.flush()
		Core.batch = before
		list:finish()
		layer.sprites:show(list, 0, 0, self.width, self.height)
	end
	pane.view.backend:stack(false, pane.order)
	self.covered = { pane = pane, view = pane.view }
	pane.view = layer
	layer.backend:stack(true, pane.order)
end

-- Takes that away again.
local function unshade(self: any)
	local covered = self.covered
	if covered ~= nil then
		covered.pane.view, self.covered = covered.view, nil
	end
end

-- Shows those panes that changed, and takes those that are gone off the screen.
local function stack(self: any)
	local panes, spares = self.panes, self.spares
	unshade(self)
	for _, pane in panes.gone do
		if pane.view ~= nil then
			pane.view.backend:stack(false, 0)
			table.insert(spares, pane.view)
			pane.view = nil
		end
	end
	while #spares > SPARES do
		drop(self, table.remove(spares, 1) :: Layer)
	end
	for _, pane in panes.changed do
		local list, layer = pane.list, pane.view
		if layer == nil then
			if list.count == 0 then
				continue
			end
			layer = take(self, pane.element)
			if layer == nil then
				local backend = self.backend:layer()
				layer = newLayer(backend, self.options)
			end
			(layer :: Layer).element = pane.element
			pane.view = layer
		end
		-- What is hidden keeps its sprites.
		if pane.seen then
			layer.calm, layer.trimmed = 0, false
			if layer.dots ~= nil then
				layer.dots:begin()
			end
			if layer.marks ~= nil then
				layer.marks:begin()
			end
			for _, slide in layer.slides do
				slide:begin()
			end
			layer.sprites:show(list, 0, 0, self.width, self.height)
			-- The step may have been its first.
			if layer.dots ~= nil then
				layer.dots:finish()
			end
			if layer.marks ~= nil then
				layer.marks:finish()
			end
			for _, slide in layer.slides do
				slide:finish()
			end
		end
	end
	local covered: any = nil
	for _, pane in panes.panes do
		if pane.view ~= nil then
			local covers = pane.under and pane.dialog and pane.seen and panes.drew
			if covers then
				covered = pane
			end
			pane.view.backend:stack(pane.seen and panes.drew and not covers, pane.order)
		end
	end
	if covered ~= nil then
		shade(self, covered)
	elseif self.shade ~= nil then
		self.shade.backend:stack(false, self.shade.backend.order)
	end
end

-- Shows a frame of what draw draws, in pixels from the bottom left of the screen. passes: whether that is a picture that never comes again once a frame
-- without this was shown, as the loading screen. It has up to 20,000 sprites on a large window, more than all else together.
function Screen.frame(self: Screen, draw: () -> (), passes: boolean?)
	local list = self.list
	local width, height = Core.graphics:getWidth(), Core.graphics:getHeight()
	if width ~= self.width or height ~= self.height then
		self.width, self.height = width, height
		self.panes:forget()
	end
	local whites = self.whites
	if whites ~= nil then
		if self.version ~= self.assets.version then
			-- As WorldView does: what couldn't be had may be there now.
			self.version = self.assets.version
			whites:retry()
		end
		-- A unit that stands still on a map has another image now.
		if whites.made ~= self.whitesMade then
			self.whitesMade = whites.made
			self.panes:forget()
		end
	end
	self:into(function()
		Draw.reset()
		draw()
		Breaks.slice("the interface's list")
		list:finish()
	end)
	-- From here on it is shown, all at once.
	Breaks.slice("the interface")
	local passing = self.passing
	if passes then
		if passing == nil then
			passing = newLayer(self.backend:layer(), self.options)
			self.passing = passing
		end
		local layer = passing :: Layer
		layer.sprites:show(list, 0, 0, width, height)
		layer.backend:stack(true, 0)
	elseif passing ~= nil then
		self.passing = nil
		drop(self, passing)
	end
	if not passes and (list.count > 0 or self.filled) then
		self.filled = list.count > 0
		self.sprites:show(list, 0, 0, width, height)
	end
	stack(self)
	if self.left then
		self.left = false
		letGo(self)
	end
	if self.charts ~= nil then
		self.charts:finish()
	end
	if self.sheets ~= nil then
		self.sheets:finish(self.charts ~= nil and self.charts:busy())
	end
	self.scenes:next()
	list:begin()
end

-- After a frame that failed.
function Screen.recover(self: Screen)
	clean(self.list)
	for _, pane in self.panes.panes do
		clean(pane.list)
		clean(pane.spare)
	end
	self.panes:forget()
end

return Screen
