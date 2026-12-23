--!strict
-- Rodustry: derived from Arc arc-core/src/arc/mock/MockGraphics.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no OpenGL; frames are timed by the simulation's clock.

-- The headless backend does its best to mock elements. This is intended to make code-sharing between server and client as
-- simple as possible.
--
-- A headless host calls incrementFrameId() before each of its frames and updateTime() with it, as upstream's does.
local Graphics = require("../Graphics")
local Num = require("../../java/Num")
local Time = require("../util/Time")

local f32 = Num.f32

local MockGraphics: any = setmetatable({}, Graphics :: any)
MockGraphics.__index = MockGraphics

function MockGraphics.new(): any
	return setmetatable({
		frameId = -1,
		deltaTime = 0,
		frameStart = 0,
		frames = 0,
		fps = 0,
		lastTime = Time.nanos(),
	}, MockGraphics)
end

function MockGraphics.isGL30Available(_self: any): boolean
	return false
end

function MockGraphics.clearBuffer(_self: any, _r: number, _g: number, _b: number, _a: number) end

-- Nothing is drawn, so every pixel is 0.
function MockGraphics.readPixels(
	_self: any,
	_framebuffer: any?,
	_x: number,
	_y: number,
	width: number,
	height: number
): buffer
	return buffer.create(width * height * 4)
end

function MockGraphics.getWidth(_self: any): number
	return 0
end

function MockGraphics.getHeight(_self: any): number
	return 0
end

function MockGraphics.getBackBufferWidth(_self: any): number
	return 0
end

function MockGraphics.getBackBufferHeight(_self: any): number
	return 0
end

function MockGraphics.getFrameId(self: any): number
	return self.frameId
end

function MockGraphics.getDeltaTime(self: any): number
	return self.deltaTime
end

function MockGraphics.getFramesPerSecond(self: any): number
	return self.fps
end

function MockGraphics.getPpiX(_self: any): number
	return 0
end

function MockGraphics.getPpiY(_self: any): number
	return 0
end

function MockGraphics.getPpcX(_self: any): number
	return 0
end

function MockGraphics.getPpcY(_self: any): number
	return 0
end

function MockGraphics.getDensity(_self: any): number
	return 0
end

function MockGraphics.setTitle(_self: any, _title: string) end

function MockGraphics.setVSync(_self: any, _vsync: boolean) end

function MockGraphics.getBufferFormat(_self: any): any
	return nil
end

function MockGraphics.supportsExtension(_self: any, _extension: string): boolean
	return false
end

function MockGraphics.isContinuousRendering(_self: any): boolean
	return false
end

function MockGraphics.setContinuousRendering(_self: any, _isContinuous: boolean) end

function MockGraphics.requestRendering(_self: any) end

function MockGraphics.isFullscreen(_self: any): boolean
	return false
end

function MockGraphics.updateTime(self: any)
	local now = Time.nanos()
	self.deltaTime = f32(f32(now - self.lastTime) / 1000000000)
	self.lastTime = now

	if now - self.frameStart >= 1000000000 then
		self.fps = self.frames
		self.frames = 0
		self.frameStart = now
	end
	self.frames += 1
end

function MockGraphics.incrementFrameId(self: any)
	self.frameId += 1
end

function MockGraphics.newCursor(_self: any, _pixmap: any, _xHotspot: number, _yHotspot: number): any
	return nil
end

function MockGraphics.setCursor(_self: any, _cursor: any) end

function MockGraphics.setSystemCursor(_self: any, _systemCursor: any) end

return MockGraphics
