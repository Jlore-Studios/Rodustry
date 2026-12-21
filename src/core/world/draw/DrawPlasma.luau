--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPlasma.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; load errors at the atlas past emitLight.

-- Layered spinning plasma regions over DrawFlame's light fields. DrawBlock's header covers what is
-- partial: load sets emitLight, then errors on Core.atlas before the regions are found, and draw and
-- drawLight error on rendering.
local Color = require("../../arc/graphics/Color")
local DrawFlame = require("./DrawFlame")

local DrawPlasma = setmetatable({}, DrawFlame)
DrawPlasma.__index = DrawPlasma

export type DrawPlasma = any

local function notPorted(what: string): never
	error(`DrawPlasma: not yet ported ({what})`, 3)
end

function DrawPlasma.construct(self: DrawPlasma)
	DrawFlame.construct(self)
	self.x = 0
	self.y = 0
	self.regions = nil
	self.suffix = "-plasma-"
	self.plasmas = 4

	self.plasma1 = Color.valueOf("ffd06b")
	self.plasma2 = Color.valueOf("ff361b")
end

function DrawPlasma.new(): DrawPlasma
	local self = setmetatable({}, DrawPlasma)
	DrawPlasma.construct(self)
	return self
end

function DrawPlasma.load(_self: DrawPlasma, block: any)
	block.emitLight = true
	return notPorted("Core.atlas")
end

function DrawPlasma.drawLight(_self: DrawPlasma, _build: any)
	return notPorted("rendering")
end

function DrawPlasma.draw(_self: DrawPlasma, _build: any)
	return notPorted("rendering")
end

-- Whether x is a DrawPlasma: its class, or a superclass of its class, is DrawPlasma.
function DrawPlasma.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPlasma then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPlasma
