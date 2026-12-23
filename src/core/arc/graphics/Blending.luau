--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Blending.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: apply is a step of the draw list: a renderer reads the factors.

-- Blending modes, can be instantiated to make custom blending.
--
-- The four blend factors and the three shared modes are data, held to Java's by drawers.json. Upstream's apply() sets
-- Gl's blend function from them, which whatever renders the draw list does here (tracker reason gl-rendering), and
-- disabled overrides it to turn blending off: a renderer tells it by identity. The Gl constants (srcAlpha 0x0302,
-- oneMinusSrcAlpha 0x0303, one 1) are written as their values. apply() gives this to the draw list, for the meshes after it.
local Gl = require("./Gl")

local Blending = {}
Blending.__index = Blending

type Fields = {
	src: number,
	dst: number,
	srcAlpha: number,
	dstAlpha: number,
}

export type Blending = typeof(setmetatable({} :: Fields, Blending))

function Blending.construct(self: Blending, src: number, dst: number, srcAlpha: number?, dstAlpha: number?)
	self.src = src
	self.dst = dst
	self.srcAlpha = if srcAlpha == nil then src else srcAlpha
	self.dstAlpha = if dstAlpha == nil then dst else dstAlpha
end

function Blending.new(src: number, dst: number, srcAlpha: number?, dstAlpha: number?): Blending
	local self = setmetatable({ src = 0, dst = 0, srcAlpha = 0, dstAlpha = 0 } :: Fields, Blending)
	Blending.construct(self, src, dst, srcAlpha, dstAlpha)
	return self
end

Blending.normal = Blending.new(0x0302, 0x0303, 1, 0x0303)
Blending.additive = Blending.new(0x0302, 1, 1, 0x0303)
Blending.disabled = Blending.new(0x0302, 0x0303, 1, 0x0303)

-- Enables/disables blending and sets the correct GL blend function.
function Blending.apply(self: Blending)
	Gl.blending(self)
end

-- Whether x is a Blending: its class, or a superclass of its class, is Blending.
function Blending.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Blending then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Blending
