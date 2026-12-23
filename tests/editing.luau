--!strict
-- Rodustry: original file (GPL-3.0).
-- For the map editor's specs: a game to edit in, as tools/extract/VectorsUi.java makes one, whose renderer notes what it
-- is told, and the map as the text that recorder hashes.
local Core = require("../src/core/arc/Core") :: any
local DrawList = require("../src/view/DrawList")
local EditorTool = require("../src/core/editor/EditorTool")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local Num = require("../src/core/java/Num")
local Point2 = require("../src/core/arc/math/geom/Point2")
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Vars = require("../src/core/Vars")
local World = require("../src/core/core/World")
local latest = require("./latest")

local editing = {}

-- What the renderer was told since the last step, a call a line.
local told: { string } = {}

local function tell(name: string, ...: number)
	table.insert(told, table.concat({ name :: any, ... }, " ") .. "\n")
end

-- What the renderer was told since the last call. Each run of buildings to draw anew, sorted: updateProximity goes over a building's neighbors in the order of a hash set
-- in Java, and in the order they were found here (Tile.luau's header).
function editing.told(): string
	local out: { string } = {}
	local i = 1
	while i <= #told do
		local lines = {}
		while told[i] ~= nil and string.sub(told[i], 1, 8) == "building" do
			table.insert(lines, told[i])
			i += 1
		end
		if #lines > 0 then
			table.sort(lines)
			table.move(lines, 1, #lines, #out + 1, out)
		else
			table.insert(out, told[i])
			i += 1
		end
	end
	table.clear(told)
	return table.concat(out)
end

local function flag(value: boolean): number
	return if value then 1 else 0
end

local function tileNote(name: string): (any, any) -> ()
	return function(_: any, tile: any)
		tell(name, tile.x, tile.y)
	end
end

local renderer: any = {
	blocks = {
		floor = {
			recacheTile = function(_: any, a: any, b: number?)
				if b == nil then
					tell("floor", a.x, a.y)
				else
					tell("floor", a, b)
				end
			end,
			reload = function(_: any, ignoreWalls: boolean)
				tell("reloadFloor", flag(ignoreWalls))
			end,
		},
		invalidateTile = tileNote("invalidate"),
		addFloorIndex = tileNote("addFloor"),
		removeFloorIndex = tileNote("removeFloor"),
		recacheWall = tileNote("wall"),
		updateShadowTile = tileNote("shadow"),
		recacheBuilding = function(_: any, layer: any, tile: any)
			tell("building", layer.ordinal, tile.x, tile.y)
		end,
		updateShadows = function(_: any, buildings: boolean, terrain: boolean)
			tell("shadows", flag(buildings), flag(terrain))
		end,
		reload = function(_: any)
			tell("reload")
		end,
	},
	minimap = { update = tileNote("minimap") },
}

local content: any = nil
-- As VectorsUi's: a block's icon is 32 units across for each tile of its size, and the border 32.
local atlas: any = nil

local function region(name: string, size: number): any
	return atlas:addRegion(name, Texture.new(name, size, size), 0, 0, size, size)
end

-- Runs fn with content, an empty world and a renderer that notes what it is told, in the menu, as the editor runs. What
-- draws is made here too, unless the caller says it has its own (Core.atlas and Core.batch).
function editing.within(fn: () -> (), drawing: boolean?)
	-- Made once for all the maps, unless another spec has made its own since.
	if Vars.content ~= content or not latest(content) then
		Vars.init()
		content = Vars.content
		content:createBaseContent()
		content:init()
		atlas = TextureAtlas.new()
		region("block-border", 32)
		for _, block in content:blocks() do
			block.fullIcon = region("icon-" .. block.name, block.size * 32)
		end
	end
	for _, name in { "colored-floor", "colored-wall" } do
		content:block(name).lastConfig = -1
	end
	local world, headless, maxRange = Vars.world, Vars.headless, PowerNode.maxRange
	local lastAtlas, lastBatch = Core.atlas, Core.batch
	if not drawing then
		Core.atlas, Core.batch = atlas, DrawList.new()
	end
	Vars.world = World.new()
	Vars.headless = false
	Vars.renderer = renderer
	Vars.state:set(GameState.State.menu)
	Groups.clear()
	table.clear(told)
	for _, tool in EditorTool.all do
		tool.mode = -1
	end
	local ok, err = pcall(fn)
	Groups.clear()
	Vars.world, Vars.headless, Vars.renderer, Vars.editor = world, headless, nil, nil
	Core.atlas, Core.batch = lastAtlas, lastBatch
	PowerNode.maxRange = maxRange
	for _, tool in EditorTool.all do
		tool.mode = -1
	end
	if not ok then
		error(err, 0)
	end
end

-- VectorsUi's tileText.
local function tileText(tile: any): string
	local parts: { any } = {
		tile.x,
		tile.y,
		tile:floor().name,
		tile:overlay().name,
		tile:block().name,
		tile.data,
		tile.floorData,
		tile.overlayData,
		tile.extraData,
	}
	local build = tile.build
	if build ~= nil then
		local flags = tostring(flag(build.enabled)) .. tostring(flag(build.wasVisible))
		for _, part in { build.tile.x, build.tile.y, build.rotation, build.team.id } do
			table.insert(parts, part)
		end
		table.insert(parts, Num.toInt(build.x))
		table.insert(parts, Num.toInt(build.y))
		table.insert(parts, flags)
		local config = if tile:isCenter() then build:config() else nil
		if type(config) == "table" then
			for _, p in if getmetatable(config) == Point2 then { config } else config do
				if getmetatable(p) == Point2 then
					table.insert(parts, `{p.x},{p.y}`)
				end
			end
		end
	end
	return table.concat(parts, " ")
end

-- The whole map, a tile a line.
function editing.world(): string
	local lines = {}
	for _, tile in Vars.world.tiles do
		table.insert(lines, tileText(tile) .. "\n")
	end
	return table.concat(lines)
end

return editing
