--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Blending.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the blend factors; apply needs Gl.

-- Blending modes, can be instantiated to make custom blending.
--
-- Partial (port/status.json): the four blend factors and the three shared modes are data, held to Java's by
-- drawers.json. apply drives Gl, which the pure core doesn't have, so it errors "not yet ported"; disabled's
-- apply override (Gl.disable) errors the same way, so disabled is a plain instance here. The Gl constants
-- (srcAlpha 0x0302, oneMinusSrcAlpha 0x0303, one 1) are written as their values.
local Blending = {}
Blending.__index = Blending

type Fields = {
	src: number,
	dst: number,
	srcAlpha: number,
	dstAlpha: number,
}

export type Blending = typeof(setmetatable({} :: Fields, Blending))

local function notPorted(what: string): never
	error(`Blending: not yet ported ({what})`, 3)
end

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

-- Enables/disables blending and sets the correct GL blend function.
function Blending.apply(_self: Blending)
	return notPorted("Gl")
end

Blending.normal = Blending.new(0x0302, 0x0303, 1, 0x0303)
Blending.additive = Blending.new(0x0302, 1, 1, 0x0303)
Blending.disabled = Blending.new(0x0302, 0x0303, 1, 0x0303)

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
