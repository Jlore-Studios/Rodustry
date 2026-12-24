--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapEditor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a module per Java class; the overloads are one method each; a host may rest between a map's columns (Threads.rest).
-- The map editor's state, and what its tools do to the world.
--
-- The translation:
--   - A tile operation is a long: addTileOp(hi, lo).
--   - drawBlocks' forms are one: drawBlocks(x, y, square, forceOverlay, tester), and drawBlocks(x, y, tester).
--   - context is a table of functions that close over the world, as World.context is.
local Blocks = require("../content/Blocks")
local BuildPlan = require("../entities/units/BuildPlan")
local DrawOperation = require("./DrawOperation")
local EditorRenderer = require("./EditorRenderer")
local EditorTile = require("./EditorTile")
local Geometry = require("../arc/math/geom/Geometry")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local OperationStack = require("./OperationStack")
local Seq = require("../arc/struct/Seq")
local StringMap = require("../arc/struct/StringMap")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")
local TileOp = require("../gen/TileOp")
local TileOpData = require("../gen/TileOpData")
local Tiles = require("../world/Tiles")
local Vars = require("../Vars")

local f32, idiv, int8 = Num.f32, Num.idiv, Num.int8

local MapEditor = {}
MapEditor.__index = MapEditor

MapEditor.brushSizes = table.freeze({ 1, 1.5, 2, 3, 4, 5, 9, 15, 20 })

export type MapEditor = any

-- A block by its field's name in Blocks, or by its own where the holder isn't wired.
local function block(name: string): any
	return (Blocks :: any)[name] or Vars.content:block(name)
end

local function makeContext(self: MapEditor): any
	return {
		tile = function(index: number): any
			return Vars.world.tiles:geti(index)
		end,
		resize = function(width: number, height: number)
			Vars.world:resize(width, height)
		end,
		create = function(x: number, y: number, floorID: number, overlayID: number, wallID: number): any
			local tile = EditorTile.new(x, y, floorID, overlayID, wallID)
			self:tiles():set(x, y, tile)
			return tile
		end,
		isGenerating = function(): boolean
			return Vars.world:isGenerating()
		end,
		begin = function()
			Vars.world:beginMapLoad()
		end,
		finish = function()
			Vars.world:endMapLoad()
		end,
		onReadBuilding = function() end,
		onReadTileData = function() end,
		getSector = function(): any
			return nil
		end,
		isMap = function(): boolean
			return false
		end,
	}
end

function MapEditor.new(): MapEditor
	local self: any = setmetatable({}, MapEditor)
	self.tags = StringMap.new()
	self.renderer = EditorRenderer.new()

	self.context = makeContext(self)
	self.stack = OperationStack.new()
	self.currentOp = nil
	self.loading = false

	self.brushSize = 1
	self.rotation = 0
	self.drawBlock = block("stone")
	self.drawTeam = Team.sharded
	self.showTerrain, self.showFloor, self.showBuildings = true, true, true
	return self
end

function MapEditor.isLoading(self: MapEditor): boolean
	return self.loading
end

local function reset(self: MapEditor)
	self:clearOp()
	self.brushSize = 1
	self.drawBlock = block("stone")
	self.tags = StringMap.new()
end

-- Creates a 2-D array of EditorTiles with stone as the floor block.
local function createTiles(_self: MapEditor, width: number, height: number)
	local tiles = Vars.world:resize(width, height)
	local stone = block("stone").id

	for x = 0, width - 1 do
		Threads.rest()
		for y = 0, height - 1 do
			tiles:set(x, y, EditorTile.new(x, y, stone, 0, 0))
		end
	end
end

local function beginEditMap(self: MapEditor, map: any)
	local MapIO = (require :: any)("../io/MapIO")
	reset(self)

	self.loading = true
	self.tags:putAll(map.tags)
	if map.file:parent():parent():name() == "1127400" and Vars.steam then
		self.tags:put("steamid", map.file:parent():name())
	end
	self:load(function()
		MapIO.loadMap(map, self.context)
	end)
	if not Vars.headless then
		self.renderer:resize(self:width(), self:height())
	end
	self.loading = false
end

