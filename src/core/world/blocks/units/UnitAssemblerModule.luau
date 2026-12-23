--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitAssemblerModule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but getLink, which waits for BlockIndexer.

-- One dock of a unit assembler: it takes a payload in and passes it to
-- the assembler whose area it borders, and its tier, with the other
-- modules', picks the assembler's plan.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - getLink, and canPlaceOn with it, until Vars.indexer is there (pathfinding's lane).
local BlockFlag = require("../../meta/BlockFlag")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Layer = require("../../../graphics/Layer")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PayloadBlock = require("../payloads/PayloadBlock")
local Stat = require("../../meta/Stat")
local Vars = require("../../../Vars")

local UnitAssemblerModule = setmetatable({}, PayloadBlock)
UnitAssemblerModule.__index = UnitAssemblerModule

export type UnitAssemblerModule = any

local function notPorted(what: string): never
	error(`UnitAssemblerModule: not yet ported ({what})`, 3)
end

local f32 = Num.f32

function UnitAssemblerModule.construct(self: UnitAssemblerModule, name: string)
	PayloadBlock.construct(self, name)
	self.sideRegion1 = nil
	self.sideRegion2 = nil

	self.tier = 1

	self.rotate = true
	self.rotateDraw = false
	self.acceptsPayload = true
end

function UnitAssemblerModule.new(name: string): UnitAssemblerModule
	local self = setmetatable({}, UnitAssemblerModule)
	UnitAssemblerModule.construct(self, name)
	return self
end

function UnitAssemblerModule.setStats(self: UnitAssemblerModule)
	PayloadBlock.setStats(self)

	self.stats:add(Stat.moduleTier, self.tier)
end

function UnitAssemblerModule.drawPlace(
	self: UnitAssemblerModule,
	x: number,
	y: number,
	rotation: number,
	valid: boolean
)
	PayloadBlock.drawPlace(self, x, y, rotation, valid)

	local link = self:getLink(Vars.player:team(), x, y, rotation)
	if link ~= nil then
		link.block:drawPlace(link.tile.x, link.tile.y, link.rotation, true)
	end
end

function UnitAssemblerModule.canPlaceOn(self: UnitAssemblerModule, tile: any, team: any, rotation: number): boolean
	return self:getLink(team, tile.x, tile.y, rotation) ~= nil
end

function UnitAssemblerModule.drawPlanRegion(self: UnitAssemblerModule, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	self:drawSideRegion(
		if plan.rotation >= 2 then self.sideRegion2 else self.sideRegion1,
		plan:drawx(),
		plan:drawy(),
		plan.rotation
	)
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
end

function UnitAssemblerModule.icons(self: UnitAssemblerModule): { any }
	return { self.region, self.topRegion }
end

function UnitAssemblerModule.getLink(self: UnitAssemblerModule, team: any, x: number, y: number, rotation: number): any?
	if Vars.indexer == nil then
		return notPorted("the world")
	end
	local results = Vars.indexer:getFlagged(team, BlockFlag.unitAssembler)

	return results:find(function(b: any): boolean
		return b:moduleFits(self, f32(x * Vars.tilesize + self.offset), f32(y * Vars.tilesize + self.offset), rotation)
	end)
end

-- UnitAssemblerModuleBuild: link is the assembler whose area it borders. It looks again when the world's tiles change.
local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local UnitAssemblerModuleBuild = setmetatable({}, PayloadBlockBuild)
UnitAssemblerModuleBuild.__index = UnitAssemblerModuleBuild
UnitAssemblerModule.UnitAssemblerModuleBuild = UnitAssemblerModuleBuild
UnitAssemblerModule.buildClass = UnitAssemblerModuleBuild

export type UnitAssemblerModuleBuild = any

function UnitAssemblerModuleBuild.construct(self: UnitAssemblerModuleBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.link = nil
	self.lastChange = -2
end

function UnitAssemblerModuleBuild.findLink(self: UnitAssemblerModuleBuild)
	if self.link ~= nil then
		self.link:removeModule(self)
	end
	self.link = self.block:getLink(self.team, self.tile.x, self.tile.y, self.rotation)
	if self.link ~= nil then
		self.link:updateModules(self)
	end
end

function UnitAssemblerModuleBuild.tier(self: UnitAssemblerModuleBuild): number
	return self.block.tier
end

function UnitAssemblerModuleBuild.draw(self: UnitAssemblerModuleBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)

	--draw input conveyors
	for i = 0, 3 do
		if self:blends(i) and i ~= self.rotation then
			block:drawSideRegion(block.inRegion, self.x, self.y, i - 2)
		end
	end

	block:drawSideRegion(
		if self.rotation >= 2 then block.sideRegion2 else block.sideRegion1,
		self.x,
		self.y,
		self.rotation
	)

	Draw.z(Layer.blockOver)
	self.payRotation = self:rotdeg()
	self:drawPayload()
	Draw.z(Layer.blockOver + 0.1)
	Draw.rect(block.topRegion, self.x, self.y)
end

function UnitAssemblerModuleBuild.acceptPayload(self: UnitAssemblerModuleBuild, _source: any, payload: any): boolean
	return self.link ~= nil and self.payload == nil and self.link:acceptPayload(self, payload)
end

function UnitAssemblerModuleBuild.drawSelect(self: UnitAssemblerModuleBuild)
	--TODO draw area?
	if self.link ~= nil then
		Drawf.selected(self.link, Pal.accent)
	end
end

function UnitAssemblerModuleBuild.onRemoved(self: UnitAssemblerModuleBuild)
	PayloadBlockBuild.onRemoved(self)

	if self.link ~= nil then
		self.link:removeModule(self)
	end
end

function UnitAssemblerModuleBuild.updateTile(self: UnitAssemblerModuleBuild)
	if self.lastChange ~= Vars.world.tileChanges then
		self.lastChange = Vars.world.tileChanges
		self:findLink()
	end

	local link = self.link
	if
		self:moveInPayload()
		and link ~= nil
		and link:moduleFits(self.block, self.x, self.y, self.rotation)
		and not link.wasOccupied
		and link:acceptPayload(self, self.payload)
		and self.efficiency > 0
	then
		link:yeetPayload(self.payload)
		self.payload = nil
	end
end

-- Whether x is a UnitAssemblerModule: its class, or a superclass of its class, is UnitAssemblerModule.
function UnitAssemblerModule.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitAssemblerModule then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitAssemblerModule
