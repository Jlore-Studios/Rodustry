--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface: what the game's scene draws, each frame, in a draw list of its own, and the sprites on the screen that
-- show it. Upstream draws both the world and the interface into one batch. Here the world's list is Stage's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local Images = require("./render/Images")
local ScreenBackend = require("./render/ScreenBackend")
local SpriteFrame = require("./render/SpriteFrame")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local arc = rodustry:WaitForChild("core"):WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any
local Draw = require(arc:WaitForChild("graphics"):WaitForChild("g2d"):WaitForChild("Draw")) :: any
local DrawList = require(rodustry:WaitForChild("view"):WaitForChild("DrawList")) :: any
local HostFonts = require(rodustry:WaitForChild("view"):WaitForChild("HostFonts")) :: any

local Screen = {}
Screen.__index = Screen

-- The width of the cells that sprites are asked in whether they touch (Levels), in pixels.
local CELL = 32

export type Screen = typeof(setmetatable(
	{} :: {
		list: any,
		sprites: SpriteFrame.SpriteFrame,
		backend: ScreenBackend.ScreenBackend,
		images: Images.Images,
		width: number,
		height: number,
	},
	Screen
))

local function noMask(): Images.Mask?
	return nil
end

-- parent: the player's PlayerGui.
function Screen.new(assets: Assets.Assets, parent: Instance): Screen
	local backend = ScreenBackend.new(assets, parent)
	local list = DrawList.new()
	list:begin()
	local self: any = { list = list, backend = backend, width = 0, height = 0 }
	self.images = Images.new(noMask, function(): (number, number)
		return self.width, self.height
	end)
	self.sprites =
		SpriteFrame.new(backend :: any, { find = HostFonts.find, cell = CELL, images = self.images, culled = true })
	return setmetatable(self, Screen) :: any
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
	local width, height = Core.graphics:getWidth(), Core.graphics:getHeight()
	self.width, self.height = width, height
	self.images:next()
	self.sprites:show(list, 0, 0, width, height)
	list:begin()
end

return Screen
