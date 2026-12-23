--!strict
-- Rodustry: original file (GPL-3.0).
-- SettingsMenuDialog against upstream's: the "settings" case of tools/extract/VectorsArcDialogs.java.
local assert = require("../../../assert")
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local Blocks = require("../../../../src/core/content/Blocks") :: any
local Button = require("../../../../src/core/arc/scene/ui/Button")
local Core = require("../../../../src/core/arc/Core")
local DesktopInput = require("../../../../src/core/input/DesktopInput") :: any
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local Icon = require("../../../../src/core/gen/Icon")
local Items = require("../../../../src/core/content/Items") :: any
local Log = require("../../../../src/core/arc/util/Log")
local Mathf = require("../../../../src/core/arc/math/Mathf") :: any
local MobileInput = require("../../../../src/core/input/MobileInput") :: any
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local OS = require("../../../../src/core/arc/util/OS") :: any
local Obj = require("../../../../src/core/java/Obj")
local Planets = require("../../../../src/core/content/Planets") :: any
local Rand = require("../../../../src/core/arc/math/Rand")
local Sector = require("../../../../src/core/type/Sector")
local Seq = require("../../../../src/core/arc/struct/Seq")
local ServerGroup = require("../../../../src/core/net/ServerGroup")
local Settings = require("../../../../src/core/arc/Settings")
local SettingsMenuDialog = require("../../../../src/core/ui/dialogs/SettingsMenuDialog")
local Slider = require("../../../../src/core/arc/scene/ui/Slider")
local TechTree = require("../../../../src/core/content/TechTree")
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")
local Texture = require("../../../../src/core/arc/graphics/Texture")
local Throwable = require("../../../../src/core/java/Throwable")
local UI = require("../../../../src/core/core/UI")
local Vars = require("../../../../src/core/Vars") :: any
local ZipFile = require("../../../../src/core/java/ZipFile")
local ZipOutputStream = require("../../../../src/core/java/ZipOutputStream")
local screens = require("../../../screens")

local tell = dialogs.tell
local SettingsTable = SettingsMenuDialog.SettingsTable

local function hex(bytes: buffer): string
	return (string.gsub(buffer.tostring(bytes), ".", function(ch)
		return string.format("%02x", string.byte(ch))
	end))
end

-- Runs with a file system of its own, and puts back what the case changes that tests/dialogs.luau doesn't.
local function withFiles(run: (root: any) -> ())
	local system = FileSystem.current
	FileSystem.current = FileSystem.memory()
	local was = { OS.isWindows, OS.isMac }
	local names, saves = {}, {}
	local tabs = {}
	local ok, e = pcall(function()
		require("../../../entities").content()
		for _, planet in Vars.content:planets() do
			names[planet] = planet.localizedName
			if planet.sectors.size > 0 and getmetatable(planet.sectors:get(0)) ~= Sector then
				-- the dump's sectors have their class once their planet is ready
				planet:init()
			end
			for _, sector in planet.sectors do
				saves[sector] = { sector.save, sector.info }
			end
		end
		for _, item in { Items.titanium, Items.beryllium } do
			tabs[item] = item.databaseTabs:copy()
		end
		run(Fi.new("/tmp/abcFM"))
	end)
	for planet, name in names do
		planet.localizedName = name
	end
	for sector, had in saves do
		sector.save, sector.info = had[1], had[2]
	end
	for item, had in tabs do
		item.databaseTabs = had
	end
	OS.isWindows, OS.isMac = was[1], was[2]
	FileSystem.current = system
	if not ok then
		error(e, 0)
	end
end

-- The interface's own, but for what it asks and tells.
local function interface(): any
	local ui = Vars.ui
	ui.confirmed = nil
	function ui.showException(_: any, e: any)
		tell(`exception {Throwable.simpleName(e.className)} {e:getMessage()}`)
	end
	function ui.showConfirm(self: any, title: string, text: string, confirmed: () -> ())
		tell(`confirm {title} {text}`)
		self.confirmed = confirmed
	end
	function ui.loadAnd(_: any, run: () -> ())
		tell("loads")
		run()
	end
	ui.language = {
		show = function()
			tell("language")
		end,
	}
	ui.controls = {
		show = function()
			tell("controls")
		end,
	}
	return setmetatable(ui, UI)
end

local function platform(asked: { any }): any
	return {
		updateLobby = function()
			tell("lobby")
		end,
		beginForceLandscape = function()
			tell("landscape")
		end,
		endForceLandscape = function()
			tell("portrait")
		end,
		showFileChooser = function(_: any, params: any)
			tell(`asks {params.openField} {params.fileName} {table.concat(params.extensionsField, ",")}`)
			asked[1] = params
		end,
	}
