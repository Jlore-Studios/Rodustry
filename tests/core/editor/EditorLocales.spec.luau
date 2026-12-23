--!strict
-- Rodustry: original file (GPL-3.0).
-- The dialog of a map's texts against data/upstream/vectors/editor-locales.json (tools/extract/VectorsEditorLocales.java):
-- the scene's whole tree and drawing after every step of each case, what's saved and what's copied.
local fs = require("@lune/fs")
local dialogs = require("../../editordialogs")
local json = require("../../../tools/json")
local Core = require("../../../src/core/arc/Core")
local Iconc = require("../../../src/core/gen/Iconc")
local JsonIO = require("../../../src/core/io/JsonIO")
local Locale = require("../../../src/core/java/Locale")
local MapLocales = require("../../../src/core/type/MapLocales")
local MapLocalesDialog = require("../../../src/core/editor/MapLocalesDialog")
local Settings = require("../../../src/core/arc/Settings")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local TextField = require("../../../src/core/arc/scene/ui/TextField")
local Vars = require("../../../src/core/Vars") :: any

local vectors = dialogs.shared(json.decode(fs.readFile("data/upstream/vectors/editor-locales.json")))
local tell = dialogs.tell

local CODES = { "de", "en", "fr", "nl_BE", "pt_BR" }
local SOME = { "add", "admin", "copy", "download", "link", "save", "trash", "units", "upload" }

local function texts(n: number): any
	local all = MapLocales.new()
	if n == 1 or n == 2 then
		all:put("en", StringMap.of("a", "x", "b", "abc", "c", "text", "d", "Abc\nline"))
		all:put("de", StringMap.of("a", "x", "b", "b", "c", "c"))
		all:put("fr", StringMap.of("a", "y", "b", "F", "c", "text"))
	end
	if n == 2 then
		for _, code in CODES do
			for i = 0, 6 do
				if i % 3 ~= 0 or code == "en" then
					if not all:containsKey(code) then
						all:put(code, StringMap.new())
					end
					all:get(code):put("ab" .. i, if i % 3 == 1 then "x" .. i else code .. i)
				end
			end
		end
	end
	return all
end

local function play(name: string, typed: { string })
	local core = Core :: any
	local settings = core.settings
	local locales, editor, mapLocales = Vars.locales, Vars.editor, Vars.state.mapLocales
	local names = table.clone(Iconc.NAMES)
	local function icons(few: { string })
		table.clear(Iconc.NAMES)
		table.move(few, 1, #few, 1, Iconc.NAMES)
	end
	local dialog: any
	local ok, e = pcall(dialogs.acting, vectors, name, typed, function()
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
		for i, code in CODES do
			local parts = string.split(code, "_")
			Vars.locales[i] = Locale.new(parts[1], parts[2])
		end
		dialog = MapLocalesDialog.new()
	end, {
		show = function(v)
			dialog:showLocales(texts(v))
		end,
		forget = function(v)
			Core.settings:put("locale", CODES[v + 1])
		end,
		few = function(v)
			icons(if v > 0 then SOME else names)
		end,
		long = function()
			for _, field in dialogs.all(TextField) do
				field:setProgrammaticChangeEvents(false)
				field:appendText(string.rep("x", 1100))
				tell(#field:getText())
			end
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
	icons(names)
	core.settings = settings
	Vars.locales, Vars.editor, Vars.state.mapLocales = locales, editor, mapLocales
	if not ok then
		error(e, 0)
	end
end

local BUNDLES = "de:\na = b\\nc\r\nb = \\\\n\ren = x:\rfr:\n\nnl_BE:x\npt_BR:\nab:\na=b:\nb = = c"

return {
	["a map's texts are searched, named, written, added and removed as in Java"] = function()
		play("main", { "", "a", "b", "abc", "x", "text \\n more\\\\n", "c", " a=b:c", "A", "B" })
	end,

	["languages are added, copied and loaded as in Java"] = function()
		play("menus", {
			"a = b\nc=d\r\nab = b\\nc\\\\nx = 1\r = 2\nde:\nx",
			BUNDLES,
			"a = x\n",
			"",
			"e",
			"ENG",
			"x",
			"abc",
		})
	end,

	["all of them are copied, loaded and taken back as in Java"] = function()
		play("all", { BUNDLES, "ab", "x", "" })
	end,

	["a text is given to the others, seen in each and taken back as in Java"] = function()
		play("property", { "", "a", "ENG", "FR", "x", "abc", "c", "du", "Co pper", "zzz", "ad" })
	end,

	["the filter leaves the cards that Java's does"] = function()
		play("filter", { "", "x", "X1" })
	end,

	["changes are saved, searches kept and columns made as in Java"] = function()
		play("kept", { "", "a", "b", "abc", ".", " = abc\nq = w\n", "de:\n = abc\nen:\n" })
	end,

	["an icon is found and put after a text as in Java"] = function()
		play("icons", { "", "Co pper", "zzzz", "ad", "crux", "scatter", "D", "down" })
	end,
}
