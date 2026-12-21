--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/PowerVoid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: translated to Luau.

-- The sandbox power sink: it draws every float of power its graph can
-- give (a consumer of Float.MAX_VALUE a tick, unbuffered), and hides the
-- resulting power-use stat and its status light. It has no building of
-- its own upstream: PowerBlock's does the drawing on the graph.
local Env = require("../../meta/Env")
local PowerBlock = require("../power/PowerBlock")
local Stat = require("../../meta/Stat")

local PowerVoid = setmetatable({}, PowerBlock)
PowerVoid.__index = PowerVoid

export type PowerVoid = any

function PowerVoid.construct(self: PowerVoid, name: string)
	PowerBlock.construct(self, name)
	self:consumePower(3.4028234663852886e38) -- Float.MAX_VALUE
	self.envEnabled = Env.any
	self.enableDrawStatus = false
end

function PowerVoid.new(name: string): PowerVoid
	local self = setmetatable({}, PowerVoid)
	PowerVoid.construct(self, name)
	return self
end

function PowerVoid.setStats(self: PowerVoid)
	PowerBlock.setStats(self)
	self.stats:remove(Stat.powerUse)
end

-- Whether x is a PowerVoid: its class, or a superclass of its class, is PowerVoid.
function PowerVoid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerVoid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerVoid
