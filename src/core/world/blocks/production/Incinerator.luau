--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Incinerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the drawing.

-- A powered block that burns whatever items and incinerable liquids are fed into it once
-- its building is hot, with a flame drawn in flameColor.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: IncineratorBuild is whole but for its drawing.
--     It runs on Building's behavior, which the world lane is porting: until that lands
--     an update errors, and tests/productionreplay.luau holds only the rest to Java.
local Block = require("../../Block")
local BlockStatus = require("../../meta/BlockStatus")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Fx = require("../../../content/Fx")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")

local f32 = Num.f32

local Incinerator = setmetatable({}, Block)
Incinerator.__index = Incinerator

export type Incinerator = any

local function notPorted(what: string): never
	error(`Incinerator: not yet ported ({what})`, 3)
end

function Incinerator.construct(self: Incinerator, name: string)
	Block.construct(self, name)
	self.effect = Fx.fuelburn
	self.flameColor = Color.valueOf("ffad9d")

	self.hasPower = true
	self.hasLiquids = true
	self.update = true
	self.solid = true
end

function Incinerator.new(name: string): Incinerator
	local self = setmetatable({}, Incinerator)
	Incinerator.construct(self, name)
	return self
end

-- Java's Incinerator.IncineratorBuild.
local IncineratorBuild: any = setmetatable({}, Building)
IncineratorBuild.__index = IncineratorBuild
Incinerator.IncineratorBuild = IncineratorBuild
Incinerator.buildClass = IncineratorBuild

function IncineratorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.heat = 0
end

function IncineratorBuild.updateTile(self: any)
	self.heat = Mathf.approachDelta(self.heat, self.efficiency, f32(0.04))
end

function IncineratorBuild.status(self: any): any
	return if not self.enabled
		then BlockStatus.logicDisable
		elseif self.heat > 0.5 then BlockStatus.active
		else BlockStatus.noInput
end

function IncineratorBuild.draw(_self: any)
	notPorted("rendering")
end

function IncineratorBuild.handleItem(self: any, _source: any, _item: any)
	if Mathf.chance(0.3) then
		self.block.effect:at(self.x, self.y)
	end
end

function IncineratorBuild.acceptItem(self: any, _source: any, _item: any): boolean
	return self.heat > 0.5 and self.enabled
end

function IncineratorBuild.handleLiquid(self: any, _source: any, _liquid: any, _amount: number)
	if Mathf.chance(0.02) then
		self.block.effect:at(self.x, self.y)
	end
end

function IncineratorBuild.acceptLiquid(self: any, _source: any, liquid: any): boolean
	return self.heat > 0.5 and liquid.incinerable and self.enabled
end

-- Whether x is an Incinerator: its class, or a superclass of its class, is Incinerator.
function Incinerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Incinerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Incinerator
