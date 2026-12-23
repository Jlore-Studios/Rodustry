--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawHeatRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the three constructors are one, told apart by their argument.

-- A heat crafter's glow region on the additive layer, by held heat. A number argument is the layer constructor and a
-- string the suffix one, as Java's overloads split them.
local Building = require("../../entities/Building")
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local lazy = require("../../java/lazy")

local f32 = Num.f32

-- HeatCrafter needs this folder, so it loads on the first draw (CLAUDE.md, rule 3).
local HeatCrafter = lazy(function(): any
	return (require :: any)("../blocks/production/HeatCrafter")
end)

local DrawHeatRegion = setmetatable({}, DrawBlock)
DrawHeatRegion.__index = DrawHeatRegion

export type DrawHeatRegion = any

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

function DrawHeatRegion.draw(self: DrawHeatRegion, build: any)
	Draw.z(Layer.blockAdditive)
	if Building.instanceOf(build, HeatCrafter().HeatCrafterBuild) and build.heat > 0 then
		local hc = build
		local z = Draw.z()
		if self.layer > 0 then
			Draw.z(self.layer)
		end
		Draw.blend(Blending.additive)
		Draw.color(
			self.color,
			Mathf.clamp(hc.heat / hc:heatRequirement())
				* (self.color.a * (1 - self.pulse + Mathf.absin(self.pulseScl, self.pulse)))
		)
		Draw.rect(self.heat, build.x, build.y)
		Draw.blend()
		Draw.color()
		Draw.z(z)
	end
end

function DrawHeatRegion.load(self: DrawHeatRegion, block: any)
	self.heat = Core.atlas:find(block.name .. self.suffix)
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
