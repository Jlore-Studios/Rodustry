--!strict
-- Rodustry: original file (GPL-3.0).
-- Bloom, in the place of Arc's g2d/Bloom (tracker reason gl-rendering): bright parts of a picture glow over what is
-- around them. Upstream draws the scene into a buffer, blurs a small copy of what is over the threshold, and adds the
-- two. The host does that here, between two steps of the draw list:
--   { name = "bloomBegin", bloom, clear }  the scene goes into a buffer of its own from here on. With clear, a Color, it
--                                          is emptied first, its depth too.
--   { name = "bloomPause" }                what follows goes on the screen, until the next "bloomBegin" or "bloomEnd".
--   { name = "bloomEnd", bloom }           the scene with its glow goes on the screen: over it with blending, else in its
--                                          place. blurPasses, threshold, bloomIntensity and originalIntensity say how,
--                                          and saturation, 1 but for the loading screen's: how colorful the glow is.
-- A step's bloom is this object as it was at the step.
local Blending = require("../Blending")
local Color = require("../Color")
local Core = require("../../Core")
local Gl = require("../Gl")

local Bloom = {}
Bloom.__index = Bloom

export type Bloom = any

-- glBlendFunc(srcAlpha, oneMinusSrcAlpha), which is so for the alpha too.
local over = Blending.new(0x0302, 0x0303)

-- Bloom(width, height, hasDepth, useBlending): the size is the small copy's.
function Bloom.new(width: number, height: number, hasDepth: boolean, useBlending: boolean): Bloom
	return setmetatable({
		blurPasses = 1,
		blending = useBlending,
		hasDepth = hasDepth,
		-- the scene's size, and how much smaller the copy is that glows
		width = Core.graphics:getWidth(),
		height = Core.graphics:getHeight(),
		glowWidth = width,
		glowHeight = height,
		bloomIntensity = 2.5,
		originalIntensity = 1,
		saturation = 1,
		threshold = 0.5,
		clearColor = Color.new(0, 0, 0, 0),
		capturing = false,
	}, Bloom)
end

local function step(self: Bloom, name: string, clear: any?)
	Core.batch:call({ name = name, bloom = table.clone(self), clear = clear })
end

-- resize(width, height) is resize(width, height, 4).
function Bloom.resize(self: Bloom, width: number, height: number, scaling: number?)
	local by = scaling or 4
	local glowWidth, glowHeight = width // by, height // by
	if self.glowWidth ~= glowWidth or self.glowHeight ~= glowHeight then
		self.glowWidth, self.glowHeight = glowWidth, glowHeight
		self.width, self.height = width, height
	end
end

-- Set clearing color for capturing buffer.
function Bloom.setClearColor(self: Bloom, r: number, g: number, b: number, a: number)
	self.clearColor = Color.new(r, g, b, a)
end

-- Call this before rendering scene.
function Bloom.capture(self: Bloom)
	if not self.capturing then
		self.capturing = true
		step(self, "bloomBegin", self.clearColor:cpy())
	end
end

-- Pause capturing to the buffer.
function Bloom.capturePause(self: Bloom)
	if self.capturing then
		self.capturing = false
		Core.batch:call({ name = "bloomPause" })
	end
end

-- Start capturing again after pause, no clearing is done to the buffer.
function Bloom.captureContinue(self: Bloom)
	if not self.capturing then
		self.capturing = true
		step(self, "bloomBegin")
	end
end

-- Renders the bloomed scene. It leaves GL as upstream's does.
function Bloom.render(self: Bloom)
	self.capturing = false
	step(self, "bloomEnd")
	Gl.disable(Gl.blend)
	Gl.disable(Gl.depthTest)
	Gl.depthMask(false)
	if self.blending then
		Gl.enable(Gl.blend)
		Gl.blending(over)
	end
end

-- Set intensity for bloom. Higher means more brightening for spots that are over threshold.
function Bloom.setBloomIntensity(self: Bloom, intensity: number)
	self.bloomIntensity = intensity
end

-- Set intensity for original scene. Under 1 means darkening and over 1 means lightening.
function Bloom.setOriginalIntensity(self: Bloom, intensity: number)
	self.originalIntensity = intensity
end

-- Threshold for bright parts. Everything under threshold is set to 0. Must be in range 0 to 1.
function Bloom.setThreshold(self: Bloom, threshold: number)
	self.threshold = threshold
end

-- Upstream gives its shaders their values anew, which a window that was away may have lost. A host's need none.
function Bloom.resume(_self: Bloom) end

function Bloom.dispose(_self: Bloom) end

return Bloom
