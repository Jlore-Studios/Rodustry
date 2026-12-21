--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawHeatRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; the three constructors are one, told apart by their argument.

-- A heat crafter's glow region on the additive layer, by held heat. DrawBlock's header covers what is
-- partial. A number argument is the layer constructor and a string the suffix one, as Java's overloads
-- split them.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawHeatRegion = setmetatable({}, DrawBlock)
DrawHeatRegion.__index = DrawHeatRegion

export type DrawHeatRegion = any

local function notPorted(what: string): never
	error(`DrawHeatRegion: not yet ported ({what})`, 3)
end

function DrawHeatRegion.construct(self: DrawHeatRegion, arg: any?)
	DrawBlock.construct(self)
	self.color = Color.new(1, f32(0.22), f32(0.22), f32(0.8))
	self.pulse = f32(0.3)
	self.pulseScl = f32(10)
	self.layer = Layer.blockAdditive

	self.heat = nil
	self.suffix = "-glow"

	if type(arg) == "number" then
		self.layer = f32(arg)
	elseif type(arg) == "string" then
		self.suffix = arg
	end
end

function DrawHeatRegion.new(arg: any?): DrawHeatRegion
	local self = setmetatable({}, DrawHeatRegion)
	DrawHeatRegion.construct(self, arg)
	return self
end

function DrawHeatRegion.draw(_self: DrawHeatRegion, _build: any)
	return notPorted("rendering")
end

function DrawHeatRegion.load(_self: DrawHeatRegion, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawHeatRegion: its class, or a superclass of its class, is DrawHeatRegion.
function DrawHeatRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawHeatRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawHeatRegion
