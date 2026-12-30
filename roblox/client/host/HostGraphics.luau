--!strict
-- Rodustry: original file (GPL-3.0).
-- Core.graphics on Roblox: the window's size, the frames' times, and the cursor. A pixel is one of Roblox's, which on a
-- phone is already as large as several of the screen's, so its density is 1.
--
-- The window is all of the screen, as the interface's ScreenGui (ScreenBackend) and what the camera renders are. It has
-- parts that nothing to read or touch may lie in: a phone's notch and rounded corners, and Roblox's top bar. They are the
-- scene's margins. Camera.ViewportSize is the screen without the notch, so it isn't the window's size.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Assets = require("../render/Assets")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local Graphics = require(arc:WaitForChild("Graphics")) :: any

local HostGraphics = setmetatable({}, Graphics)
HostGraphics.__index = HostGraphics

export type HostGraphics = any

-- Roblox's own cursors, for the system's.
local CURSORS: { [string]: string } = {
	arrow = "",
	ibeam = "rbxasset://SystemCursors/IBeam",
	crosshair = "rbxasset://SystemCursors/Cross",
	hand = "rbxasset://SystemCursors/PointingHand",
	horizontalResize = "rbxasset://SystemCursors/SizeEW",
	verticalResize = "rbxasset://SystemCursors/SizeNS",
}

local Cursor = {}
Cursor.__index = Cursor

function Cursor.dispose(_self: any) end

-- What the window is now. Whether it is another than it was.
local function measure(self: HostGraphics): boolean
	local all = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	local free = GuiService:GetInsetArea(Enum.ScreenInsets.CoreUISafeInsets)
	local width, height, insets = math.floor(all.Width), math.floor(all.Height), self.insets
	local left, right = free.Min.X - all.Min.X, all.Max.X - free.Max.X
	local top, bottom = free.Min.Y - all.Min.Y, all.Max.Y - free.Max.Y
	local changed = width ~= self.width
		or height ~= self.height
		or left ~= insets[1]
		or right ~= insets[2]
		or top ~= insets[3]
		or bottom ~= insets[4]
	self.width, self.height = width, height
	insets[1], insets[2], insets[3], insets[4] = left, right, top, bottom
	return changed
end

-- How often it is asked for the free part of Roblox's top bar, in frames. That changes as Roblox shows another button there.
local ASKS = 30

-- What Roblox's own buttons leave of its top bar, from the window's left. Nil where Roblox can't tell, or has no such bar.
local function measureBar(self: HostGraphics)
	local all = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	local told, free = pcall(GuiService.GetInsetArea, GuiService, Enum.ScreenInsets.TopbarSafeInsets)
	if told and free.Width > 0 and free.Height > 0 then
		self.barFrom, self.barTo = free.Min.X - all.Min.X, free.Max.X - all.Min.X
	else
		self.barFrom, self.barTo = nil, nil
	end
end

-- A cursor's image is the asset "cursor/<name>".
function HostGraphics.new(assets: Assets.Assets): HostGraphics
	local self: any = setmetatable(
		{
			assets = assets,
			width = 0,
			height = 0,
			insets = { 0, 0, 0, 0 },
			barFrom = nil :: number?,
			barTo = nil :: number?,
			images = nil :: any,
			frameId = 0,
			deltaTime = 0,
			frames = 0,
			fps = 0,
			counted = 0,
			-- Whether the screen's own frames are counted (shown).
			screens = false,
		} :: any,
		HostGraphics
	)
	measure(self)
	measureBar(self)
	return self
end

local function count(self: any, seconds: number)
	self.counted += seconds
	if self.counted >= 1 then
		self.fps = self.frames
		self.frames = 0
		self.counted = 0
	end
	self.frames += 1
end

-- A frame begins, so many seconds after the last. Whether the window has another size, or other parts are covered (a
-- phone that was turned over has its notch at the other side).
function HostGraphics.tick(self: HostGraphics, seconds: number): boolean
	self.deltaTime = seconds
	if not self.screens then
		count(self, seconds)
	end
	self.frameId += 1
	local changed = measure(self)
	if changed or self.frameId % ASKS == 0 then
		measureBar(self)
	end
	return changed
end

-- A frame of the screen's, so many seconds after the last. The game's can take several (Pace), and what a player means by frames a
-- second is these. A host that never says has a frame of the game's for each.
function HostGraphics.shown(self: HostGraphics, seconds: number)
	self.screens = true
	count(self, seconds)
