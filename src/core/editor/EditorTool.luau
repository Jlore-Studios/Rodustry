--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/EditorTool.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constants are plain tables, in all, and a host may rest while it fills (Threads.rest).

-- The map editor's tools. The enum's constants hold state (mode), so they aren't frozen as JavaEnum's are; all has them
-- in upstream's order. A mode is an index into altModes, from 0, or -1 for the tool's usual way.
local Bits = require("../arc/struct/Bits")
local Blocks = require("../content/Blocks")
local Bresenham2 = require("../arc/math/geom/Bresenham2")
local DrawOperation = require("./DrawOperation")
local Geometry = require("../arc/math/geom/Geometry")
local IntSeq = require("../arc/struct/IntSeq")
local KeyCode = require("../arc/input/KeyCode")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local Structs = require("../arc/util/Structs")
local Threads = require("../arc/util/Threads")
local TileOp = require("../gen/TileOp")
local TileOpData = require("../gen/TileOpData")
local Vars = require("../Vars")

type Boolf = (any) -> boolean
type Cons = (any) -> ()

export type EditorTool = {
	name: string,
	ordinal: number,
	-- All the internal alternate placement modes of this tool.
	altModes: { string },
	-- Key to activate this tool.
	key: KeyCode.KeyCode,
	-- The current alternate placement mode. -1 is the standard mode, no changes.
	mode: number,
	-- Whether this tool causes canvas changes when touched.
	edit: boolean,
	-- Whether this tool should be dragged across the canvas when the mouse moves.
	draggable: boolean,
	touched: (self: EditorTool, x: number, y: number) -> (),
	touchedLine: (self: EditorTool, x1: number, y1: number, x2: number, y2: number) -> (),
}

local function nothing() end

local function tool(name: string, ordinal: number, key: KeyCode.KeyCode, altModes: { string }): EditorTool
	return {
		name = name,
		ordinal = ordinal,
		altModes = altModes,
		key = key,
		mode = -1,
		edit = false,
		draggable = false,
		touched = nothing,
		touchedLine = nothing,
	}
end

-- A block by its field's name in Blocks, or by its own where the holder isn't wired.
local function block(name: string): any
	return (Blocks :: any)[name] or Vars.content:block(name)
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

-- drawBlock instanceof Floor f && f.isLiquid == liquid
local function isFloorOf(value: any, liquid: boolean): boolean
	return environment("Floor").instanceOf(value) and value.isLiquid == liquid
end

local zoom = tool("zoom", 0, KeyCode.v, {})

local pick = tool("pick", 1, KeyCode.i, {})
function pick.touched(_self: EditorTool, x: number, y: number)
	local editor = Vars.editor
	if not Structs.inBounds(x, y, editor:width(), editor:height()) then
		return
	end

	local air = block("air")
	local tile = editor:tile(x, y)
	editor.drawBlock = if tile:block() == air or not tile:block().inEditor
		then if tile:overlay() == air then tile:floor() else tile:overlay()
		else tile:block()
	editor.drawBlock:editorPicked(tile)
end

local line = tool("line", 2, KeyCode.l, { "replace", "orthogonal" })
function line.touchedLine(self: EditorTool, x1: number, y1: number, x2: number, y2: number)
	--straight
	if self.mode == 1 then
		if math.abs(x2 - x1) > math.abs(y2 - y1) then
			y2 = y1
		else
			x2 = x1
		end
	end

	Bresenham2.line(x1, y1, x2, y2, function(x: number, y: number)
		if self.mode == 0 then
			--replace
			Vars.editor:drawBlocksReplace(x, y)
		else
			--normal
			Vars.editor:drawBlocks(x, y)
		end
	end)
end

local pencil = tool("pencil", 3, KeyCode.b, { "replace", "square", "drawteams", "underliquid" })
pencil.edit = true
pencil.draggable = true
function pencil.touched(self: EditorTool, x: number, y: number)
	local editor, mode = Vars.editor, self.mode
	if mode == -1 then
		--normal mode
		editor:drawBlocks(x, y)
	elseif mode == 0 then
		--replace mode
		editor:drawBlocksReplace(x, y)
	elseif mode == 1 then
		--square mode
		editor:drawBlocks(x, y, true, false, function(_tile: any): boolean
			return true
		end)
	elseif mode == 2 then
		--draw teams
		editor:drawCircle(x, y, function(tile: any)
			tile:setTeam(editor.drawTeam)
		end)
	elseif mode == 3 and not isFloorOf(editor.drawBlock, true) then
		editor:drawBlocks(x, y, false, true, function(tile: any): boolean
			return tile:floor().isLiquid
		end)
	end
end

local eraser = tool("eraser", 4, KeyCode.e, { "eraseores" })
eraser.edit = true
eraser.draggable = true
function eraser.touched(self: EditorTool, x: number, y: number)
	Vars.editor:drawCircle(x, y, function(tile: any)
		if self.mode == -1 then
			--erase block
			tile:remove()
		elseif self.mode == 0 then
			--erase ore
			tile:clearOverlay()
		end
	end)
end

local stack = IntSeq.new()

-- fill(x, y, replace, tester, filler) is this with trackVisited false.
local function flood(
	startX: number,
	startY: number,
	replace: boolean,
	trackVisited: boolean,
	baseTester: Boolf,
	baseFiller: Cons
)
	local editor = Vars.editor
	local width, height = editor:width(), editor:height()

	if replace then
		--just do it on everything
		for cx = 0, width - 1 do
			Threads.rest()
			for cy = 0, height - 1 do
				local tile = editor:tile(cx, cy)
				if baseTester(tile) then
					baseFiller(tile)
				end
			end
		end
		return
	end

	--perform flood fill
	local tester, filler = baseTester, baseFiller

	--track visited tiles when the filler may leave a tile unchanged
	if trackVisited then
		local visited = Bits.new(width * height)
		tester = function(t: any): boolean
			return not visited:get(t:array()) and baseTester(t)
		end
		filler = function(t: any)
			visited:set(t:array())
			baseFiller(t)
		end
	end

	stack:clear()
	stack:add(Point2.pack(startX, startY))

	while stack.size > 0 and stack.size < width * height do
		Threads.rest()
		local popped = stack:pop()
		local x, y = Point2.x(popped), Point2.y(popped)

		local x1 = x
		while x1 >= 0 and tester(editor:tile(x1, y)) do
			x1 -= 1
		end
		x1 += 1
		local spanAbove, spanBelow = false, false
		while x1 < width and tester(editor:tile(x1, y)) do
			filler(editor:tile(x1, y))

			if not spanAbove and y > 0 and tester(editor:tile(x1, y - 1)) then
				stack:add(Point2.pack(x1, y - 1))
				spanAbove = true
			elseif spanAbove and not tester(editor:tile(x1, y - 1)) then
				spanAbove = false
			end

			if not spanBelow and y < height - 1 and tester(editor:tile(x1, y + 1)) then
				stack:add(Point2.pack(x1, y + 1))
				spanBelow = true
			elseif spanBelow and y < height - 1 and not tester(editor:tile(x1, y + 1)) then
				spanBelow = false
			end
			x1 += 1
		end
	end
	stack:clear()
end

-- Modes 0 and -1: fills everything with the floor or tile, or replaces it.
local function fillBlocks(self: EditorTool, x: number, y: number, tile: any)
	local editor = Vars.editor
	--can't fill parts or multiblocks
	if tile:block():isMultiblock() then
		return
	end

	local tester: Boolf
	local setter: Cons

	if editor.drawBlock:isOverlay() then
		local dest = tile:overlay()
		if dest == editor.drawBlock then
			return
		end
		tester = function(t: any): boolean
			return t:overlay() == dest and (t:floor():hasSurface() or not t:floor().needsSurface)
		end
		setter = function(t: any)
			t:setOverlay(editor.drawBlock)
		end
	elseif editor.drawBlock:isFloor() then
		local dest = tile:floor()
		if dest == editor.drawBlock then
			return
		end
		tester = function(t: any): boolean
			return t:floor() == dest
		end
		setter = function(t: any)
			t:setFloor(editor.drawBlock:asFloor())
			if not environment("OverlayFloor").instanceOf(t:overlay()) and not t:floor().supportsOverlay then
				t:setOverlay(block("air"))
			end
		end
	else
		local dest = tile:block()
		if dest == editor.drawBlock then
			return
		end
		tester = function(t: any): boolean
			return t:block() == dest
		end
		setter = function(t: any)
			t:setBlock(editor.drawBlock, editor.drawTeam)
		end
	end

	--replace only when the mode is 0 using the specified functions
	flood(x, y, self.mode == 0, false, tester, function(t: any)
		if editor.drawBlock.saveData then
			editor:addTileOp(
				TileOp.get(t.x, t.y, DrawOperation.opData, TileOpData.get(t.data, t.floorData, t.overlayData))
			)
			editor:addTileOp(TileOp.get(t.x, t.y, DrawOperation.opDataExtra, t.extraData))
		end

		setter(t)

		if not editor.drawBlock:synthetic() and editor.drawBlock.saveConfig then
			editor.drawBlock:placeEnded(t, nil, editor.rotation, editor.drawBlock.lastConfig)
			editor.renderer:updateStatic(t.x, t.y)
		end
	end)
