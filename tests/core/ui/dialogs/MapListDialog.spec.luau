--!strict
-- Rodustry: original file (GPL-3.0).
-- MapListDialog, and with it CustomGameDialog, MapPlayDialog and EditorMapsDialog, against upstream's: the "maps" case of
-- tools/extract/VectorsArcMapDialogs.java.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local ClickListener = require("../../../../src/core/arc/scene/event/ClickListener")
local Core = require("../../../../src/core/arc/Core") :: any
local CustomGameDialog = require("../../../../src/core/ui/dialogs/CustomGameDialog")
local DataOutputStream = require("../../../../src/core/java/DataOutputStream") :: any
local DeflaterOutputStream = require("../../../../src/core/java/DeflaterOutputStream") :: any
local EditorMapsDialog = require("../../../../src/core/ui/dialogs/EditorMapsDialog")
local ElementGestureListener = require("../../../../src/core/arc/scene/event/ElementGestureListener")
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local JsonIO = require("../../../../src/core/io/JsonIO")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Log = require("../../../../src/core/arc/util/Log")
local Map = require("../../../../src/core/maps/Map")
local MapListDialog = require("../../../../src/core/ui/dialogs/MapListDialog")
local MapPlayDialog = require("../../../../src/core/ui/dialogs/MapPlayDialog")
local Maps = require("../../../../src/core/maps/Maps")
local Obj = require("../../../../src/core/java/Obj")
local SaveIO = require("../../../../src/core/io/SaveIO") :: any
local StringMap = require("../../../../src/core/arc/struct/StringMap")
local Vars = require("../../../../src/core/Vars") :: any

local tell = dialogs.tell

-- A file last changed when it's said to be.
local function aged(file: any, modified: number): any
	return setmetatable({
		lastModified = function(): number
			return modified
		end,
	}, { __index = file })
end

local function newMap(file: string, modified: number, custom: boolean, spawns: number, teams: number, ...: string): any
	local at = aged(Fi.new(`/tmp/abcMaps/{file}.msav`), modified)
	local map: any = Map.new(at, 5, 6, StringMap.of(...), custom)
	map.spawns = spawns
	for i = 0, teams - 1 do
		map.teams:add(i)
	end
	return map
end

-- What MapIO.createMap reads of a map.
local function write(file: any, ...: string)
	local tags = { ... }
	local out = DataOutputStream.new(DeflaterOutputStream.new(file:write(false)))
	local bytes = require("../../../../src/core/java/ByteArrayOutputStream").new()
	local meta = DataOutputStream.new(bytes)
	meta:writeShort(#tags / 2)
	for _, tag in tags do
		meta:writeUTF(tag)
	end
	out:write(buffer.fromstring(string.char(table.unpack(SaveIO.header))))
	out:writeInt(SaveIO.getVersion().version)
	out:writeInt(bytes:size())
	out:write(bytes:toByteArray())
	out:close()
end

return keep({}, {
	["the maps to play and to edit, their filters, and what's done with one"] = function()
		local system = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local names = {}
		local statics = MapListDialog.statics
		local view = statics.view
		local asked: any = nil

		local root = Fi.new("/tmp/abcMaps")
		root:child("a.msav"):writeBytes(buffer.fromstring("\137PNG\r\n\26\n\0"))
		write(root:child("b.msav"), "name", "bbb")
		write(root:child("c.msav"), "name", "CAB")
		write(root:child("d.msav"), "name", "Abc", "width", "3")
		write(root:child("e.msav"), "a", "b")
		root:child("f.msav"):writeString("abc")
		local files = {}
		for i, chosen in { { "a" }, { "b", "c" }, { "d" }, { "e" }, { "f" } } do
			files[i] = {}
			for n, name in chosen do
				-- each newer than the last, as VectorsArcMapDialogs sets them: files as old as each other have no order
				files[i][n] = aged(root:child(name .. ".msav"), (string.byte(name) - 96) * 86400000)
			end
		end

		local function newMaps(): any
			local maps: any = Maps.new()
			function maps.importMap(_: any, file: any): any
				tell("imports " .. file:name())
				local map: any = Map.new(file, 1, 1, StringMap.of("name", `ccc{file:nameWithoutExtension()}`), true)
				map.texture = Core.atlas:find("a").texture
				maps:all():add(map)
				return map
			end
			function maps.removeMap(_: any, map: any)
				tell("removes " .. map:name())
				maps:all():remove(map)
			end
			return maps
		end

		local function build()
			statics.view = nil
			Vars.ui = dialogs.asking()
			local maps = newMaps()
			Vars.maps = maps
			Vars.control = {
				playMap = function(_: any, map: any, rules: any, playtest: boolean)
					tell(`plays {map:name()} {JsonIO.write(rules)} {playtest}`)
				end,
			}
			Vars.editor = { tags = StringMap.new() }
			Vars.platform = {
				showFileChooser = function(_: any, params: any)
					tell(`asks {params.openField} {table.concat(params.extensionsField, ",")}`)
					asked = params
				end,
				viewListing = function(_: any, map: any)
					tell("views " .. map:name())
				end,
			}
			Log.logger = function(level: any, text: string)
				tell(`{level.name} {string.split(text, "\n")[1]}`)
			end
			for _, planet in Vars.content:planets() do
				names[planet] = planet.localizedName
				planet.localizedName = planet.name
			end
			local page, other = Core.atlas:find("error").texture, Core.atlas:find("a").texture
			local a = newMap(
				"abc",
				5,
				true,
				1,
				2,
				"name",
				"abc",
				"author",
				"cab [a]b",
				"description",
				"bca\nabc",
				"steamid",
				"7"
			)
			local b = newMap("cab", 3, false, 0, 1, "name", "cab", "rules", "{planet:erekir,winWave:5}")
			local d = newMap("w/bca", 9, false, 2, 3, "name", "[scarlet]Bca", "author", "Ccc")
			local e = newMap("aaa", 5, false, 0, 0, "name", "aaa", "rules", "{planet:sun}")
			local f = newMap("cab2", 6, true, 4, 0, "name", "cabb", "description", "Cc")
			a.texture = page
			b.texture = other
			d.workshop = true
			d.texture = other
			e.mod = { meta = { name = "b", displayName = "A [accent]Cc[]b" } }
			f.texture = page
			Core.assets = {
				get = function(_: any, name: string): any
					tell("gets " .. name)
					return page
				end,
			}
			for _, map in { a, b, d, e, f, b } do
				maps:all():add(map)
			end
			Core.settings:put("hiscoreabc7", 12)
			Events.on(EventType.MapMakeEvent, function()
				tell("makes " .. Vars.editor.tags:toString())
			end)
			dialogs.all = { CustomGameDialog.new(), EditorMapsDialog.new(), MapPlayDialog.new() }
			Vars.ui.custom = dialogs.all[1]
			Vars.ui.editor = {
				show = function()
					tell("editor")
				end,
				beginEditMap = function(_: any, file: any)
					if file:name() == "cab.msav" then
						error("RuntimeException: no", 0)
					end
					tell("edits " .. file:toString())
				end,
			}
			dialogs.all[3].playListener = function()
				tell("listens")
			end
		end

		local ok, e = pcall(dialogs.playMaps, "maps", build, {
			view = function()
				local had = statics.view
				tell(
					`{had.showBuiltIn} {had.showCustom} {had.showModded} {had.searchAuthor} {had.searchDescription} `
						.. `{had.searchModname} {had.priority.name} {had.planets:toString()}`
				)
			end,
			reread = function()
				-- the next dialog made reads them again
				statics.view = nil
				CustomGameDialog.new()
			end,
			right = function(v: number)
				for _, l in dialogs.nth(ImageButton, v):getListeners() do
					if Obj.instanceOf(l, ClickListener) and l:getButton() == KeyCode.mouseRight then
						l:clicked(nil, 0, 0)
					end
				end
			end,
			long = function(v: number)
				for _, l in dialogs.nth(ImageButton, v):getListeners() do
					if Obj.instanceOf(l, ElementGestureListener) then
						tell(tostring(l:longPress(nil, 0, 0)))
					end
				end
			end,
			steam = function(v: number)
				Vars.steam = v > 0
			end,
			choose = function(v: number)
				asked:handleChooseResult(files[v + 1])
			end,
			map = function(v: number)
				dialogs.all[3]:showMap(Vars.maps:all():get(v), true)
			end,
			search = function()
				dialogs.all[1].dialog.dialog.ruleSearch = "solar"
			end,
			named = function()
				local all = Vars.maps:all()
				all:add(newMap("un0", 1, true, 0, 0, "name", "unknown0"))
				all:add(newMap("un2", 2, true, 0, 0, "name", "unknown2"))
				all:add(newMap("un3", 3, true, 0, 0, "name", "abc cab bca abc cab bca abc cab"))
			end,
			made = function()
				tell(Vars.editor.tags:toString())
			end,
		})
		for planet, name in names do
			planet.localizedName = name
		end
		statics.view = view
		FileSystem.current = system
		if not ok then
			error(e, 0)
		end
	end,
})