end

function HostGraphics.getWidth(self: HostGraphics): number
	return self.width
end

function HostGraphics.getHeight(self: HostGraphics): number
	return self.height
end

HostGraphics.getBackBufferWidth = HostGraphics.getWidth
HostGraphics.getBackBufferHeight = HostGraphics.getHeight

-- What Roblox's top bar and a phone's edges take, in the order left-right-top-bottom.
function HostGraphics.getSafeInsets(self: HostGraphics): { number }
	return self.insets
end

-- The part of Roblox's top bar that its own buttons leave free, by where it begins and ends from the window's left. Nil if
-- there is none. What stands there can be seen and touched.
function HostGraphics.getTopBar(self: HostGraphics): (number?, number?)
	return self.barFrom, self.barTo
end

function HostGraphics.getFrameId(self: HostGraphics): number
	return self.frameId
end

function HostGraphics.getDeltaTime(self: HostGraphics): number
	return self.deltaTime
end

function HostGraphics.getFramesPerSecond(self: HostGraphics): number
	return self.fps
end

-- How large to draw the interface to a player with fingers, in pixels to one of its units. Upstream goes by the screen's
-- density (Scl): a point of a phone, which is a pixel here, has 1.5 units. It never draws a unit smaller than a pixel, so
-- this comes on top. Roblox's top bar takes some of the height too, so where fewer than 500 units would be left, which
-- upstream's tallest dialogs need, they are smaller yet.
function HostGraphics.phoneScale(self: HostGraphics): number
	local insets = self:getSafeInsets()
	local height = self:getHeight() - insets[3] - insets[4]
	return math.clamp(height / 500, 0.5, 2 / 3)
end

function HostGraphics.getDensity(_self: HostGraphics): number
	return 1
end

function HostGraphics.getPpiX(_self: HostGraphics): number
	return 96
end

function HostGraphics.getPpiY(_self: HostGraphics): number
	return 96
end

function HostGraphics.getPpcX(_self: HostGraphics): number
	return 96 / 2.54
end

function HostGraphics.getPpcY(_self: HostGraphics): number
	return 96 / 2.54
end

function HostGraphics.setTitle(_self: HostGraphics, _title: string) end

function HostGraphics.setVSync(_self: HostGraphics, _vsync: boolean) end

function HostGraphics.getBufferFormat(_self: HostGraphics): any
	return Graphics.BufferFormat.new(8, 8, 8, 8, 24, 8, 0, false)
end

function HostGraphics.supportsExtension(_self: HostGraphics, _extension: string): boolean
	return false
end

function HostGraphics.isContinuousRendering(_self: HostGraphics): boolean
	return true
end

function HostGraphics.setContinuousRendering(_self: HostGraphics, _isContinuous: boolean) end

function HostGraphics.requestRendering(_self: HostGraphics) end

function HostGraphics.isFullscreen(_self: HostGraphics): boolean
	return false
end

-- The sprites are placed anew each frame: nothing is left to clear.
function HostGraphics.clearBuffer(_self: HostGraphics, _r: number, _g: number, _b: number, _a: number) end

-- What is in a frame buffer, by the images that hold it (render/Images), which init.client gives.
function HostGraphics.readPixels(
	self: HostGraphics,
	framebuffer: any?,
	x: number,
	y: number,
	width: number,
	height: number
): buffer
	local images = self.images
	if images == nil then
		error("HostGraphics: no images to read pixels from")
	end
	return images:read(framebuffer, x, y, width, height)
end

-- A cursor of pixels, which Roblox can't show.
function HostGraphics.newCursor(_self: HostGraphics, _pixmap: any, _xHotspot: number, _yHotspot: number): any
	return nil
end

-- A cursor of an uploaded image, or nil without one: then the system's stays.
function HostGraphics.newCursorString(self: HostGraphics, name: string): any
	local asset = self.assets:get(`cursor/{name}`)
	return if asset ~= nil then setmetatable({ image = asset.image }, Cursor) else nil
end

function HostGraphics.setCursor(_self: HostGraphics, cursor: any)
	UserInputService.MouseIcon = if cursor ~= nil then cursor.image else ""
end

function HostGraphics.setSystemCursor(_self: HostGraphics, cursor: any)
	UserInputService.MouseIcon = CURSORS[cursor.name] or ""
end

return HostGraphics
