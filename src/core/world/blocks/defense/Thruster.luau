--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Thruster.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- A rotatable wall whose top region is drawn at its rotation.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (drawPlanRegion,
-- icons and the building's drawCached; the top region stays nil, as every block's regions do).
local Draw = require("../../../arc/graphics/g2d/Draw")
local Wall = require("./Wall")

local Thruster = setmetatable({}, Wall)
Thruster.__index = Thruster

export type Thruster = any

function Thruster.construct(self: Thruster, name: string)
	Wall.construct(self, name)
	self.topRegion = nil

	self.rotate = true
	self.quickRotate = false
end

function Thruster.new(name: string): Thruster
	local self = setmetatable({}, Thruster)
	Thruster.construct(self, name)
	return self
end

function Thruster.drawPlanRegion(self: Thruster, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
end

function Thruster.icons(self: Thruster): { any }
	return { self.region, self.topRegion }
end

-- Upstream's inner class ThrusterBuild.
local ThrusterBuild: any = setmetatable({}, Wall.WallBuild)
ThrusterBuild.__index = ThrusterBuild
Thruster.ThrusterBuild = ThrusterBuild
Thruster.buildClass = ThrusterBuild

function ThrusterBuild.drawCached(self: any)
	Draw.rect(self.block.region, self.x, self.y)
	Draw.rect(self.block.topRegion, self.x, self.y, self:rotdeg())
end

-- Whether x is a Thruster: its class, or a superclass of its class, is Thruster.
function Thruster.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Thruster then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Thruster