local function beginEditPixmap(self: MapEditor, pixmap: any)
	local MapIO = (require :: any)("../io/MapIO")
	reset(self)

	createTiles(self, pixmap.width, pixmap.height)
	self:load(function()
		MapIO.readImage(pixmap, self:tiles())
	end)
	if not Vars.headless then
		self.renderer:resize(self:width(), self:height())
	end
end

-- beginEdit(width, height): a new map of stone. beginEdit(map), a Map; and beginEdit(pixmap), a Pixmap: a map's picture.
function MapEditor.beginEdit(self: MapEditor, width: any, height: number?)
	if Obj.instanceOf(width, (require :: any)("../maps/Map")) then
		return beginEditMap(self, width)
	elseif height == nil then
		return beginEditPixmap(self, width)
	end
	reset(self)

	self.loading = true
	createTiles(self, width, height :: number)
	self.renderer:resize(width, height :: number)
	self.loading = false
end

function MapEditor.updateRenderer(self: MapEditor)
	local tiles = Vars.world.tiles
	local builds = Seq.new()

	for i = 0, tiles.width * tiles.height - 1 do
		if i % tiles.width == 0 then
			Threads.rest()
		end
		local tile = tiles:geti(i)
		local build = tile.build
		if build ~= nil and tile:isCenter() then
			builds:add(build)
		end

		local newTile =
			EditorTile.new(tile.x, tile.y, tile:floorID(), tile:overlayID(), if build == nil then tile:blockID() else 0)
		-- A tile has no room for a 0 (Tile's header).
		if tile.floorData ~= 0 then
			newTile.floorData = tile.floorData
		end
		if tile.extraData ~= 0 then
			newTile.extraData = tile.extraData
		end
		tiles:seti(i, newTile)
	end

	for _, build in builds do
		tiles:get(build:tileX(), build:tileY()):setBlock(build.block, build.team, build.rotation, function()
			return build
		end)
	end

	self.renderer:resize(self:width(), self:height())
end

function MapEditor.load(self: MapEditor, r: () -> ())
	self.loading = true
	r()
	self.loading = false
end

function MapEditor.createMap(self: MapEditor, file: any): any
	return (require :: any)("../maps/Map").new(file, self:width(), self:height(), StringMap.new(self.tags), true)
end

function MapEditor.tiles(_self: MapEditor): any
	return Vars.world.tiles
end

function MapEditor.tile(_self: MapEditor, x: number, y: number): any
	return Vars.world:rawTile(x, y)
end

function MapEditor.width(_self: MapEditor): number
	return Vars.world:width()
end

function MapEditor.height(_self: MapEditor): number
	return Vars.world:height()
end

function MapEditor.drawBlocksReplace(self: MapEditor, x: number, y: number)
	self:drawBlocks(x, y, function(tile: any): boolean
		return tile:block() ~= block("air") or self.drawBlock:isFloor()
	end)
end

local OverlayFloor: any

local function any(_tile: any): boolean
	return true
end

function MapEditor.drawBlocks(
	self: MapEditor,
	x: number,
	y: number,
	a: any?,
	forceOverlay: boolean?,
	testerArg: ((any) -> boolean)?
)
	local square = a == true
	local tester: (any) -> boolean = if type(a) == "function" then a else testerArg or any
	local drawBlock = self.drawBlock
	if drawBlock:isMultiblock() then
		x = Mathf.clamp(x, idiv(drawBlock.size - 1, 2), self:width() - idiv(drawBlock.size, 2) - 1)
		y = Mathf.clamp(y, idiv(drawBlock.size - 1, 2), self:height() - idiv(drawBlock.size, 2) - 1)
		if not self:hasOverlap(x, y) then
			self:tile(x, y):setBlock(drawBlock, self.drawTeam, self.rotation)
			self:addTileOp(TileOp.get(x, y, DrawOperation.opTeam, int8(self.drawTeam.id)))
		end
		return
	end

	OverlayFloor = OverlayFloor or (require :: any)("../world/blocks/environment/OverlayFloor")
	local isFloor = drawBlock:isFloor() and drawBlock ~= block("air")

	local function drawer(tile: any)
		if not tester(tile) then
			return
		end
		local changed = false

		local didDataOp = false
		local oldData1, oldData2 = 0, 0

		if drawBlock.saveData or tile:shouldSaveData() then
			oldData1 = TileOpData.get(tile.data, tile.floorData, tile.overlayData)
			oldData2 = tile.extraData
			self:addTileOp(TileOp.get(tile.x, tile.y, DrawOperation.opData, oldData1))
			self:addTileOp(TileOp.get(tile.x, tile.y, DrawOperation.opDataExtra, oldData2))
			didDataOp = true
		end

		local preDataOps = self:ops()

		if isFloor then
			if forceOverlay then
				tile:setOverlay(drawBlock:asFloor())
				changed = true
			else
				if not (drawBlock:asFloor().wallOre and not tile:block().solid) then
					tile:setFloor(drawBlock:asFloor())
					if not OverlayFloor.instanceOf(tile:overlay()) and not drawBlock:asFloor().supportsOverlay then
						tile:setOverlay(block("air"))
					end
					changed = true
				end
			end
		elseif not (tile:block():isMultiblock() and not drawBlock:isMultiblock()) then
			if drawBlock.rotate and tile.build ~= nil and tile.build.rotation ~= self.rotation then
				self:addTileOp(TileOp.get(tile.x, tile.y, DrawOperation.opRotation, int8(self.rotation)))
			end

			tile:setBlock(drawBlock, self.drawTeam, self.rotation)
			changed = not drawBlock:synthetic()

			if drawBlock:synthetic() then
				self:addTileOp(TileOp.get(tile.x, tile.y, DrawOperation.opTeam, int8(self.drawTeam.id)))
			end
		end

		if changed and drawBlock.saveConfig then
			drawBlock:placeEnded(tile, nil, self.rotation, drawBlock.lastConfig)
			self.renderer:updateStatic(tile.x, tile.y)
		end

		--data and block did not change, undo the data ops
		if
			didDataOp
			and self:ops() == preDataOps
			and oldData1 == TileOpData.get(tile.data, tile.floorData, tile.overlayData)
			and oldData2 == tile.extraData
		then
			self:removeLastOps(2)
		end
	end

	if square then
		self:drawSquare(x, y, drawer)
	else
		self:drawCircle(x, y, drawer)
	end
end

function MapEditor.hasOverlap(self: MapEditor, x: number, y: number): boolean
	local world, drawBlock = Vars.world, self.drawBlock
	local tile = world:tile(x, y)
	--allow direct replacement of blocks of the same size
	if
		tile ~= nil
		and tile:isCenter()
		and tile:block() ~= drawBlock
		and tile:block().size == drawBlock.size
		and tile.x == x
		and tile.y == y
	then
		return false
	end

	--else, check for overlap
	local offsetx = idiv(-(drawBlock.size - 1), 2)
	local offsety = idiv(-(drawBlock.size - 1), 2)
	for dx = 0, drawBlock.size - 1 do
		for dy = 0, drawBlock.size - 1 do
			local worldx = dx + offsetx + x
			local worldy = dy + offsety + y
			local other = world:tile(worldx, worldy)

			if other ~= nil and other:block():isMultiblock() then
				return true
			end
		end
	end

	return false
end

function MapEditor.addCliffs(self: MapEditor)
	local world = Vars.world
	local cliff, air = block("cliff"), block("air")
	for _, tile in world.tiles do
		if not tile:block():isStatic() or tile:block() == cliff then
			continue
		end

		local rotation = 0
		for i = 0, 7 do
			local p = Geometry.d8Field[i + 1]
			local other = world.tiles:get(tile.x + p.x, tile.y + p.y)
			if other ~= nil and not other:block():isStatic() then
				rotation = bit32.bor(rotation, bit32.lshift(1, i))
			end
		end

		if rotation ~= 0 then
			tile:setBlock(cliff)
		end

		tile.data = int8(rotation)
	end

	for _, tile in world.tiles do
		if tile:block() ~= cliff and tile:block():isStatic() then
			tile:setBlock(air)
		end
	end
	-- Java flushes Vars.editor, which is this one.
	self:flushOp()
end

function MapEditor.drawCircle(self: MapEditor, x: number, y: number, drawer: (any) -> ())
	local clamped = Num.toInt(self.brushSize)
	local reach = f32(f32(self.brushSize - 0.5) + f32(0.0001))
	for rx = -clamped, clamped do
		for ry = -clamped, clamped do
			if Mathf.within(rx, ry, reach) then
				local wx, wy = x + rx, y + ry

				if wx < 0 or wy < 0 or wx >= self:width() or wy >= self:height() then
					continue
				end

				drawer(self:tile(wx, wy))
			end
		end
	end
end

function MapEditor.drawSquare(self: MapEditor, x: number, y: number, drawer: (any) -> ())
	local clamped = Num.toInt(self.brushSize)
	for rx = -clamped, clamped do
		for ry = -clamped, clamped do
			local wx, wy = x + rx, y + ry

			if wx < 0 or wy < 0 or wx >= self:width() or wy >= self:height() then
				continue
			end

			drawer(self:tile(wx, wy))
		end
	end
end

function MapEditor.resize(self: MapEditor, width: number, height: number, shiftX: number, shiftY: number)
	self:clearOp()

	local world = Vars.world
	local tilesize = Vars.tilesize
	local previous = world.tiles
	local offsetX = idiv(self:width() - width, 2) - shiftX
	local offsetY = idiv(self:height() - height, 2) - shiftY
	self.loading = true

	world:clearBuildings()

	local tiles = Tiles.new(width, height)
	world.tiles = tiles
	local stone = block("stone").id

	for x = 0, width - 1 do
		Threads.rest()
		for y = 0, height - 1 do
			local px, py = offsetX + x, offsetY + y
			if previous:inInt(px, py) then
				tiles:set(x, y, previous:getn(px, py))
				local tile = tiles:getn(x, y)

				local config: any = nil

				--fetch the old config first, configs can be relative to block position (tileX/tileY) before those are reassigned
				if tile.build ~= nil and tile:isCenter() then
					config = tile.build:config()
				end

				tile.x = Num.int16(x)
				tile.y = Num.int16(y)

				if tile.build ~= nil and tile:isCenter() then
					tile.build.x = f32(x * tilesize + tile:block().offset)
					tile.build.y = f32(y * tilesize + tile:block().offset)

					--shift links to account for map resize
					if config ~= nil then
						local out = BuildPlan.pointConfig(tile:block(), config, function(p: any)
							if not tile.build.block.ignoreResizeConfig then
								p:sub(offsetX, offsetY)
							end
						end)
						if out ~= config then
							local rules: any = Vars.state.rules
							local prev = rules.editor
							rules.editor = true
							tile.build:configureAny(out)
							rules.editor = prev
						end
					end
				end
			else
				tiles:set(x, y, EditorTile.new(x, y, stone, 0, 0))
			end
		end
	end

	self.renderer:resize(width, height)
	self.loading = false
end

function MapEditor.clearOp(self: MapEditor)
	self.stack:clear()
end

function MapEditor.undo(self: MapEditor)
	if self.stack:canUndo() then
		self.stack:undo()
	end
end

function MapEditor.redo(self: MapEditor)
	if self.stack:canRedo() then
		self.stack:redo()
	end
end

function MapEditor.canUndo(self: MapEditor): boolean
	return self.stack:canUndo()
end

function MapEditor.canRedo(self: MapEditor): boolean
	return self.stack:canRedo()
end

function MapEditor.flushOp(self: MapEditor)
	if self.currentOp == nil or self.currentOp:isEmpty() then
		return
	end
	self.stack:add(self.currentOp)
	self.currentOp = nil
end

function MapEditor.addTileOp(self: MapEditor, hi: number, lo: number)
	if self.loading then
		return
	end

	if self.currentOp == nil then
		self.currentOp = DrawOperation.new()
	end
	self.currentOp:addOperation(hi, lo)

	self.renderer:updateStatic(TileOp.x(hi, lo), TileOp.y(hi, lo))
end

function MapEditor.ops(self: MapEditor): number
	if self.currentOp == nil then
		return 0
	end
	return self.currentOp:size()
end

function MapEditor.removeLastOps(self: MapEditor, amount: number)
	if self.currentOp == nil or self.loading then
		return
	end

	self.currentOp:remove(amount)
end

return MapEditor
