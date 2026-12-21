--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/SolidPump.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, canPump, canPlaceOn, setStats and the bar slots; no building or drawer.

-- A pump that makes its result liquid from solid ground, faster where the ground carries
-- its attribute: its building adds result at a rate over the valid tiles under it.
--
-- The translation: a Tile is read through its ported methods, as Pump's are, and a floor's
-- attributes are its Attributes (Attributes.get). result reads Liquids.water when the
-- constructor runs, so a pump made before the content loads holds nil, as LiquidStack's
-- default does.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: SolidPumpBuild, upstream's inner class, comes with the buildings.
--   - Rendering: the rotator region stays nil, drawPlace draws (and reads the world
--     through sumAttribute and percentSolid), and icons hands the regions back unset.
--   - UI: setBars' efficiency bar is stored under its name, its contents
--     error, as every bar's do.
local Block = require("../../Block")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Liquids = require("../../../content/Liquids")
local Num = require("../../../java/Num")
local Pump = require("./Pump")
local Stat = require("../../meta/Stat")

local f32 = Num.f32

local SolidPump = setmetatable({}, Pump)
SolidPump.__index = SolidPump

export type SolidPump = any

local function notPorted(what: string): never
	error(`SolidPump: not yet ported ({what})`, 3)
end

function SolidPump.construct(self: SolidPump, name: string)
	Pump.construct(self, name)
	self.result = Liquids.water
	self.updateEffect = Fx.none
	self.updateEffectChance = f32(0.02)
	self.rotateSpeed = f32(1)
	self.baseEfficiency = f32(1)
	-- Attribute that is checked when calculating output.
	self.attribute = nil

	self.rotatorRegion = nil

	self.hasPower = true
	--only supports ground by default
	self.envEnabled = Env.terrestrial
end

function SolidPump.new(name: string): SolidPump
	local self = setmetatable({}, SolidPump)
	SolidPump.construct(self, name)
	return self
end

function SolidPump.drawPlace(_self: SolidPump, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function SolidPump.setBars(self: SolidPump)
	Pump.setBars(self)
	self:addBar("efficiency", function(_entity: any): any
		return notPorted("UI")
	end)
end

function SolidPump.setStats(self: SolidPump)
	Pump.setStats(self)

	self.stats:remove(Stat.output)
	self.stats:add(Stat.output, self.result, f32(60 * self.pumpAmount), true)
	if self.attribute ~= nil then
		self.stats:add(
			if self.baseEfficiency > f32(0.0001) then Stat.affinities else Stat.tiles,
			self.attribute,
			self.floating,
			1,
			self.baseEfficiency <= f32(0.001)
		)
	end
end

function SolidPump.canPlaceOn(self: SolidPump, tile: any, _team: any, _rotation: number): boolean
	local sum = f32(0)
	for _, t in tile:getLinkedTilesAs(self, Block.tempTiles) do
		sum = f32(
			sum
				+ if self:canPump(t)
					then f32(
						self.baseEfficiency
							+ if self.attribute ~= nil then t:floor().attributes:get(self.attribute) else 0
					)
					else 0
		)
	end
	return sum > f32(0.00001)
end

function SolidPump.outputsItems(_self: SolidPump): boolean
	return false
end

function SolidPump.canPump(_self: SolidPump, tile: any): boolean
	return tile ~= nil and not tile:floor().isLiquid
end

function SolidPump.icons(self: SolidPump): { any }
	return { self.region, self.rotatorRegion, self.topRegion }
end

-- Whether x is a SolidPump: its class, or a superclass of its class, is SolidPump.
function SolidPump.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SolidPump then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SolidPump
