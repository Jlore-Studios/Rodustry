--!strict
-- Rodustry: original file (GPL-3.0).
-- The dialog of a map's world processors against data/upstream/vectors/editor-processors.json
-- (tools/extract/VectorsEditorProcessors.java): the scene's whole tree and drawing after every step, and the world's blocks.
local fs = require("@lune/fs")
local dialogs = require("../../editordialogs")
local entities = require("../../entities")
local json = require("../../../tools/json")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Core = require("../../../src/core/arc/Core")
local EditorRenderer = require("../../../src/core/editor/EditorRenderer") :: any
local Fonts = require("../../../src/core/ui/Fonts") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local Iconc = require("../../../src/core/gen/Iconc") :: any
local LogicBlock = require("../../../src/core/world/blocks/logic/LogicBlock") :: any
local MapProcessorsDialog = require("../../../src/core/editor/MapProcessorsDialog")
local Obj = require("../../../src/core/java/Obj")
local Team = require("../../../src/core/game/Team") :: any
local Tile = require("../../../src/core/world/Tile") :: any
local Vars = require("../../../src/core/Vars") :: any
local World = require("../../../src/core/core/World") :: any

local vectors = dialogs.shared(json.decode(fs.readFile("data/upstream/vectors/editor-processors.json")))
local tell = dialogs.tell

local W, H = 5, 4

local function processor(x: number, y: number, tag: string?, icon: number)
	local tile = Vars.world:tile(x, y)
	tile:setBlock(Blocks.worldProcessor, Team.sharded, 0)
	tile.build.tag = tag
	tile.build.iconTag = icon
end

local function world(n: number)
	local tiles = Vars.world:resize(W, H)
	for i = 0, W * H - 1 do
		local x, y = i % W, i // W
		tiles:set(
			x,
			y,
			Tile.new(x, y, if x % 2 == 0 then Blocks.darksand else Blocks.deepwater, Blocks.air, Blocks.air)
		)
	end
	if n == 1 then
		processor(0, 0, "abc", 0)
		processor(1, 1, nil, Iconc.add)
		processor(1, 2, "Mac", Iconc.blockDuo)
		processor(3, 3, "", 0)
		processor(4, 0, "x", 0)
		for _, at in { { 1, 0 }, { 0, 1 }, { 4, 1 }, { 2, 1 } } do
			tiles:get(at[1], at[2]):setBlock(Blocks.stoneWall)
		end
		tiles:get(2, 3):setBlock(Blocks.router, Team.sharded, 0)
	elseif n == 4 then
		processor(0, 0, "abc", 0)
		tiles:get(0, 1):setBlock(Blocks.stoneWall)
	elseif n >= 2 then
		tiles:eachTile(function(tile)
			if n == 2 or tile.x < W - 1 or tile.y < H - 1 then
				tile:setBlock(Blocks.copperWall, Team.sharded, 0)
			end
		end)
	end
end

local function blocks()
	Vars.world.tiles:eachTile(function(tile)
		if tile:block() ~= Blocks.air then
			local out = `{tile.x},{tile.y} {tile:block().name}`
			local build = tile.build
			if Obj.instanceOf(build, LogicBlock.LogicBuild) then
				out ..= ` {build.team:toString()} {build.tag or "null"} {build.iconTag} {build.rotation} {build.code}`
			end
			tell(out .. ";")
		end
	end)
end

return {
	["world processors are found, added, named, given icons and deleted as in Java"] = function()
		entities.content()
		local control, renderer, headless = Vars.control, Vars.renderer, Vars.headless
		local walls = { Blocks.darksand.wall, Blocks.deepwater.wall }
		local shown = false
		local dialog: any
		local ok, e = pcall(dialogs.acting, vectors, "processors", { "", "ab", "MAC", "x", "a." }, function()
			local ui = Vars.ui
			function ui.showConfirm(_self: any, text: string, confirmed: () -> ())
				tell("confirm", text)
				confirmed()
			end
			function ui.showTextInput(
				_self: any,
				title: string,
				text: string,
				length: number,
				def: string,
				confirmed: (string) -> ()
			)
				tell("input", title, text, length, def)
				confirmed(if def == "" then "Abc" else def .. "x")
			end
			ui.logic = {
				show = function(_self: any, code: string, executor: any, privileged: boolean, modified: (string) -> ())
					tell("logic", code, executor ~= nil, privileged)
					modified("end")
				end,
			}
			ui.editor = {
				isShown = function(): boolean
					return shown
				end,
			}
			-- as Java's run is
			Vars.headless = true
			Vars.editor = { renderer = EditorRenderer.new() }
			Vars.renderer = {
				blocks = {
					floor = {
						recacheTile = function(_self: any, x: number, y: number)
							tell("floor", x, y)
						end,
					},
				},
			}
			Vars.control = {
				input = {
					config = {
						showConfig = function(_self: any, build: any)
							tell("config", build.tile.x, build.tile.y)
						end,
					},
					panCamera = function(_self: any, position: any)
						tell("pan", position:toString())
					end,
				},
			}
			Fonts.registerIcon("duo", "block-duo", Iconc.blockDuo, (Core.atlas :: any):find("block-duo"))
			Blocks.darksand.wall, Blocks.deepwater.wall = Blocks.duneWall, Blocks.air
			Vars.world = World.new()
			world(0)
			dialog = MapProcessorsDialog.new()
		end, {
			show = function()
				dialog:show()
			end,
			world = world,
			editor = function(v)
				shown = v > 0
			end,
			game = function(v)
				Vars.state.rules.editor = v == 1
				Vars.state:set(if v > 0 then GameState.State.playing else GameState.State.menu)
			end,
			tell = blocks,
		})
		Groups.clear()
		Vars.control, Vars.renderer, Vars.headless = control, renderer, headless
		Blocks.darksand.wall, Blocks.deepwater.wall = walls[1], walls[2]
		if not ok then
			error(e, 0)
		end
	end,
}
