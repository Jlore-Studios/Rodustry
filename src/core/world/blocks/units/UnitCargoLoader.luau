--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitCargoLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the bar's contents; the fields warmup and totalProgress take a Field suffix.

-- Builds its tethered cargo drone, a manifold by default, which flies
-- this block's items out to the unload points. It holds its items for
-- the drone, so it never outputs them itself.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - The drone, which is UnitType.create's (units' lane).
--   - Rendering: draw while it makes a drone (Drawf.construct, view's lane). UI: the units bar's contents.
local Block = require("../../Block")
local Building = require("../../../entities/Building")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EntityProcess = require("../../../entities/EntityProcess")
local Fx = require("../../../content/Fx")
local Groups = require("../../../gen/Groups")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Sounds = require("../../../gen/Sounds")
local Time = require("../../../arc/util/Time")
local Units = require("../../../entities/Units")
local UnitTetherBlock = require("../UnitTetherBlock")
local UnitTypes = require("../../../content/UnitTypes")
local Vars = require("../../../Vars")

-- Its forms that draw a block or a unit under construction take more arguments than the one the view lane has so far.
local drawConstruct: any = Drawf.construct

local f32 = Num.f32

local UnitCargoLoader = setmetatable({}, Block)
UnitCargoLoader.__index = UnitCargoLoader

export type UnitCargoLoader = any

local function notPorted(what: string): never
	error(`UnitCargoLoader: not yet ported ({what})`, 3)
end

function UnitCargoLoader.construct(self: UnitCargoLoader, name: string)
	Block.construct(self, name)
	self.unitType = UnitTypes.manifold
	self.unitBuildTime = f32(60 * 8)

	self.polyStroke = f32(1.8)
	self.polyRadius = 8
	self.polySides = 6
	self.polyRotateSpeed = 1
	self.polyColor = Pal.accent

	self.solid = true
	self.update = true
	self.hasItems = true
	self.itemCapacity = 200
	self.ambientSound = Sounds.loopUnitBuilding
end

function UnitCargoLoader.new(name: string): UnitCargoLoader
	local self = setmetatable({}, UnitCargoLoader)
	UnitCargoLoader.construct(self, name)
	return self
end

function UnitCargoLoader.outputsItems(_self: UnitCargoLoader): boolean
	return false
end

function UnitCargoLoader.setBars(self: UnitCargoLoader)
	Block.setBars(self)

	self:addBar("units", function(_entity: any): any
		return notPorted("UI")
	end)
end

function UnitCargoLoader.canPlaceOn(self: UnitCargoLoader, tile: any, team: any, rotation: number): boolean
	return Block.canPlaceOn(self, tile, team, rotation) and Units.canCreate(team, self.unitType)
end

function UnitCargoLoader.drawPlace(self: UnitCargoLoader, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	if not Units.canCreate(Vars.player:team(), self.unitType) then
		self:drawPlaceText(Core.bundle:get("bar.cargounitcap"), x, y, valid)
	end
end

-- UnitTransportSourceBuild (UnitTetherBlock): unit is the drone, and readUnitId the one a save names until the units
-- are read. totalProgress is a field and a method upstream, so the field is totalProgressField.
local UnitTransportSourceBuild = setmetatable({}, Building)
UnitTransportSourceBuild.__index = UnitTransportSourceBuild
UnitCargoLoader.UnitTransportSourceBuild = UnitTransportSourceBuild
UnitCargoLoader.buildClass = UnitTransportSourceBuild
UnitTransportSourceBuild[UnitTetherBlock :: any] = true

export type UnitTransportSourceBuild = any

function UnitTransportSourceBuild.construct(self: UnitTransportSourceBuild, block: any)
	Building.construct(self, block)
	--needs to be "unboxed" after reading, since units are read after buildings.
	self.readUnitId = -1
	self.buildProgress = 0
	self.totalProgressField = 0
	self.warmupField = 0
	self.readyness = 0
	self.unit = nil
end

function UnitTransportSourceBuild.updateTile(self: UnitTransportSourceBuild)
	local unitType = self.block.unitType
	--unit was lost/destroyed
	if self.unit ~= nil and (self.unit.dead or not self.unit:isAdded()) then
		self.unit = nil
	end

	if self.readUnitId ~= -1 then
		self.unit = Groups.unit:getByID(self.readUnitId)
		if self.unit ~= nil or not Vars.net:client() then
			self.readUnitId = -1
		end
	end

	self.warmupField = Mathf.approachDelta(self.warmupField, self.efficiency, f32(1 / 60))
	self.readyness = Mathf.approachDelta(self.readyness, if self.unit ~= nil then 1 else 0, f32(1 / 60))

	if self.unit == nil and Units.canCreate(self.team, unitType) then
		self.buildProgress = f32(self.buildProgress + f32(self:edelta() / self.block.unitBuildTime))
		self.totalProgressField = f32(self.totalProgressField + self:edelta())

		if self.buildProgress >= 1 then
			if not Vars.net:client() then
				local unit = unitType:create(self.team)
				self.unit = unit
				if EntityProcess.is(unit, "BuildingTetherComp") then
					unit.building = self
				end
				unit:set(self.x, self.y)
				unit.rotation = 90
				unit:add()
				UnitCargoLoader.unitTetherBlockSpawned(self.tile, unit.id)
			end
		end
	end
end

function UnitTransportSourceBuild.spawned(self: UnitTransportSourceBuild, id: number)
	Fx.spawn:at(self.x, self.y)
	self.buildProgress = 0
	if Vars.net:client() then
		self.readUnitId = id
	end
end

function UnitTransportSourceBuild.acceptItem(self: UnitTransportSourceBuild, _source: any, _item: any): boolean
	return self.items:total() < self.block.itemCapacity
end

function UnitTransportSourceBuild.shouldConsume(self: UnitTransportSourceBuild): boolean
	return self.unit == nil
end

function UnitTransportSourceBuild.draw(self: UnitTransportSourceBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)
	if self.unit == nil then
		Draw.draw(Layer.blockOver, function()
			--TODO make sure it looks proper
			drawConstruct(
				self,
				block.unitType.fullIcon,
				0,
				self.buildProgress,
				self.warmupField,
				self.totalProgressField
			)
		end)
	else
		Draw.z(Layer.bullet - 0.01)
		Draw.color(block.polyColor)
		Lines.stroke(block.polyStroke * self.readyness)
		Lines.poly(self.x, self.y, block.polySides, block.polyRadius, f32(Time.time * block.polyRotateSpeed))
		Draw.reset()
		Draw.z(Layer.block)
	end
end

function UnitTransportSourceBuild.totalProgress(self: UnitTransportSourceBuild): number
	return self.totalProgressField
end

function UnitTransportSourceBuild.progress(self: UnitTransportSourceBuild): number
	return self.buildProgress
end

function UnitTransportSourceBuild.write(self: UnitTransportSourceBuild, write: any)
	Building.write(self, write)

	write:i(if self.unit == nil then -1 else self.unit.id)
end

function UnitTransportSourceBuild.read(self: UnitTransportSourceBuild, read: any, revision: number)
	Building.read(self, read, revision)

	self.readUnitId = read:i()
end

-- Upstream's server remote (Call.unitTetherBlockSpawned): the drone of the tile's building is out. Sending it is
-- src/net's.
function UnitCargoLoader.unitTetherBlockSpawned(tile: any, id: number)
	if tile == nil or type(tile.build) ~= "table" or tile.build[UnitTetherBlock] ~= true then
		return
	end
	tile.build:spawned(id)
end

-- Whether x is a UnitCargoLoader: its class, or a superclass of its class, is UnitCargoLoader.
function UnitCargoLoader.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitCargoLoader then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitCargoLoader
