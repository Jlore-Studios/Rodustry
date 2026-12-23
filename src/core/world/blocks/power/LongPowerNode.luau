--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/LongPowerNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and LongPowerNodeBuild; no rendering.

-- A power node with a far longer reach, drawn with its own beam and a glow that breathes
-- while it holds a link; it draws no range ring.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: load, which finds the beam regions in the atlas, and the building's draw. The glow region stays
--     nil, as every block's regions do.
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local PowerNode = require("./PowerNode")

local f32 = Num.f32

local LongPowerNode = setmetatable({}, PowerNode)
LongPowerNode.__index = LongPowerNode

export type LongPowerNode = any

local function notPorted(what: string): never
	error(`LongPowerNode: not yet ported ({what})`, 3)
end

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

function LongPowerNode.load(_self: LongPowerNode)
	notPorted("rendering")
end

-- Upstream's inner class LongPowerNodeBuild. Its field warmup shares its name with the method
-- warmup(), so the field is warmupField.
local LongPowerNodeBuild: any = setmetatable({}, PowerNode.PowerNodeBuild)
LongPowerNodeBuild.__index = LongPowerNodeBuild
LongPowerNode.LongPowerNodeBuild = LongPowerNodeBuild

function LongPowerNodeBuild.new(): any
	local self = setmetatable(Building.new() :: any, LongPowerNodeBuild)
	self.warmupField = 0
	return self
end

function LongPowerNodeBuild.updateTile(self: any)
	PowerNode.PowerNodeBuild.updateTile(self)

	self.warmupField = Mathf.lerpDelta(self.warmupField, if self.power.links.size > 0 then 1 else 0, f32(0.05))
end

function LongPowerNodeBuild.draw(_self: any)
	notPorted("rendering")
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
