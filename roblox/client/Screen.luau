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

local Screen = {}
Screen.__index = Screen

-- The width of the cells that sprites are asked in whether they touch (Levels), in pixels.
local CELL = 32

export type Screen = typeof(setmetatable(
	{} :: {
		list: any,
		sprites: SpriteFrame.SpriteFrame,
		scenes: Scene.Scene,
		backend: ScreenBackend.ScreenBackend,
		charts: Charts.Charts?,
		sheets: Sheets.Sheets?,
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
