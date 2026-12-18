--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Router.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building.

-- One item in, one item out to a neighbour in turn, at most one held and one every
-- speed ticks at full rate. Its building carries a proxy unit a player can aim
-- (upstream's ControlBlock, beside this module's own).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: RouterBuild, upstream's inner class, comes with the buildings,
--     and with it the round-robin and the proxy unit.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Num = require("../../../java/Num")

local f32 = Num.f32

local Router = setmetatable({}, Block)
Router.__index = Router

export type Router = any

function Router.construct(self: Router, name: string)
	Block.construct(self, name)
	self.speed = f32(8)

	self.solid = false
	self.underBullets = true
	self.update = true
	self.hasItems = true
	self.itemCapacity = 1
	self.group = BlockGroup.transportation
	self.unloadable = false
	self.noUpdateDisabled = true
	self.drawCached = true
	self.drawDynamic = false
end

function Router.new(name: string): Router
	local self = setmetatable({}, Router)
	Router.construct(self, name)
	return self
end

-- Whether x is a Router: its class, or a superclass of its class, is Router.
function Router.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Router then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Router