end

local function newSaves(): any
	local saves = { slots = nil :: any }
	function saves.deleteAll(_: any)
		tell("deletes all")
	end
	function saves.resetSave(_: any)
		tell("resets")
	end
	function saves.getSaveSlots(self: any): any
		return self.slots
	end
	function saves.slot(sector: any, name: string): any
		return {
			isSector = function()
				return sector ~= nil
			end,
			getSector = function()
				return sector
			end,
			delete = function(slot: any)
				tell("deletes " .. name)
				saves.slots:remove(slot)
			end,
		}
	end
	return saves
end

-- Categories as a mod adds them.
local function addCategories(dialog: any)
	dialog:addCategory("abc", "liquid-water", function(t: any)
		t:checkPref("a", true)
		t:textPref("b", "cab")
		t:textPref("c", "a", function(v)
			tell("c " .. v)
		end)
		t:areaTextPref("ab", "abc\nbca")
		t:areaTextPref("bc", "b", function(v)
			tell("bc " .. v)
		end)
		local made = t:sliderPref("ca", 3, 1, 9, 2, function(i)
			return `{i}a`
		end, function(v)
			tell(`ca {v}`)
		end)
		tell(made.title)
		t:sliderPref("cb", 5, 1, 9, function(i)
			return `{i}b`
		end)
		tell(tostring(t:getSettings().size))
	end)
	dialog:addCategory("bca", nil, function(t: any)
		local own: any = setmetatable({}, SettingsTable.Setting)
		SettingsTable.Setting.construct(own, "hints")
		function own.add(self: any, table_: any)
			self:addDesc(table_:add(self.title):get())
			table_:row()
		end
		t:pref(own)
	end)
	dialog:addCategory("cab", Icon.play, function() end)
	dialog:addCategory("ccc", function() end)
	tell(tostring(dialog:getCategories().size))
end

-- Turns a phone's keyboard on and off, and makes the settings of a phone that has it on. Each gets the input it asks for.
local function keyboards()
	local control, input, host = Vars.control, (Core :: any).input, Vars.platform
	local given: { any } = {}
	Vars.control = {
		setInput = function(_: any, new: any)
			table.insert(given, getmetatable(new))
		end,
	}
	(Core :: any).input = setmetatable({
		setUseKeyboard = function(_: any, keyboard: boolean)
			table.insert(given, keyboard)
		end,
	}, { __index = input })
	Vars.platform = setmetatable({
		beginForceLandscape = function() end,
	}, { __index = host })
	local ok, thrown = pcall(function()
		for _, setting in SettingsMenuDialog.new().game:getSettings() do
			if setting.name == "keyboard" then
				setting.changed(true)
				setting.changed(false)
			end
		end
		Vars.mobile = true
		(Core :: any).settings:put("keyboard", true)
		SettingsMenuDialog.new()
	end);
	(Core :: any).settings:remove("keyboard")
	Vars.control, (Core :: any).input, Vars.platform = control, input, host
	if not ok then
		error(thrown, 0)
	end
	assert.equal(#given, 6)
	for i, want in { DesktopInput, true, MobileInput, false, DesktopInput, true } :: { any } do
		assert.equal(given[i] == want, true, `{i}`)
	end
end

-- Turns the community's servers off and on: the list is cleared, and fetched, as the cached servers that are read first
-- tell. There's no address to ask.
local function communityServers(page: any)
	local names = { "defaultServers", "cachedServers", "loadedServerCache", "serverCacheFile", "serverJsonURLs" }
	local had: { [string]: any } = {}
	for _, name in names do
		had[name] = Vars[name]
	end
	Vars.defaultServers, Vars.cachedServers = Seq.with("a server"), Seq.new()
	Vars.loadedServerCache, Vars.serverJsonURLs = false, {}
	Vars.serverCacheFile = Fi.new("/tmp/abcServers/servers.json")
	Vars.serverCacheFile:writeString('[{"name":"abc","address":"bca"}]')
	local ok, thrown = pcall(function()
		for _, setting in page:getSettings() do
			if setting.name == "communityservers" then
				setting.changed(false)
				assert.equal(Vars.defaultServers.size, 0, "turned off")
				assert.equal(Vars.cachedServers.size, 0, "turned off, nothing is fetched")
				Vars.defaultServers:add("a server")
				setting.changed(true)
				assert.equal(Vars.defaultServers.size, 0, "turned on")
				assert.equal(Vars.cachedServers:first().name, "abc")
				return
			end
		end
		error("no communityservers")
	end)
	for _, name in names do
		Vars[name] = had[name]
	end
	if not ok then
		error(thrown, 0)
	end
end

return keep({ Mathf, Vars }, {
	["every page of it, and what clears, exports and imports a player's data"] = function()
		withFiles(function(root)
			local asked: { any } = {}
			local saves = newSaves()
			local built, slider = "", 0
			local core = Core :: any
			local serpulo, erekir = Planets.serpulo, Planets.erekir

			local function settings()
				core.settings = Settings.new()
				core.settings:setDataDirectory(root)
				core.settings:load()
				Vars.dataDirectory = root
				Vars.customMapDirectory = root:child("maps")
				Vars.saveDirectory = root:child("saves")
				Vars.modDirectory = root:child("mods")
				Vars.schematicDirectory = root:child("schematics")
				Vars.assetCacheDirectory = root:child("cache")
				Vars.tmpDirectory = root:child("tmp")
				Vars.mapPreviewDirectory = root:child("previews")
				local files: any = MockFiles.new()
				function files.get(_: any, name: string, _type: any): any
					return root:child("local/" .. name)
				end
				core.files = files
			end

			local function build()
				for name, text in
					{
						["maps/a.msav"] = "a",
						["saves/1.msav"] = "b",
						["saves/sub/2.msav"] = "c",
						["mods/m.zip"] = "d",
						["cache/c.png"] = "e",
						["tmp/t"] = "f",
						["previews/p"] = "g",
					}
				do
					root:child(name):writeString(text)
				end
				settings()
				Log.logger = function(level: any, text: string)
					tell(`{level.name} {string.split(text, "\n")[1]}`)
				end
				Vars.ui = interface()
				Vars.renderer = {
					toggleBloom = function(_: any, on: boolean)
						tell(`bloom {on}`)
					end,
				}
				Vars.control = {
					saves = saves,
					setInput = function(_: any, on: any)
						tell(`input {if getmetatable(on) == DesktopInput then "DesktopInput" else "MobileInput"}`)
						assert.equal(getmetatable(on) == DesktopInput or getmetatable(on) == MobileInput, true)
					end,
				}
				Vars.universe = {
					clearLoadoutInfo = function()
						tell("loadout")
					end,
				}
				Vars.platform = platform(asked)
				Vars.headless = true
				for _, planet in Vars.content:planets() do
					planet.localizedName = planet.name
				end
				for _, tex in core.atlas:getTextures() do
					tex:setFilter(Texture.TextureFilter.nearest, Texture.TextureFilter.nearest)
				end
				Events.run(EventType.Trigger.enablePixelation, function()
					tell("pixels")
				end)
				Vars.mobile = true
				keyboards()
				-- a phone's, another's, then a computer's, whose defaults stay
				core.settings:put("landscape", true)
				local phone = SettingsMenuDialog.new()
				Vars.ios = true
				core.settings:put("fpscap", 245)
				local other = SettingsMenuDialog.new()
				Vars.mobile, Vars.ios = false, false
				Vars.steam, OS.isWindows, OS.isMac = true, true, true
				core.settings:put("fullscreen", true)
				local dialog = SettingsMenuDialog.new()
				Vars.steam, OS.isWindows, OS.isMac = false, false, false
				dialogs.all = { dialog, phone, other }
				addCategories(dialog)
				built = dialogs.heard()
			end

			local texts = { "", "bca", "a\nb" }
			local function chosen(message: string): any
				local file: any = Fi.new("/tmp/abcFM/out/none.zip")
				return setmetatable({
					copyTo = function()
						error("RuntimeException: " .. message, 0)
					end,
				}, { __index = file })
			end
			local files = {
				root:child("out/a.zip"),
				root:child("out/b.txt"),
				root:child("out/c.zip"),
				chosen("it is too short"),
				chosen("no"),
			}

			dialogs.play("settings", build, {
				built = function()
					communityServers(dialogs.all[1].game)
					tell(string.sub(built, 1, -2))
				end,
				button = function(v)
					local count = 0
					local i = 0
					while screens.element(i) ~= nil do
						count += if Obj.instanceOf(screens.element(i), TextButton) then 1 else 0
						i += 1
					end
					dialogs.nth(TextButton, if v < 0 then count + v else v):fireClick()
				end,
				check = function(v)
					local i = 0
					while true do
						local e = screens.element(i)
						if getmetatable(e) == Button then
							if v == 0 then
								e:fireClick()
								return
							end
							v -= 1
						end
						i += 1
					end
				end,
				slider = function(v)
					slider = v
				end,
				slide = function(v)
					tell(tostring(dialogs.nth(Slider, slider):setValue(v)))
				end,
				text = function(v)
					dialogs.type(0, texts[v + 1])
				end,
				text2 = function(v)
					dialogs.type(1, texts[v + 1])
				end,
				area = function(v)
					dialogs.type(3, texts[v + 1])
				end,
				made = function()
					Vars.ui.settings = dialogs.all[1]
					Vars.ui.consolefrag = {
						close = function()
							tell("closes")
						end,
					}
				end,
				mobile = function(v)
					Vars.mobile = v > 0
				end,
				ios = function(v)
					Vars.ios = v > 0
				end,
				typed = function()
					tell(tostring(core.input:useKeyboard()))
				end,
				serve = function()
					-- nothing to ask: the game's own list of places isn't changed
					Vars.serverJsonURLs = {}
					Mathf.rand = Rand.new(7) -- it shuffles them
					Vars.serverCacheFile = root:child("server_list.json")
					Vars.serverCacheFile:writeString(
						'[{"name": "abc", "address": ["a", "b"]}, {"name": "ca", "address": "c"}]'
					)
					Vars.defaultServers:add(ServerGroup.new("bca", { "a" }))
				end,
				servers = function()
					tell(tostring(Vars.loadedServerCache))
					for _, list in { Vars.defaultServers, Vars.cachedServers } do
						for _, group in list do
							tell(`{group.name} {table.concat(group.addresses, ",")}`)
						end
					end
				end,
				unserve = function()
					Vars.defaultServers:clear()
					Vars.cachedServers:clear()
					Vars.loadedServerCache = false
				end,
				phone = function()
					dialogs.all[2] = SettingsMenuDialog.new()
				end,
				filters = function()
					for _, tex in core.atlas:getTextures() do
						tell(`{tex.minFilter.name} {tex.magFilter.name}`)
					end
				end,
				yes = function()
					Vars.ui.confirmed()
				end,
				choose = function(v)
					asked[1]:handleChooseResult({ files[v + 1] })
				end,
				folder = function()
					local paths = {}
					root:walk(function(f)
						local path = string.gsub(f:path(), "backups/%d+", "backups/n")
						table.insert(paths, `{path}={if f:extEquals("zip") then "" else hex(f:readBytes())}`)
					end)
					table.sort(paths)
					tell(table.concat(paths, "\n"))
				end,
				zip = function()
					local entries = {}
					local zip = ZipFile.new(files[1]:file())
					for _, e in zip:entries() do
						table.insert(entries, `{e:getName()}={hex(zip:getInputStream(e):readAllBytes())}`)
					end
					table.sort(entries)
					tell(table.concat(entries, "\n"))
				end,
				save = function()
					core.settings:forceSave()
				end,
				empty = function()
					local zip = ZipOutputStream.new(files[3]:write(false))
					zip:putNextEntry(ZipFile.ZipEntry.new("a"))
					zip:close()
				end,
				forget = function()
					root:child("settings.bin"):delete()
				end,
				crash = function(v)
					root:child(if v == 0 then "last_log.txt" else "crashes/a.txt"):writeString("abc")
				end,
				keep = function()
					core.settings:put("abuuid", "a")
					core.settings:put("usid-b", "b")
					core.settings:put("unlocks", "c")
				end,
				keys = function()
					local keys = core.settings:keys()
					table.sort(keys)
					for _, key in keys do
						local value = core.settings:get(key, nil)
						tell(`{key}={if type(value) == "buffer" then hex(value) else Obj.toString(value)}`)
					end
				end,
				research = function()
					for _, node in TechTree.all do
						if node.content ~= Blocks.conveyor and node.content ~= Blocks.turbineCondenser then
							continue
						end
						for _, stack in node.finishedRequirements do
							stack.amount = 5
						end
						node:save()
					end
					Items.titanium.databaseTabs:add(serpulo)
					Items.beryllium.databaseTabs:add(erekir)
					Items.titanium:quietUnlock()
					Items.beryllium:quietUnlock()
				end,
				sectors = function(v)
					local a, b = serpulo.sectors:get(3), erekir.sectors:get(1)
					if v > 0 then
						saves.slots = Seq.with(
							saves.slot(a, "a"),
							saves.slot(b, "b"),
							saves.slot(nil, "c"),
							saves.slot(serpulo.sectors:get(5), "d"),
							saves.slot(erekir.sectors:get(6), "e")
						)
						a.save, b.save = saves.slots:get(0), saves.slots:get(1)
						a.info.name, b.info.name = "abc", "abc"
					end
					tell(
						`{a.save ~= nil}{b.save ~= nil}{a.info.name or "null"}{b.info.name or "null"}{saves.slots.size}`
					)
				end,
			})
		end)
	end,
})
