--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface: what the game's scene draws, each frame, in a draw list of its own, and the sprites on the screen that
-- show it. Upstream draws both the world and the interface into one batch. Here the world's list is Stage's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local Scene = require("./render/Scene")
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
	{} :: { list: any, sprites: SpriteFrame.SpriteFrame, backend: ScreenBackend.ScreenBackend },
	Screen
))

-- parent: the player's PlayerGui. images: Stage's, for what is drawn into buffers, there and here, and for pixels made as
-- the game runs (the minimap). Without them neither shows.
function Screen.new(assets: Assets.Assets, parent: Instance, images: any?): Screen
	local backend = ScreenBackend.new(assets, parent)
	return setmetatable({
		list = DrawList.new(),
		sprites = SpriteFrame.new(backend :: any, {
			find = HostFonts.find,
			cell = CELL,
			images = images,
			scenes = Scene.new(assets, task.wait :: any) :: any,
		}),
		backend = backend,
	}, Screen)
end

-- Shows a frame of what draw draws, in pixels from the bottom left of the screen. Core.batch is the interface's as it
-- draws, and what it was afterwards.
function Screen.frame(self: Screen, draw: () -> ())
	local list, before = self.list, Core.batch
	Core.batch = list
	list:begin()
	Draw.reset()
	local ok, err = xpcall(draw :: () -> any, debug.traceback)
	if ok then
		list:finish()
	end
	Core.batch = before
	if not ok then
		error(err, 0)
	end
	self.sprites:show(list, 0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
end

return Screen
