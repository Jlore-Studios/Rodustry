--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/LongPowerNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- A power node with a far longer reach, drawn with its own beam and a glow that breathes
-- while it holds a link; it draws no range ring.
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Drawf = require("../../../graphics/Drawf")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local PowerNode = require("./PowerNode")
local Tmp = require("../../../arc/util/Tmp")

local f32 = Num.f32

local LongPowerNode = setmetatable({}, PowerNode)
LongPowerNode.__index = LongPowerNode

export type LongPowerNode = any

function LongPowerNode.construct(self: LongPowerNode, name: string)
	PowerNode.construct(self, name)
	self.glow = nil
	self.glowColor = Color.valueOf("cbfd81"):aFloat(f32(0.45))
	self.glowScl = 16
	self.glowMag = f32(0.6)

	self.drawRange = false
end

function LongPowerNode.new(name: string): LongPowerNode
	local self = setmetatable({}, LongPowerNode)
	LongPowerNode.construct(self, name)
	return self
end

function LongPowerNode.load(self: LongPowerNode)
	PowerNode.load(self)

	local atlas = Core.atlas
	self.laser = atlas:find(self.name .. "-beam", atlas:find("power-beam"))
	self.laserEnd = atlas:find(self.name .. "-beam-end", atlas:find("power-beam-end"))
end

-- Upstream's inner class LongPowerNodeBuild. Its field warmup shares its name with the method
-- warmup(), so the field is warmupField.
local LongPowerNodeBuild: any = setmetatable({}, PowerNode.PowerNodeBuild)
LongPowerNodeBuild.__index = LongPowerNodeBuild
LongPowerNode.LongPowerNodeBuild = LongPowerNodeBuild
LongPowerNode.buildClass = LongPowerNodeBuild

function LongPowerNodeBuild.construct(self: any, block: any)
	PowerNode.PowerNodeBuild.construct(self, block)
	self.warmupField = 0
end

function LongPowerNodeBuild.updateTile(self: any)
	PowerNode.PowerNodeBuild.updateTile(self)

	self.warmupField = Mathf.lerpDelta(self.warmupField, if self.power.links.size > 0 then 1 else 0, f32(0.05))
end

function LongPowerNodeBuild.draw(self: any)
	PowerNode.PowerNodeBuild.draw(self)

	if self.warmupField > f32(0.001) then
		local block = self.block
		Drawf.additive(
			block.glow,
			Tmp.c1
				:set(block.glowColor)
				:mula(self.warmupField)
				:mula(f32(f32(1 - block.glowMag) + Mathf.absin(block.glowScl, block.glowMag))),
			self.x,
			self.y
		)
	end
end

-- Whether x is a LongPowerNode: its class, or a superclass of its class, is LongPowerNode.
function LongPowerNode.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LongPowerNode then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LongPowerNode
