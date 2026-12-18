--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Radar.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and icons; no building or drawing.

-- A rotating dish that pushes back the fog: its reveal radius grows to fogRadius over discoveryTime
-- once it has power.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: RadarBuild comes with the buildings, and with it the fog itself.
--   - Rendering: drawPlace and the base and glow regions, which stay nil. icons still hands back the
--     base region and the region, upstream's pair.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local EnumSet = require("../../../arc/struct/EnumSet")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")

local f32 = Num.f32

local Radar = setmetatable({}, Block)
Radar.__index = Radar

export type Radar = any

local function notPorted(what: string): never
	error(`Radar: not yet ported ({what})`, 3)
end

function Radar.construct(self: Radar, name: string)
	Block.construct(self, name)
	self.discoveryTime = 60 * 10
	self.rotateSpeed = 2

	self.baseRegion = nil
	self.glowRegion = nil

	self.glowColor = Pal.turretHeat
	self.glowScl = 5
	self.glowMag = f32(0.6)

	self.update = true
	self.solid = true
	self.flags = EnumSet.of(BlockFlag.hasFogRadius)
	self.outlineIcon = true
	self.fogRadius = 10
end

function Radar.new(name: string): Radar
	local self = setmetatable({}, Radar)
	Radar.construct(self, name)
	return self
end

function Radar.icons(self: Radar): { any }
	return { self.baseRegion, self.region }
end

function Radar.drawPlace(_self: Radar, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

-- Whether x is a Radar: its class, or a superclass of its class, is Radar.
function Radar.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Radar then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Radar
