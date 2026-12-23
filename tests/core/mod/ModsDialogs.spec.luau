--!strict
-- Rodustry: original file (GPL-3.0).
-- The dialogs of src/core/mod/Mods.luau against Java, whole trees and what they draw, step by step:
-- data/upstream/vectors/mods-dialogs.json (tools/extract/VectorsModsDialogs.java, whose header says what the steps are).
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local scenes = require("../../scenes")
local screens = require("../../screens")
local Button = require("../../../src/core/arc/scene/ui/Button")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local Core = require("../../../src/core/arc/Core")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem")
local FileTree = require("../../../src/core/core/FileTree")
local Log = require("../../../src/core/arc/util/Log")
local Mods = require("../../../src/core/mod/Mods")
local Obj = require("../../../src/core/java/Obj")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/mods-dialogs.json"))

local function play(name: string)
	local told: { string } = {}
	local results = 0
	local function tell(what: string)
		table.insert(told, what .. " ")
	end
	for path, text in vectors.files[name] do
		Fi.new(path):writeString(text)
	end
	Core.settings = Settings.new()
	Vars.modDirectory = Fi.new("mods")
	Vars.tree = FileTree.new()
	Vars.content = ContentLoader.new()
	Vars.content:createBaseContent()
	local mods = Mods.new()
	Vars.mods = mods
	Vars.ui = {
		loadfrag = {
			hide = function()
				tell("loadfrag.hide")
			end,
		},
		showInfoOnHidden = function(_: any, info: string)
			tell(`showInfoOnHidden {info}`)
		end,
		mods = {
			browser = {
				downloadDependencies = function(_: any, toImport: any, imported: (any) -> ())
					tell(`download {Obj.toString(toImport)}`)
					local got = Seq.new()
					for i = 0, results - 1 do
						got:add(`got{i}`)
					end
					imported(got)
				end,
			},
		},
	} :: any
	mods:load()
	mods:loadContent()
	if name == "portrait" then
		scenes.screen.width = 500
	end
	screens.play(vectors.cases[name], function() end, {
		check = function()
			Events.fire(EventType.ClientLoadEvent.new())
		end,
		import = function(v)
			mods:importMod(Fi.new(`new/{v}`))
			tell(tostring(mods:requiresReload()))
			mods.requiresReloadField = false
		end,
		reload = function()
			mods:reload()
		end,
		results = function(v)
			results = v
		end,
		button = function(v)
			local i, left = 0, v
			while true do
				local e = screens.element(i)
				if Obj.instanceOf(e, Button) then
					if left == 0 then
						e:fireClick()
						tell(tostring(mods:requiresReload()))
						return
					end
					left -= 1
				end
				i += 1
			end
		end,
	}, told, true)
end

local tests: { [string]: () -> () } = {}
for name in vectors.cases do
	tests[`{name}: its dialogs are Java's`] = function()
		local files, level = FileSystem.current, Log.level
		FileSystem.current = FileSystem.memory()
		Vars.init()
		Log.level = Log.LogLevel.none
		local ok, thrown = pcall(screens.hosted, vectors, function()
			play(name)
		end, vectors.texts)
		FileSystem.current, Log.level = files, level
		if not ok then
			error(thrown, 0)
		end
	end
end

return keep({ Core, Vars }, tests)
