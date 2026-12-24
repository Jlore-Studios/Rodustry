--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/DrawOperation.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an operation's long is hi, lo, kept in a buffer as Java keeps it, and a host may rest between them (Threads.rest).
-- What one stroke of a tool changed, as TileOps. Undoing swaps each with what the tile has, so redoing puts it back.
local Num = require("../java/Num")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")
local TileOp = require("../gen/TileOp")
local TileOpData = require("../gen/TileOpData")
local Vars = require("../Vars")

local DrawOperation = {}
DrawOperation.__index = DrawOperation

DrawOperation.opFloor = 0
DrawOperation.opBlock = 1
DrawOperation.opRotation = 2
DrawOperation.opTeam = 3
DrawOperation.opOverlay = 4
--overlay/floor/data field
DrawOperation.opData = 5
--extraData
DrawOperation.opDataExtra = 6

-- How many operations to take between two calls of Threads.rest: one is there for each tile of a filled map.
local REST = 256

local opFloor, opBlock, opRotation, opTeam = 0, 1, 2, 3
local opOverlay, opData, opDataExtra = 4, 5, 6

-- array: 8 bytes for each operation, the low half first, and room for more. A filled map has millions of them in the
-- steps that can be undone, and a LongSeq takes four times that.
export type DrawOperation = typeof(setmetatable({} :: { array: buffer, count: number }, DrawOperation))

function DrawOperation.new(): DrawOperation
	return setmetatable({ array = buffer.create(16 * 8), count = 0 }, DrawOperation)
end

function DrawOperation.isEmpty(self: DrawOperation): boolean
	return self.count == 0
end

function DrawOperation.size(self: DrawOperation): number
	return self.count
end

function DrawOperation.remove(self: DrawOperation, amount: number)
	self.count = math.max(0, self.count - amount)
end

function DrawOperation.addOperation(self: DrawOperation, hi: number, lo: number)
	local at = self.count * 8
	if at == buffer.len(self.array) then
		-- As a LongSeq grows.
		local array = buffer.create(self.count * 7 // 4 * 8)
		buffer.copy(array, 0, self.array)
		self.array = array
	end
	buffer.writeu32(self.array, at, lo)
	buffer.writeu32(self.array, at + 4, hi)
	self.count += 1
end

local function updateTile(self: DrawOperation, i: number)
	local editor = Vars.editor
	local array = self.array
	local hi, lo = buffer.readu32(array, i * 8 + 4), buffer.readu32(array, i * 8)
	local x, y, type = TileOp.x(hi, lo), TileOp.y(hi, lo), TileOp.type(hi, lo)
	local newHi, newLo = TileOp.get(x, y, type, self:getTile(editor:tile(x, y), type))
	buffer.writeu32(array, i * 8, newLo)
	buffer.writeu32(array, i * 8 + 4, newHi)
	self:setTile(editor:tile(x, y), type, TileOp.value(hi, lo))
end

function DrawOperation.undo(self: DrawOperation)
	for i = self.count - 1, 0, -1 do
		if i % REST == 0 then
			Threads.rest()
		end
		updateTile(self, i)
	end
end

function DrawOperation.redo(self: DrawOperation)
	for i = 0, self.count - 1 do
		if i % REST == 0 then
			Threads.rest()
		end
		updateTile(self, i)
	end
end

function DrawOperation.getTile(_self: DrawOperation, tile: any, type: number): number
	if type == opFloor then
		return tile:floorID()
	elseif type == opOverlay then
		return tile:overlayID()
	elseif type == opBlock then
		return tile:blockID()
	elseif type == opRotation then
		return if tile.build == nil then 0 else Num.int8(tile.build.rotation)
	elseif type == opTeam then
		return tile:getTeamID()
	elseif type == opData then
		return TileOpData.get(tile.data, tile.floorData, tile.overlayData)
	elseif type == opDataExtra then
		return tile.extraData
	end
	error("IllegalArgumentException: Invalid type.")
end

local Floor: any
function DrawOperation.setTile(_self: DrawOperation, tile: any, type: number, to: number)
	Floor = Floor or (require :: any)("../world/blocks/environment/Floor")
	local editor = Vars.editor
	local function update()
		tile:getLinkedTiles(function(t: any)
			editor.renderer:updateBlock(t)
			editor.renderer:updateStatic(t.x, t.y)
		end)
	end
	local linked = type == opBlock or type == opTeam or type == opRotation

	if linked then
		update()
	else
		editor.renderer:updateStatic(tile.x, tile.y)
	end

	editor:load(function()
		if type == opFloor then
			local floor = Vars.content:block(to)
			if Floor.instanceOf(floor) then
				tile:setFloor(floor)
			end
		elseif type == opOverlay then
			local floor = Vars.content:block(to)
			if Floor.instanceOf(floor) then
				tile:setOverlay(floor)
			end
		elseif type == opBlock then
			local block = Vars.content:block(to)
			tile:setBlock(block, tile:team(), if tile.build == nil then 0 else tile.build.rotation)
			if tile.build ~= nil then
				tile.build.enabled = true
			end
		elseif type == opRotation then
			if tile.build ~= nil then
				tile.build.rotation = to
			end
		elseif type == opTeam then
			tile:setTeam(Team.get(to))
		elseif type == opData then
			tile.data = TileOpData.data(to)
			tile.floorData = TileOpData.floorData(to)
			tile.overlayData = TileOpData.overlayData(to)
		elseif type == opDataExtra then
			tile.extraData = to
		end
	end)

	if linked then
		update()
	end
end

return DrawOperation