end

local fill = tool("fill", 5, KeyCode.g, { "replaceall", "fillteams", "fillerase", "fillcliffs", "fillunderliquid" })
fill.edit = true
function fill.touched(self: EditorTool, x: number, y: number)
	local editor, mode = Vars.editor, self.mode
	if not Structs.inBounds(x, y, editor:width(), editor:height()) then
		return
	end
	local tile = editor:tile(x, y)

	if tile == nil then
		return
	end

	if editor.drawBlock:isMultiblock() and (mode == 0 or mode == -1) then
		--don't fill multiblocks, thanks
		pencil:touched(x, y)
		return
	end

	local air, cliff = block("air"), block("cliff")

	--mode 0 or standard, fill everything with the floor/tile or replace it
	if mode == 0 or mode == -1 then
		fillBlocks(self, x, y, tile)
	elseif mode == 1 then --mode 1 is team fill
		--only fill synthetic blocks, it's meaningless otherwise
		if tile:synthetic() then
			local dest = tile:team()
			if dest == editor.drawTeam then
				return
			end
			flood(x, y, true, false, function(t: any): boolean
				return t:getTeamID() == dest.id and t:synthetic()
			end, function(t: any)
				t:setTeam(editor.drawTeam)
			end)
		end
	elseif mode == 2 then --erase mode
		if tile:block() ~= air then
			local dest = tile:block()
			flood(x, y, false, false, function(t: any): boolean
				return t:block() == dest
			end, function(t: any)
				t:setBlock(air)
			end)
		elseif tile:overlay() ~= air then
			local dest = tile:overlay()
			flood(x, y, false, false, function(t: any): boolean
				return t:overlay() == dest
			end, function(t: any)
				t:setOverlay(air)
			end)
		end
		--otherwise, trying to erase floor (no)
	elseif mode == 3 then --cliff fill
		if not tile:block():isStatic() or tile:block() == cliff then
			return
		end
		local wasStatic = Bits.new(editor:width() * editor:height())
		flood(x, y, false, false, function(t: any): boolean
			return t:block():isStatic() and t:block() ~= cliff
		end, function(t: any)
			local rotation = 0
			for i = 0, 7 do
				local p = Geometry.d8Field[i + 1]
				local other = Vars.world.tiles:get(t.x + p.x, t.y + p.y)
				if other ~= nil and not other:block():isStatic() and not wasStatic:get(other:array()) then
					rotation = bit32.bor(rotation, bit32.lshift(1, i))
				end
			end

			if rotation ~= 0 then
				t:setBlock(cliff)
			else
				t:setBlock(air)
				wasStatic:set(t:array())
			end

			t.data = Num.int8(rotation)
		end)
	elseif mode == 4 then --fill under liquid
		if isFloorOf(editor.drawBlock, false) then
			if not tile:floor().isLiquid then
				return
			end

			local dest, destoverlay = tile:floor(), tile:overlay()

			--overlays can be rejected by the tile, leaving it unchanged
			flood(x, y, false, true, function(t: any): boolean
				return t:floor() == dest and t:overlay() == destoverlay
			end, function(t: any)
				if t:overlay() ~= editor.drawBlock then
					t:setOverlay(editor.drawBlock:asFloor())
				end
			end)
		end
	end
end

local spray = tool("spray", 6, KeyCode.r, { "replace" })
spray.edit = true
spray.draggable = true
local chance = 0.012
function spray.touched(self: EditorTool, x: number, y: number)
	local editor = Vars.editor
	--floor spray
	if editor.drawBlock:isFloor() then
		editor:drawCircle(x, y, function(tile: any)
			if Mathf.chance(chance) then
				tile:setFloor(editor.drawBlock:asFloor())
			end
		end)
	elseif self.mode == 0 then --replace-only mode, doesn't affect air
		editor:drawBlocks(x, y, function(tile: any): boolean
			return Mathf.chance(chance) and tile:block() ~= block("air")
		end)
	else
		editor:drawBlocks(x, y, function(_tile: any): boolean
			return Mathf.chance(chance)
		end)
	end
end

return table.freeze({
	zoom = zoom,
	pick = pick,
	line = line,
	pencil = pencil,
	eraser = eraser,
	fill = fill,
	spray = spray,
	all = table.freeze({ zoom, pick, line, pencil, eraser, fill, spray }),
})
