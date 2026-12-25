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
local Breaks = require("./Breaks")
local Charts = require("./render/Charts")
local Images = require("./render/Images")
local Prints = require("./render/Prints")
local Scene = require("./render/Scene")
local ScreenBackend = require("./render/ScreenBackend")
local ScreenDots = require("./render/ScreenDots")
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
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local HostFonts = require(rodustry:WaitForChild("view"):WaitForChild("HostFonts")) :: any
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
-- How many layers that no pane has any more are kept for the next ones: a dialog that opens finds its letters made.
local SPARES = 4

-- What a pane is shown with. dots: the small map's units, once there were some.
type Layer = {
	backend: ScreenBackend.ScreenBackend,
	sprites: SpriteFrame.SpriteFrame,
	dots: ScreenDots.ScreenDots?,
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
		panes: any,
		-- Those that no pane has, the one that was left last at the end.
		spares: { Layer },
		-- The screen's size in the last frame, in pixels.
		width: number,
		height: number,
		-- What the pointer was on in the world: a building's id, or, below 0, what the ground there is, if it has something to take.
		pointed: number,
		-- Where the camera was.
		cameraX: number,
		cameraY: number,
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
		panes = Panes.new(),
		spares = {},
		width = 0,
		height = 0,
		pointed = 0,
		cameraX = 0,
		cameraY = 0,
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
	}, Screen)
	Events.on(EventType.ResetEvent, function()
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

-- Whether something was pressed in this frame, or a finger is on the interface.
local function touched(): boolean
	local scene = Core.scene
	return Turns.pressed()
		or scene.touchFocuses.size > 0
		-- A field is written in, or a dialog is up.
		or scene:getKeyboardFocus() ~= nil
		or scene:getDialog() ~= nil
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
	for _, pane in self.panes.panes do
		if pane.element.name == "minimap/position" then
			self.panes:slow(pane.element, if still then MAP_STANDS else MAP_MOVES)
			break
		end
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

-- frame, of the game's interface: not in every one of the game's frames. While it stands, what it last drew stays on the
-- screen. When its turn comes, Time.delta and the frame's length are those of all the frames since its last. rests: whether
-- the world is not drawn in this frame. If they take turns, the interface waits for one of those.
function Screen.turn(self: Screen, draw: () -> (), rests: boolean?)
	local graphics = Core.graphics
	local seconds, ticks = graphics.deltaTime, Time.delta
	self.seconds += seconds
	self.ticks += ticks
	local turns = self.rested and not rests
	self.rested = rests == true
	local due = self.seconds + seconds / 2 >= STANDS and self.stood and not turns
	local scene, panes = Core.scene, self.panes
	local moved = scene ~= nil and lively(self, seconds)
	if
		not due
		and scene ~= nil
		and not moved
		and not panes:moves(scene.root)
		and not Vars.state:isMenu()
		and not touched()
	then
		self.stood = true
		return
	end
	self.stood = false
	graphics.deltaTime, Time.delta = self.seconds, self.ticks
	self.seconds, self.ticks = 0, 0
	if scene ~= nil then
		scene.panes = panes
		panes.pressed, panes.lively = Turns.pressed(), moved
		panes:next(graphics.deltaTime, Time.delta)
		local playing = not Vars.state:isMenu()
		panes.longest = if playing then Panes.LONG else Panes.SHORT
		-- A screen may be there without a world to look at.
		if playing and Core.camera ~= nil then
			follow(self)
			point(self)
		end
	end
	self:frame(draw)
	graphics.deltaTime, Time.delta = seconds, ticks
end

local function destroy(layer: Layer)
	layer.sprites:destroy()
	layer.backend:destroyLayer()
end

-- Once a world was left: a layer that isn't seen has its images until something else is shown in it.
local function letGo(self: any)
	for _, pane in self.panes.panes do
		if pane.view ~= nil and not pane.seen then
			destroy(pane.view)
			pane.view = nil
		end
	end
	for _, layer in self.spares do
		destroy(layer)
	end
	table.clear(self.spares)
	self.panes:release()
end

local function newLayer(backend: ScreenBackend.ScreenBackend, options: SpriteFrame.Options): Layer
	local layer: Layer = { backend = backend, sprites = SpriteFrame.new(backend :: any, options), dots = nil }
	layer.sprites.onStep = function(list: any, i: number)
		local step = list:source(i)
		if step ~= nil and step.name == "dots" then
			local dots = layer.dots or ScreenDots.new(backend, layer.sprites)
			layer.dots = dots
			dots:show(step)
		end
	end
	return layer
end

-- Shows those panes that changed, and takes those that are gone off the screen.
local function stack(self: any)
	local panes, spares = self.panes, self.spares
	for _, pane in panes.gone do
		if pane.view ~= nil then
			pane.view.backend:stack(false, 0)
			table.insert(spares, pane.view)
			pane.view = nil
		end
	end
	while #spares > SPARES do
		destroy(table.remove(spares, 1) :: Layer)
	end
	for _, pane in panes.changed do
		local list, layer = pane.list, pane.view
		if layer == nil then
			if list.count == 0 then
				continue
			end
			layer = table.remove(spares)
			if layer == nil then
				local backend = self.backend:layer()
				layer = newLayer(backend, self.options)
			end
			pane.view = layer
		end
		-- What is hidden keeps its sprites.
		if pane.seen then
			if layer.dots ~= nil then
				layer.dots:begin()
			end
			layer.sprites:show(list, 0, 0, self.width, self.height)
			-- The step may have been its first.
			if layer.dots ~= nil then
				layer.dots:finish()
			end
		end
	end
	for _, pane in panes.panes do
		if pane.view ~= nil then
			pane.view.backend:stack(pane.seen and panes.drew, pane.order)
		end
	end
end

-- Shows a frame of what draw draws, in pixels from the bottom left of the screen.
function Screen.frame(self: Screen, draw: () -> ())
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
	if list.count > 0 or self.filled then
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
