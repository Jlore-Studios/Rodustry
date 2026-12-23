--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Thruster.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- A rotatable wall whose top region is drawn at its rotation.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (drawPlanRegion,
-- icons and the building's drawCached; the top region stays nil, as every block's regions do).
local Wall = require("./Wall")

local Thruster = setmetatable({}, Wall)
Thruster.__index = Thruster

export type Thruster = any

local function notPorted(what: string): never
	error(`Thruster: not yet ported ({what})`, 3)
end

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

function Thruster.drawPlanRegion(_self: Thruster, _plan: any, _list: any)
	notPorted("rendering")
end

function Thruster.icons(_self: Thruster): { any }
	return notPorted("rendering")
end

-- Upstream's inner class ThrusterBuild.
local ThrusterBuild: any = setmetatable({}, Wall.WallBuild)
ThrusterBuild.__index = ThrusterBuild
Thruster.ThrusterBuild = ThrusterBuild
Thruster.buildClass = ThrusterBuild

function ThrusterBuild.drawCached(_self: any)
	notPorted("rendering")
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
