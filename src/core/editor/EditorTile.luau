--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/EditorTile.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: faithful; setBlock's shorter forms are its optional arguments.
-- A tile in the map editor: a change to it is noted, so that it can be undone, and tells the editor's renderer. While a
-- game runs from the editor, or a map loads, it is a plain Tile.
local CacheLayer = require("../graphics/CacheLayer")
local DrawOperation = require("./DrawOperation")
local ItemModule = require("../world/modules/ItemModule")
local LiquidModule = require("../world/modules/LiquidModule")
local Num = require("../java/Num")
local PowerModule = require("../world/modules/PowerModule")
local Team = require("../game/Team")
local Tile = require("../world/Tile")
local TileOp = require("../gen/TileOp")
local Vars = require("../Vars")

local int8, int16 = Num.int8, Num.int16

local EditorTile = setmetatable({}, Tile)
EditorTile.__index = EditorTile
-- A metamethod isn't inherited.
EditorTile.__tostring = (Tile :: any).__tostring

export type EditorTile = any

function EditorTile.new(x: number, y: number, floor: number, overlay: number, wall: number): EditorTile
	local self = setmetatable({}, EditorTile)
	Tile.construct(self :: any, x, y, floor, overlay, wall)
	return self
end

local environmentModules: { [string]: any } = {}
local function environment(name: string): any
	local module = environmentModules[name]
	if module == nil then
		module = (require :: any)(`../world/blocks/environment/{name}`)
		environmentModules[name] = module
	end
	return module
end

local function air(): any
	return Vars.content:block("air")
end

local function skip(): boolean
	return Vars.state:isGame() or Vars.editor:isLoading() or Vars.world:isGenerating()
end

local function op(self: EditorTile, type: number, value: number)
	Vars.editor:addTileOp(TileOp.get(self.x, self.y, type, int16(value)))
end

local function updateStatic(self: EditorTile)
	if not Vars.headless then
		Vars.editor.renderer:updateStatic(self.x, self.y)
	end
end

local function requiresBlockUpdate(block: any): boolean
	return block ~= air() and block.cacheLayer == CacheLayer.normal
end

-- setFloor(floor, overlay) is Tile's static form, which sets one and then the other.
function EditorTile.setFloor(self: EditorTile, type: any, overlay: any?)
	if overlay ~= nil or skip() then
		Tile.setFloor(self, type, overlay)
		return
	end

	if environment("OverlayFloor").instanceOf(type) then
		--don't place on liquids
		if self.floorField:hasSurface() or not type.needsSurface then
			self:setOverlay(type)
		end
		return
	end

	if self.floorField == type then
		return
	end

	op(self, DrawOperation.opFloor, self.floorField.id)

	Vars.world.floorChanges += 1

	self.floorField = type
	type:floorChanged(self)
end

function EditorTile.isEditorTile(_self: EditorTile): boolean
	return true
end

function EditorTile.setBlock(self: EditorTile, type: any, team_: any?, rotation_: number?, entityprov: (() -> any)?)
	local team = if team_ == nil then Team.derelict else team_
	local rotation = if rotation_ == nil then 0 else rotation_
	local prev = self.blockField
	local prevCenter = if self.build == nil then self else self.build.tile

	if skip() then
		Tile.setBlock(self, type, team, rotation, entityprov)
		return
	end

	if self.blockField == type and (self.build == nil or self.build.rotation == rotation) then
		return
	end

	local build = self.build
	if not self:isCenter() then
		local cen = build.tile
		op(cen, DrawOperation.opRotation, int8(build.rotation))
		op(cen, DrawOperation.opTeam, int8(build.team.id))
		op(cen, DrawOperation.opBlock, self.blockField.id)
		updateStatic(self)
	else
		if build ~= nil then
			op(self, DrawOperation.opRotation, int8(build.rotation))
			op(self, DrawOperation.opTeam, int8(build.team.id))
		end
		op(self, DrawOperation.opBlock, self.blockField.id)
	end

	Tile.setBlock(self, type, team, rotation, entityprov)

	local renderer = Vars.editor.renderer
	if requiresBlockUpdate(type) or requiresBlockUpdate(prev) then
		if prev.size > 1 then
			prevCenter:getLinkedTilesAs(prev, function(tile: any)
				renderer:updateBlock(tile)
			end)
		end
		self:getLinkedTiles(function(tile: any)
			renderer:updateBlock(tile)
		end)
	else
		renderer:updateShadowTile(self)
	end

	if self.build ~= nil then
		self.build.wasVisible = true
	end

	Vars.world.tileChanges += 1

	type:blockChanged(self)
end

function EditorTile.setTeam(self: EditorTile, team: any)
	if skip() then
		Tile.setTeam(self, team)
		return
	end

	if self:getTeamID() == team.id or not self:synthetic() then
		return
	end
	op(self, DrawOperation.opTeam, int8(self:getTeamID()))
	Tile.setTeam(self, team)

	self:getLinkedTiles(function(t: any)
		Vars.editor.renderer:updateBlock(t.x, t.y)
	end)
end

function EditorTile.setOverlay(self: EditorTile, overlay: any)
	if skip() then
		Tile.setOverlay(self, overlay)
		return
	end

	local floor = self.floorField
	if
		not floor:hasSurface()
		and overlay:asFloor().needsSurface
		and (
			environment("OreBlock").instanceOf(overlay)
			or not floor.supportsOverlay
			or not overlay:asFloor().supportsBeingOverlaid
		)
	then
		return
	end
	if self.overlayField == overlay then
		return
	end
	op(self, DrawOperation.opOverlay, self.overlayField.id)
	Tile.setOverlay(self, overlay)

	Vars.world.floorChanges += 1

	overlay:floorChanged(self)
end

function EditorTile.fireChanged(self: EditorTile)
	if Vars.state:isGame() then
		Tile.fireChanged(self)
	else
		updateStatic(self)
	end
end

function EditorTile.firePreChanged(self: EditorTile)
	if Vars.state:isGame() then
		Tile.firePreChanged(self)
	else
		updateStatic(self)
	end
end

function EditorTile.recache(self: EditorTile)
	if skip() then
		Tile.recache(self)
	end
end

function EditorTile.changed(self: EditorTile)
	if Vars.state:isGame() then
		Tile.changed(self)
	end
end

function EditorTile.changeBuild(self: EditorTile, team: any, entityprov: () -> any, rotation: number)
	if skip() then
		Tile.changeBuild(self, team, entityprov, rotation)
		return
	end

	self.build = nil

	if self.blockField == nil then
		self.blockField = air()
	end
	if self.floorField == nil then
		self.floorField = air()
	end

	local block = self:block()

	if block:hasBuilding() then
		local build = entityprov():init(self, team, false, rotation)
		self.build = build
		if block.hasItems then
			build.items = ItemModule.new()
		end
		if block.hasLiquids then
			build.liquids = LiquidModule.new()
		end
		if block.hasPower then
			build.power = PowerModule.new()
		end
	end
end

function EditorTile.isDarkened(self: EditorTile): boolean
	return skip() and Tile.isDarkened(self)
end

-- Whether x is an EditorTile.
function EditorTile.instanceOf(x: any): boolean
	return getmetatable(x) == EditorTile
end

return EditorTile
