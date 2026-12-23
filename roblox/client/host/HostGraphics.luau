--!strict
-- Rodustry: original file (GPL-3.0).
-- Core.graphics on Roblox: the window's size, the frames' times, and the cursor. A pixel is one of Roblox's, which on a
-- phone is already as large as several of the screen's, so its density is 1.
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

-- camera: the one whose view is the window. A cursor's image is the asset "cursor/<name>".
function HostGraphics.new(camera: Camera, assets: Assets.Assets): HostGraphics
	return setmetatable(
		{
			camera = camera,
			assets = assets,
			images = nil :: any,
			frameId = 0,
			deltaTime = 0,
			frames = 0,
			fps = 0,
			counted = 0,
		} :: any,
		HostGraphics
	)
end

-- A frame begins, so many seconds after the last.
function HostGraphics.tick(self: HostGraphics, seconds: number)
	self.deltaTime = seconds
	self.counted += seconds
	if self.counted >= 1 then
		self.fps = self.frames
		self.frames = 0
		self.counted = 0
	end
	self.frames += 1
	self.frameId += 1
end

function HostGraphics.getWidth(self: HostGraphics): number
	return math.floor(self.camera.ViewportSize.X)
end

function HostGraphics.getHeight(self: HostGraphics): number
	return math.floor(self.camera.ViewportSize.Y)
end

HostGraphics.getBackBufferWidth = HostGraphics.getWidth
HostGraphics.getBackBufferHeight = HostGraphics.getHeight

-- What Roblox's top bar and a phone's edges take, in the order left-right-top-bottom.
function HostGraphics.getSafeInsets(_self: HostGraphics): { number }
	local first, last = GuiService:GetGuiInset()
	return { first.X, last.X, first.Y, last.Y }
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
