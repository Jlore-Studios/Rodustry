--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Radar.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- A rotating dish that pushes back the fog: its reveal radius grows to fogRadius over discoveryTime
-- once it has power.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (drawPlace, and the
-- building's draw and drawSelect; the base and glow regions stay nil). icons hands back the base region and the region,
-- upstream's pair.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EnumSet = require("../../../arc/struct/EnumSet")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Radar = setmetatable({}, Block)
Radar.__index = Radar

export type Radar = any

local function notPorted(what: string): never
	error(`Radar: not yet ported ({what})`, 3)
end

-- The fog controller, which a game with a world has.
local function fogControl(): any
	local found: any = Vars.fogControl
	if found == nil then
		return notPorted("Vars.fogControl")
	end
	return found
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

function Radar.drawPlace(self: Radar, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	Drawf.dashCircle(
		x * Vars.tilesize + self.offset,
		y * Vars.tilesize + self.offset,
		self.fogRadius * Vars.tilesize,
		Pal.accent
	)
end

-- Upstream's inner class RadarBuild. Its field progress shares its name with the method, so it is progressField.
local RadarBuild: any = setmetatable({}, Building)
RadarBuild.__index = RadarBuild
Radar.RadarBuild = RadarBuild
Radar.buildClass = RadarBuild

function RadarBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
	self.lastRadius = 0
	self.smoothEfficiency = 1
	self.totalProgressField = 0
end

function RadarBuild.fogRadius(self: any): number
	return f32(f32(self.block.fogRadius * self.progressField) * self.smoothEfficiency)
end

function RadarBuild.updateTile(self: any)
	self.smoothEfficiency = Mathf.lerpDelta(self.smoothEfficiency, self.efficiency, f32(0.05))

	if math.abs(f32(self:fogRadius() - self.lastRadius)) >= 0.5 then
		fogControl():forceUpdate(self.team, self)
		self.lastRadius = self:fogRadius()
	end

	self.progressField = f32(self.progressField + f32(self:edelta() / self.block.discoveryTime))
	self.progressField = Mathf.clamp(self.progressField)

	self.totalProgressField = f32(self.totalProgressField + f32(self.efficiency * self:edelta()))
end

function RadarBuild.canPickup(_self: any): boolean
	return false
end

function RadarBuild.drawSelect(self: any)
	Drawf.dashCircle(self.x, self.y, self:fogRadius() * Vars.tilesize, Pal.accent)
end

function RadarBuild.draw(self: any)
	local block = self.block
	local angle = block.rotateSpeed * self.totalProgressField
	Draw.rect(block.baseRegion, self.x, self.y)
	Draw.rect(block.region, self.x, self.y, angle)

	local glow = block.glowColor.a * (1 - block.glowMag + Mathf.absin(block.glowScl, block.glowMag))
	Drawf.additive(block.glowRegion, block.glowColor, glow, self.x, self.y, angle, Layer.blockAdditive)
end

function RadarBuild.progress(self: any): number
	return self.progressField
end

function RadarBuild.write(self: any, write: any)
	Building.write(self, write)

	write:f(self.progressField)
end

function RadarBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	self.progressField = read:f()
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
