--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ShockMine.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and setStats; no building or drawing.

-- A mine an enemy unit sets off by stepping on it: lightning tendrils in every direction, and a
-- ring of bullets if it has a bullet type. It damages itself as it fires.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ShockMineBuild comes with the buildings, and with it the trigger.
--   - Rendering: the team region, which stays nil. Stats: setStats' damage value formats
--     its bundle text into the table, so displaying it errors until the UI lands.
local Block = require("../../Block")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")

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
	self.teamTopRegion = nil -- Java's teamRegion, beside Block's own (ContentRegions)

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

function ShockMine.setStats(self: ShockMine)
	Block.setStats(self)
	-- The value is a StatValue (a function); displaying it needs the UI tables, as every StatValue's does.
	self.stats:add(Stat.damage, function(_table: any)
		notPorted("UI")
	end)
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
