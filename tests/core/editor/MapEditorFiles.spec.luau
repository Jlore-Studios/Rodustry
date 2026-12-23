--!strict
-- Rodustry: original file (GPL-3.0).
-- The map editor's files against Java's: a map it begins to edit, the picture of one, and the map it makes of its own.
-- data/upstream/vectors/save-worlds.json's "edits", from tools/extract/VectorsSavesWorlds.java, which says what a row has.
-- The game isn't headless there, for the renderer, the camera, the player and the player's input to be told.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local assert = require("../../assert")
local savefiles = require("../../savefiles")
local Core: any = require("../../../src/core/arc/Core")
local EditorTile = require("../../../src/core/editor/EditorTile") :: any
local Fi = require("../../../src/core/arc/files/Fi")
local MapEditor = require("../../../src/core/editor/MapEditor")
local MapIO = require("../../../src/core/io/MapIO")
local NetClient = require("../../../src/core/core/NetClient") :: any
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Player = require("../../../src/core/entities/Player") :: any
local Vars: any = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local same = savefiles.same
local f = Num.floatToString

local told: { string } = {}
local floors, shadows, minimaps = 0, 0, 0

local function edited(editor: any): { any }
	local tags = {}
	for _, entry in editor.tags do
		table.insert(tags, `{entry.key}={savefiles.ordered(entry.value)}`)
	end
	table.sort(tags)
	local map = editor:createMap(Fi.new("new.msav"))
	local all = true
	for i = 0, Vars.world.tiles.width * Vars.world.tiles.height - 1 do
		all = all and getmetatable(Vars.world.tiles:geti(i)) == EditorTile
	end
	local player, input = Vars.player, Vars.control.input
	local row: { any } = {
		`{editor:width()}x{editor:height()} {f(editor.brushSize)} {editor.drawBlock:toString()} {editor:isLoading()} {all}`,
		serde.hash("sha256", table.concat(tags, "\n")),
		editor.tags:get("steamid", "none"),
		`{table.concat(told)}{floors} {shadows} {minimaps}`,
		`{f(player.x)} {f(player.y)} {player.team.id} {Core.camera.position:toString()} {if input.controlledType
				== nil
			then "null"
			else input.controlledType:toString()}`,
		`{map.file:path()} {map.width} {map.height} {map.custom} {Obj.equals(map.tags, editor.tags)} {map.tags == editor.tags} {map.version}`,
	}
	table.insert(row, (savefiles.written()))
	return row
end

local LABELS =
	{ "the editor", "the tags", "the workshop's id", "what the renderer is told", "the player", "the map made" }

local function check(editor: any, java: { any })
	local ours = edited(editor)
	for i, label in LABELS do
		assert.equal(ours[i], java[i + 1], `{java[1]}: {label}`)
	end
	same(ours[7], java[8], java[1])
end

local function unheadless(headless: boolean, fn: () -> ())
	Vars.headless = headless
	local ok, err = pcall(fn)
	Vars.headless = true
	if not ok then
		error(err, 0)
	end
end

local rows = savefiles.vectors("worlds").edits
local tests: { [string]: () -> () } = {}

for i = 0, #rows / 2 - 1 do
	local name = rows[2 * i + 1][1]
	tests[`the editor takes {name}, and its picture, as Java's does`] = function()
		Core.camera = { position = Vec2.new() }
		Vars.control = {
			input = { controlGroups = table.create(10, false), controlledType = Vars.content:unit("dagger") },
			sound = { addAmbientSource = function() end },
		}
		Vars.netClient = NetClient.new()
		Vars.renderer = {
			blocks = {
				floor = {
					recacheTile = function()
						floors += 1
					end,
				},
				-- Java's have no chunks here, and keep nothing to draw.
				invalidateTile = function() end,
				recacheBuilding = function() end,
				addFloorIndex = function() end,
				removeFloorIndex = function() end,
				updateShadowTile = function()
					shadows += 1
				end,
			},
			minimap = {
				update = function()
					minimaps += 1
				end,
			},
		}
		local editor: any = MapEditor.new()
		Vars.editor = editor
		editor.renderer = setmetatable({
			resize = function(_: any, width: number, height: number)
				table.insert(told, `{width}x{height} {editor:isLoading()} `)
			end,
		}, { __index = editor.renderer })
		savefiles.begin(i)
		floors, shadows, minimaps = 0, 0, 0
		table.clear(told)
		Vars.player = Player.create()
		Vars.logic:reset()
		Vars.steam = i ~= 1
		local file =
			Fi.new(if i == 0 then "1127400/98765/map.msav" elseif i == 1 then "1127400/4/map.msav" else "c/d/map.msav")
		file:writeBytes(buffer.fromstring(fs.readFile("upstream/mindustry/" .. name)), false)
		local map = MapIO.createMap(file, false)
		editor.brushSize = 9
		editor.drawBlock = Vars.content:block("duo")
		unheadless(false, function()
			editor:beginEdit(map)
		end)
		check(editor, rows[2 * i + 1])
		table.clear(told)
		local picture = MapIO.writeImage(Vars.world.tiles)
		-- a color that is no block's
		picture:set(1, 1, 0x12345678)
		unheadless(i % 2 == 0, function()
			editor:beginEdit(picture)
		end)
		check(editor, rows[2 * i + 2])
		Vars.steam = false
		Vars.control, Vars.renderer, Vars.editor, Vars.player, Vars.netClient, Core.camera =
			nil, nil, nil, nil, nil, nil
	end
end

return savefiles.inGame(tests)
