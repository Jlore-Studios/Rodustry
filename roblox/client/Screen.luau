--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface: what the game's scene draws, each frame, in a draw list of its own, and the sprites on the screen that
-- show it. Upstream draws both the world and the interface into one batch. Here the world's list is Stage's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local Breaks = require("./Breaks")
local Charts = require("./render/Charts")
local Images = require("./render/Images")
local Prints = require("./render/Prints")
local Scene = require("./render/Scene")
local ScreenBackend = require("./render/ScreenBackend")
local Sheets = require("./render/Sheets")
local SpriteFrame = require("./render/SpriteFrame")
local Turns = require("./Turns")
local clean = require("./clean")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local arc = core:WaitForChild("arc")
local CacheLayer = require(core:WaitForChild("graphics"):WaitForChild("CacheLayer")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Draw = require(arc:WaitForChild("graphics"):WaitForChild("g2d"):WaitForChild("Draw")) :: any
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local HostFonts = require(rodustry:WaitForChild("view"):WaitForChild("HostFonts")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any

local Screen = {}
Screen.__index = Screen

-- The width of the cells that sprites are asked in whether they touch (Levels), in pixels.
local CELL = 32
-- How long, in seconds, the interface stands while nobody touches it and nothing in it moves: its bars, numbers and the
-- minimap's dots change too little for more. It has 30 frames a second at most, and every other one of the game's.
local STANDS = 1 / 30
-- The longest that it stands for the other one's sake.
local LONGEST = Turns.LONGEST
-- How long after it was held or scrolled a list may still slide.
local SETTLES = 1

export type Screen = typeof(setmetatable(
	{} :: {
		list: any,
		sprites: SpriteFrame.SpriteFrame,
		scenes: Scene.Scene,
		backend: ScreenBackend.ScreenBackend,
		charts: Charts.Charts?,
		sheets: Sheets.Sheets?,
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
	return setmetatable({
		list = list,
		scenes = scenes,
		sprites = SpriteFrame.new(backend :: any, {
			find = HostFonts.find,
			cell = CELL,
			images = images :: any,
			charts = charts :: any,
			sheets = sheets :: any,
			rest = Breaks.rest,
			scenes = scenes :: any,
		}),
		backend = backend,
		charts = charts,
		sheets = sheets,
		seconds = 0,
		ticks = 0,
		stood = false,
		rested = false,
		mouseX = 0,
		mouseY = 0,
		settles = 0,
	}, Screen)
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

-- Whether an element or one in it has an action: it fades, slides or waits to.
local function acting(element: any): boolean
	if not element.visibleField then
		return false
	elseif element.actionsField.size > 0 then
		return true
	end
	local children = element.children
	if children ~= nil then
		local items = children.items
		for i = 1, children.size do
			if acting(items[i]) then
				return true
			end
		end
	end
	return false
end

-- Whether something in the interface moves: the mouse over it, what was held or scrolled a moment ago, or an action.
local function moving(self: any, seconds: number): boolean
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
	return (moved and over) or self.settles > 0 or acting(scene.root)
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
	local due = self.seconds + seconds / 2 >= STANDS and self.stood and not turns or self.seconds + seconds > LONGEST
	local lively = Core.scene == nil or moving(self, seconds)
	if not due and not lively and not Vars.state:isMenu() and not touched() then
		self.stood = true
		return
	end
	self.stood = false
	graphics.deltaTime, Time.delta = self.seconds, self.ticks
	self.seconds, self.ticks = 0, 0
	self:frame(draw)
	graphics.deltaTime, Time.delta = seconds, ticks
end

-- Shows a frame of what draw draws, in pixels from the bottom left of the screen.
function Screen.frame(self: Screen, draw: () -> ())
	local list = self.list
	self:into(function()
		Draw.reset()
		draw()
		list:finish()
	end)
	self.sprites:show(list, 0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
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
end

return Screen
