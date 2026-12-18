--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ShockMine.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building, drawing or stats.

-- A mine an enemy unit sets off by stepping on it: lightning tendrils in every direction, and a
-- ring of bullets if it has a bullet type. It damages itself as it fires.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ShockMineBuild comes with the buildings, and with it the trigger.
--   - Rendering: the team region, which stays nil. Stats: setStats.
local Block = require("../../Block")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")

local f32 = Num.f32

local ShockMine = setmetatable({}, Block)
ShockMine.__index = ShockMine

export type ShockMine = any

local function notPorted(what: string): never
	error(`ShockMine: not yet ported ({what})`, 3)
end

function ShockMine.construct(self: ShockMine, name: string)
	Block.construct(self, name)
	self.timerDamage = self.timers
	self.timers += 1

	self.cooldown = 80
	self.tileDamage = 5
	self.damage = 13
	self.length = 10
	self.tendrils = 6
	self.lightningColor = Pal.lancerLaser
	self.shots = 6
	self.inaccuracy = 0
	self.bullet = nil
	self.teamAlpha = f32(0.3)
	self.teamRegion = nil

	self.update = false
	self.destructible = true
	self.solid = false
	self.targetable = false
end

function ShockMine.new(name: string): ShockMine
	local self = setmetatable({}, ShockMine)
	ShockMine.construct(self, name)
	return self
end

function ShockMine.setStats(_self: ShockMine)
	notPorted("Stats")
end

-- Whether x is a ShockMine: its class, or a superclass of its class, is ShockMine.
function ShockMine.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShockMine then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShockMine
