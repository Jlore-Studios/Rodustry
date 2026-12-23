--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/PowerSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none.

-- The sandbox power source: a power node that feeds its graph
-- powerProduction a tick for free, links to a hundred nodes, and keeps
-- drawing itself while disabled. The content source's production is a
-- million a second (Blocks); the class default is upstream's 10000.
local Env = require("../../meta/Env")
local PowerNode = require("../power/PowerNode")

local PowerSource = setmetatable({}, PowerNode)
PowerSource.__index = PowerSource

export type PowerSource = any

function PowerSource.construct(self: PowerSource, name: string)
	PowerNode.construct(self, name)
	self.powerProduction = 10000

	self.maxNodes = 100
	self.outputsPower = true
	self.consumesPower = false
	self.drawDisabled = true
	--TODO maybe don't?
	self.envEnabled = Env.any
end

function PowerSource.new(name: string): PowerSource
	local self = setmetatable({}, PowerSource)
	PowerSource.construct(self, name)
	return self
end

-- Upstream's inner class PowerSourceBuild. A building's block is its outer instance.
local PowerNodeBuild: any = PowerNode.PowerNodeBuild
local PowerSourceBuild: any = setmetatable({}, PowerNodeBuild)
PowerSourceBuild.__index = PowerSourceBuild
PowerSource.PowerSourceBuild = PowerSourceBuild
PowerSource.buildClass = PowerSourceBuild

function PowerSourceBuild.onProximityUpdate(self: any)
	PowerNodeBuild.onProximityUpdate(self)
	if not self:allowUpdate() then
		self.enabled = false
	end
end

function PowerSourceBuild.getPowerProduction(self: any): number
	return if self.enabled then self.block.powerProduction else 0
end

-- Whether x is a PowerSource: its class, or a superclass of its class, is PowerSource.
function PowerSource.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerSource then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerSource
