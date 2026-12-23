--!strict
-- Rodustry: original file (GPL-3.0).
-- The dialogs of a map's waves, texts and objectives, given what hardly anyone types or pastes, against
-- data/upstream/vectors/world-reading-editor.json (tools/extract/VectorsWorldReadingEditor.java): the scene's whole tree
-- and drawing after every step of each case, the waves' graph's among them, and what each dialog holds then.
local fs = require("@lune/fs")
local dialogs = require("../../editordialogs")
local json = require("../../../tools/json")
local Button = require("../../../src/core/arc/scene/ui/Button")
local Class = require("../../../src/core/java/Class") :: any
local ClickListener = require("../../../src/core/arc/scene/event/ClickListener")
local ContentLoader = require("../../../src/core/core/ContentLoader") :: any
local Core = require("../../../src/core/arc/Core")
local InputEvent = require("../../../src/core/arc/scene/event/InputEvent")
local JsonIO = require("../../../src/core/io/JsonIO") :: any
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local Locale = require("../../../src/core/java/Locale")
local MapLocales = require("../../../src/core/type/MapLocales")
local MapLocalesDialog = require("../../../src/core/editor/MapLocalesDialog")
local MapObjectives = require("../../../src/core/game/MapObjectives") :: any
local MapObjectivesDialog = require("../../../src/core/editor/MapObjectivesDialog") :: any
local Maps = require("../../../src/core/maps/Maps") :: any
local Obj = require("../../../src/core/java/Obj")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local SpawnGroup = require("../../../src/core/game/SpawnGroup") :: any
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Tmp = require("../../../src/core/arc/util/Tmp")
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any
local WaveInfoDialog = require("../../../src/core/editor/WaveInfoDialog")
local WaveSpawner = require("../../../src/core/ai/WaveSpawner") :: any
local World = require("../../../src/core/core/World") :: any

local vectors = dialogs.shared(json.decode(fs.readFile("data/upstream/vectors/world-reading-editor.json")))
local tell = dialogs.tell

local function plain(e: any): boolean
	return getmetatable(e) == Button
end

local function waves(name: string)
	local spawner = Vars.spawner
	local dialog: any
	-- as EditorWaves' is
	Vars.content = ContentLoader.new()
	Vars.content:createBaseContent()
	local ok, e = pcall(dialogs.acting, vectors, name, vectors.typed[name], function()
		-- whose alpha the units' colors take
		Tmp.c1:set(0, 0, 0, 0)
		Vars.world = World.new()
		Vars.world:resize(6, 5):fill()
		Vars.maps = setmetatable({}, Maps)
		Vars.spawner = WaveSpawner.new()
		dialog = WaveInfoDialog.new()
	end, {
		show = function()
			dialog:show()
		end,
		rules = function()
			local group = SpawnGroup.new(UnitTypes.fortress)
			group["end"] = 3
			Vars.state.rules.spawns = Seq.with(group)
		end,
		card = function(v)
			for _, l in dialogs.all(Button, plain)[v + 1]:getListeners() do
				if Obj.instanceOf(l, ClickListener) and l:getButton() == KeyCode.mouseLeft then
					l:clicked(InputEvent.new(), -1, -1)
				end
			end
		end,
		tell = function()
			tell(
				Vars.maps:writeWaves(dialog.groups),
				dialog.groups:indexOf(dialog.expandedGroup, true),
				Vars.state.rules.spawns == dialog.groups
			)
		end,
	})
	Vars.spawner = spawner
	if not ok then
		error(e, 0)
	end
end

local function where(objectives: any): string
	local s = {}
	for _, o in objectives do
		table.insert(s, `{Class.of(o):getSimpleName()}@{o.editorX},{o.editorY}<`)
		for _, parent in o.parents do
			table.insert(s, `{objectives:indexOf(parent)},`)
		end
		table.insert(s, " ")
	end
	return table.concat(s)
end

local function objectives(name: string, lists: (number) -> any)
	local dialog: any
	dialogs.acting(vectors, name, vectors.typed[name], function()
		dialog = MapObjectivesDialog.new()
	end, {
		tell = function()
			local all = dialog.canvas.objectives
			tell(string.sub(`{JsonIO.write(MapObjectives.new(all))} {where(all)}`, 1, -2))
		end,
		show = function(v)
			dialog:showObjectives(lists(v), function(out)
				tell(string.sub(`out {where(out)}`, 1, -2))
			end)
		end,
	})
end

return {
	["a wave's fields take the numbers that Java's do"] = function()
		waves("numbers")
	end,

	["waves of more units than an int or a float counts are drawn as in Java"] = function()
		waves("many")
	end,

	["texts in other alphabets are sorted, searched, copied and loaded as in Java"] = function()
		local core = Core :: any
		local settings, locales, editor, mapLocales = core.settings, Vars.locales, Vars.editor, Vars.state.mapLocales
		local dialog: any
		local ok, e = pcall(dialogs.acting, vectors, "letters", vectors.typed.letters, function()
			core.settings = Settings.new()
			core.settings:put("locale", "en")
			core.bundle:setProperties(
				StringMap.of(
					"locales.property.name",
					"a name",
					"locales.property.text",
					"a text",
					"locales.viewing",
					"seen: {0}"
				)
			)
			Vars.editor = { tags = StringMap.new() }
			Vars.state.mapLocales = nil
			Vars.locales = {}
			for i, code in { "de", "en", "fr", "nl_BE", "pt_BR" } do
				local parts = string.split(code, "_")
				Vars.locales[i] = Locale.new(parts[1], parts[2])
			end
			dialog = MapLocalesDialog.new()
		end, {
			show = function()
				local all = MapLocales.new()
				all:put("en", StringMap.of("a", "x", "b", "abc", "c", "text", "d", "Abc\nline"))
				all:put("de", StringMap.of("a", "x", "b", "b", "c", "c"))
				all:put("fr", StringMap.of("a", "y", "b", "F", "c", "text"))
				dialog:showLocales(all)
			end,
			tell = function()
				local saved = Vars.state.mapLocales
				tell(
					JsonIO.write(dialog.locales),
					dialog.selectedLocale,
					dialog.saved,
					Vars.editor.tags:get("locales") or "null",
					if saved == nil then "null" else JsonIO.write(saved)
				)
			end,
		})
		core.settings = settings
		Vars.locales, Vars.editor, Vars.state.mapLocales = locales, editor, mapLocales
		if not ok then
			error(e, 0)
		end
	end,

	["an objective's and a marker's fields take the numbers that Java's do"] = function()
		objectives("fields", function(n)
			local o = MapObjectives.allObjectiveTypes:get(n % 13).new()
			if n >= 13 then
				o.markers = { MapObjectives.allMarkerTypes:get(n - 13).new() }
			end
			o.editorX, o.editorY = 0, 2
			return Seq.with(o)
		end)
	end,

	["what isn't an objective is pasted and loaded as in Java"] = function()
		objectives("pasted", function()
			return Seq.new()
		end)
	end,
}
