--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Fracker.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and setStats; no building.

-- A solid pump that eats an item every itemUseTime ticks to frack liquid out of ground
-- that has it to give (Env.groundOil).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: FrackerBuild, upstream's inner class, comes with the buildings, and
--     with it the item use.
--   - The sounds are nil, as every block's are.
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local SolidPump = require("./SolidPump")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local Fracker = setmetatable({}, SolidPump)
Fracker.__index = Fracker

export type Fracker = any

function Fracker.construct(self: Fracker, name: string)
	SolidPump.construct(self, name)
	self.itemUseTime = f32(100)

	self.hasItems = true
	self.ambientSound = nil -- Sounds.loopDrill (sounds aren't ported)
	self.ambientSoundVolume = f32(0.03)
	self.envRequired = Num.int32(bit32.bor(self.envRequired, Env.groundOil))
end

function Fracker.new(name: string): Fracker
	local self = setmetatable({}, Fracker)
	Fracker.construct(self, name)
	return self
end

function Fracker.setStats(self: Fracker)
	self.stats.timePeriod = self.itemUseTime
	SolidPump.setStats(self)

	self.stats:add(Stat.productionTime, f32(self.itemUseTime / 60), StatUnit.seconds)
end

-- Whether x is a Fracker: its class, or a superclass of its class, is Fracker.
function Fracker.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Fracker then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Fracker
