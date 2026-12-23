--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Pixelator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Draws the game with one pixel to a unit of the world, into a small buffer that then fills the screen.
local Blending = require("../arc/graphics/Blending")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw") :: any
local FrameBuffer = require("../arc/graphics/gl/FrameBuffer")
local Layer = require("./Layer")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Shaders = require("./Shaders") :: any
local Texture = require("../arc/graphics/Texture")
local Vars = require("../Vars")

local f32, toInt = Num.f32, Num.toInt

local Pixelator = {}
Pixelator.__index = Pixelator

export type Pixelator = typeof(setmetatable(
	{} :: {
		buffer: any,
		px: number,
		py: number,
		pre: number,
		finish: () -> (),
	},
	Pixelator
))

function Pixelator.new(): Pixelator
	local self = setmetatable({ buffer = FrameBuffer.new(), px = 0, py = 0, pre = 0 }, Pixelator) :: any
	self.buffer:getTexture():setFilter(Texture.TextureFilter.nearest, Texture.TextureFilter.nearest)
	function self.finish()
		self.buffer:end_()

		-- Blending.disabled.apply() is Gl's: here the batch's blending says it, for this one step.
		local before = Draw.getBlend()
		Draw.blend(Blending.disabled)
		self.buffer:blit(Shaders.screenspace)
		Draw.blend(before)

		Core.camera.position:set(self.px, self.py)
		Vars.renderer:setScale(self.pre)
	end
	return self
end

function Pixelator.drawPixelate(self: Pixelator)
	local renderer, camera, graphics = Vars.renderer, Core.camera, Core.graphics
	self.pre = renderer:getScale()
	renderer:setScale(toInt(renderer:getScale()))
	camera.width = toInt(camera.width)
	camera.height = toInt(camera.height)

	self.px = camera.position.x
	self.py = camera.position.y
	camera.position:set(
		f32(toInt(self.px) + (if camera.width % 2 == 0 then 0 else 0.5)),
		f32(toInt(self.py) + (if camera.height % 2 == 0 then 0 else 0.5))
	)

	local w, h = camera.width, camera.height
	if renderer:isCutscene() then
		w = toInt(f32(f32(camera.width * renderer:landScale()) / renderer:getScale()))
		h = toInt(f32(f32(camera.height * renderer:landScale()) / renderer:getScale()))
	end
	w = Mathf.clamp(w, 2, graphics:getWidth())
	h = Mathf.clamp(h, 2, graphics:getHeight())

	self.buffer:resize(w, h)

	self.buffer:begin(Color.clear)
	renderer:draw()
end

function Pixelator.register(self: Pixelator)
	Draw.draw(Layer["end"], self.finish)
end

function Pixelator.enabled(_self: Pixelator): boolean
	return Vars.renderer.pixelate
end

function Pixelator.dispose(self: Pixelator)
	self.buffer:dispose()
end

return Pixelator
