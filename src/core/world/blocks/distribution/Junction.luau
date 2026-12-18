--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Junction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building or stats.

-- The conveyors' crossing: an item keeps its direction, buffered capacity deep
-- per side and crossing in speed ticks.
--
-- The translation: Junction's public int capacity shares its name with nothing
-- here (Conveyor's is its own module field), so it keeps it.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: JunctionBuild, upstream's inner class, comes with the
--     buildings, and with it the DirectionalItemBuffer it holds.
--   - Stats: setStats.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Num = require("../../../java/Num")

local f32 = Num.f32

local Junction = setmetatable({}, Block)
Junction.__index = Junction

export type Junction = any

local function notPorted(what: string): never
	error(`Junction: not yet ported ({what})`, 3)
end

function Junction.construct(self: Junction, name: string)
	Block.construct(self, name)
	self.speed = f32(26) --frames taken to go through this junction
	self.capacity = 6
	self.displayedSpeed = f32(13)

	self.update = true
	self.solid = false
	self.underBullets = true
	self.group = BlockGroup.transportation
	self.unloadable = false
	self.noUpdateDisabled = true
	self.drawCached = true
	self.drawDynamic = false
end

function Junction.new(name: string): Junction
	local self = setmetatable({}, Junction)
	Junction.construct(self, name)
	return self
end

function Junction.setStats(_self: Junction)
	notPorted("Stats")
end

function Junction.outputsItems(_self: Junction): boolean
	return true
end

-- Whether x is a Junction: its class, or a superclass of its class, is Junction.
function Junction.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Junction then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Junction
