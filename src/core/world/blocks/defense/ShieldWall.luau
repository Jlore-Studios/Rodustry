--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ShieldWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and init; no building, drawing or stats.

-- A wall with a shield of its own: damage drains the shield first, the shield regrows while it is up,
-- and a drained shield stays down for breakCooldown.
--
-- The translation: glowColor's a(0.5) is Color's aFloat beside its a field.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ShieldWallBuild comes with the buildings, and with it the shield itself.
--   - Stats: setStats. Rendering: the glow region stays nil, as every block's regions do.
local Color = require("../../../arc/graphics/Color")
local Num = require("../../../java/Num")
local Wall = require("./Wall")

local f32 = Num.f32

local ShieldWall = setmetatable({}, Wall)
ShieldWall.__index = ShieldWall

export type ShieldWall = any

local function notPorted(what: string): never
	error(`ShieldWall: not yet ported ({what})`, 3)
end

function ShieldWall.construct(self: ShieldWall, name: string)
	Wall.construct(self, name)
	self.shieldHealth = 900
	self.breakCooldown = 60 * 10
	self.regenSpeed = 2

	self.glowColor = Color.valueOf("ff7531"):aFloat(f32(0.5))
	self.glowMag = f32(0.6)
	self.glowScl = 8

	self.glowRegion = nil

	self.update = true
end

function ShieldWall.new(name: string): ShieldWall
	local self = setmetatable({}, ShieldWall)
	ShieldWall.construct(self, name)
	return self
end

function ShieldWall.setStats(_self: ShieldWall)
	notPorted("Stats")
end

function ShieldWall.init(self: ShieldWall)
	Wall.init(self)
	self.drawDynamic = true
end

-- Whether x is a ShieldWall: its class, or a superclass of its class, is ShieldWall.
function ShieldWall.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShieldWall then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShieldWall
