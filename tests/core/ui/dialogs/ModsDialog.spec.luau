--!strict
-- Rodustry: original file (GPL-3.0).
-- src/core/ui/dialogs/ModsDialog.luau and ModBrowserDialog.luau against Java, step by step, over a network that is a table
-- of answers: data/upstream/vectors/mods-browser.json (tools/extract/VectorsModBrowser.java, whose header says what the
-- steps are).
local fs = require("@lune/fs")
local assert = require("../../../assert")
local decode = require("../../../base64")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local scenes = require("../../../scenes")
local screens = require("../../../screens")
local ArrayMap = require("../../../../src/core/arc/struct/ArrayMap")
local Button = require("../../../../src/core/arc/scene/ui/Button")
local ContentLoader = require("../../../../src/core/core/ContentLoader")
local ContentType = require("../../../../src/core/ctype/ContentType")
local Core = require("../../../../src/core/arc/Core")
local CRC32 = require("../../../../src/core/java/CRC32")
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local FileTree = require("../../../../src/core/core/FileTree")
local Group = require("../../../../src/core/arc/scene/Group")
local Http = require("../../../../src/core/arc/util/Http")
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Label = require("../../../../src/core/arc/scene/ui/Label")
local LoadingFragment = require("../../../../src/core/ui/fragments/LoadingFragment")
local Log = require("../../../../src/core/arc/util/Log")
local ModListing = require("../../../../src/core/mod/ModListing") :: any
local Mods = require("../../../../src/core/mod/Mods") :: any
local ModsDialog = require("../../../../src/core/ui/dialogs/ModsDialog")
local Obj = require("../../../../src/core/java/Obj")
local OrderedSet = require("../../../../src/core/arc/struct/OrderedSet")
local Pixmap = require("../../../../src/core/arc/graphics/Pixmap")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Settings = require("../../../../src/core/arc/Settings")
local Strings = require("../../../../src/core/arc/util/Strings")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Texture = require("../../../../src/core/arc/graphics/Texture") :: any
local Throwable = require("../../../../src/core/java/Throwable")
local Time = require("../../../../src/core/arc/util/Time")
local UI = require("../../../../src/core/core/UI") :: any
local UnlockableContent = require("../../../../src/core/ctype/UnlockableContent")
local Vars = require("../../../../src/core/Vars") :: any
local Version = require("../../../../src/core/core/Version") :: any

local file = fs.readFile("data/upstream/vectors/mods-browser.json")
local vectors = json.decode(file)

local IMPORTS = {
	{ "cab/aa" },
	{ "cab/cc" },
	{ "cab/dd" },
	{ "cab/ee" },
	{ "cab/none" },
	{ "ab/none" },
	{ "cab/bb", "12" },
	{ "ab/zip" },
	{ "cab/aa", "77" },
	{ "cab/aa" },
}

-- What is on the scene and seen, in its order.
local function seen(class: any, e: any, out: { any }?): { any }
	local all = out or {}
	if not e.visibleField then
		return all
	end
	if Obj.instanceOf(e, class) then
		table.insert(all, e)
	end
	if Obj.instanceOf(e, Group) then
		for _, child in e:getChildren() do
			seen(class, child, all)
		end
	end
	return all
end

local function play(name: string)
	local made = vectors.made[name]
	local flags = made.flags
	local function has(flag: string): boolean
		return string.find(flags, flag, 1, true) ~= nil
	end
	local whole = not has("looks")
	local told: { string } = {}
	local function tell(what: string)
		table.insert(told, what .. " ")
	end

	for path, text in made.files do
		Fi.new(path):writeString(text)
	end
	local core = Core :: any
	core.settings = Settings.new()
	core.files = {
		cache = function(_: any, path: string): any
			return Fi.new("cache"):child(path)
		end,
	}
	Vars.dataDirectory = Fi.new("")
	Vars.modDirectory = Fi.new("mods")
	Vars.tmpDirectory = Fi.new("tmp")
	Vars.modDirectory:mkdirs()
	Vars.tmpDirectory:mkdirs()
	Vars.mobile, Vars.ios, Vars.steam = has("mobile"), has("ios"), has("steam")
	if has("steam") then
		core.settings:put("c-steamid", "12")
	end
	if has("failed") then
		core.settings:put("mod-b-failed", true)
		core.settings:put("mod-b-enabled", false)
		core.settings:put("mod-c-enabled", false)
	end
	if has("off") then
		-- what was switched off before it was there
		core.settings:put("mod-a-enabled", false)
		core.settings:put("mod-b-enabled", false)
	end

	-- The network.
	local requests: { () -> () } = {}
	Http.transport = function(request: any, respond: any, fail: any)
		table.insert(requests, function()
			local address = request.urlField
			tell(`get {address} {request.timeoutField}`)
			local answer = made.answers[address] or vectors.answers[address] or { -1, "unreachable" }
			if answer[1] == -1 then
				local cause = if answer[3] ~= nil then Throwable.new("java.lang.RuntimeException", answer[3]) else nil
				fail(Throwable.new("java.io.IOException", answer[2], cause))
			else
				local headers = {}
				for key, value in answer[2] do
					table.insert(headers, { key, value })
				end
				respond(answer[1], decode(answer[3]), headers)
			end
		end)
	end
	local chooser: any = nil
	Vars.platform = {
		showFileChooser = function(_: any, params: any)
			chooser = params
			local extensions = table.concat(params.extensionsField, ", ")
			tell(`chooser {params.openField} {params.allowMultiple} [{extensions}]`)
		end,
		viewListing = function(_: any, pub: any)
			tell(`viewListing {pub:steamTitle()}`)
		end,
		publish = function(_: any, pub: any)
			tell(`publish {pub:steamTitle()}`)
		end,
	}
	Log.logger = function(_level: any, text: string)
		tell(`log {(string.match(text, "^[^\n]*"))}`)
	end

	Vars.tree = FileTree.new()
	Vars.content = ContentLoader.new()
	Vars.content:createBaseContent()
	local mods = Mods.new()
	Vars.mods = mods
	if has("dex") then
		-- What Android says of a jar it can't load, and an error that says nothing.
		local MESSAGES: { [string]: string } = { ["0"] = "ab Writable Dex ab", ["1"] = "writable-dex" }
		local own: any = mods
		function own.importMod(_self: any, file: any)
			error(Throwable.new("java.io.IOException", MESSAGES[file:name()]), 0)
		end
	end
	local ui: any = setmetatable({}, UI)
	Vars.ui = ui
	-- Java's own stack traces aren't the port's, so an exception is told and not shown.
	function ui.showException(self: any, a: any, b: any)
		self.loadfrag:hide()
		local text, thrown = if b == nil then "" else a, if b == nil then a else b
		tell(`showException {text} ({Strings.getFinalMessage(thrown) or "null"})`)
	end
	ui.content = {
		show = function(_: any, content: any)
			tell(`content {content.name}`)
		end,
	}
	mods:load()
	mods:loadContent()
	for _, kind in (ContentType :: any).all do
		for _, content in Vars.content:getBy(kind) do
			if content.minfo.mod ~= nil and Obj.instanceOf(content, UnlockableContent) then
				content.uiIcon = core.atlas:find("item-copper")
			end
		end
	end
	if has("tall") then
		scenes.screen.width = 500
	end
	if has("wide") then
		scenes.screen.width, scenes.screen.height = 1500, 700
	end

	local dialog: any
	local names = screens.names()
	local posted: { () -> () } = {}
	local app = scenes.app
	function app.openURI(_self: any, uri: string): boolean
		tell(`openURI {uri}`)
		return true
	end
	function app.openFolder(_self: any, folder: string): boolean
		tell(`openFolder {folder}`)
		return true
	end
	function app.exit(_self: any)
		tell("exit")
	end
	if not whole then
		function app.post(_self: any, runnable: () -> ())
			table.insert(posted, runnable)
		end
	end

	local function build()
		ui.loadfrag = LoadingFragment.new()
		ui.loadfrag:build(core.scene.root)
		dialog = ModsDialog.new()
		ui.mods = dialog
		dialog.withUpdates = OrderedSet.new()
	end

	local function textOf(b: any): string
		if Obj.instanceOf(b, ImageButton) and b:getStyle().imageUp ~= nil then
			return screens.named(names, b:getStyle().imageUp)
		end
		local texts = {}
		for _, label in seen(Label, b) do
			table.insert(texts, tostring(label:getText()))
		end
		return table.concat(texts, "|")
	end
	local function press(b: any)
		tell(`<{textOf(b)}>`)
		if not b:isDisabled() then
			b:fireClick()
		end
	end

	local ops: { [string]: (number) -> () } = {
		mods = function()
			dialog:show()
		end,
		browser = function()
			dialog.browser:show()
		end,
		net = function(n)
			for _ = 1, n do
				local request = table.remove(requests, 1)
				if request == nil then
					break
				end
				request()
			end
		end,
		any = function(n)
			local top = core.scene:getDialog()
			local from = if ui.loadfrag:shown() or top == nil then core.scene.root else top
			local all = seen(Button, from)
			if #all > 0 then
				press(all[n % #all + 1])
			end
		end,
		escape = function()
			local top = core.scene:getDialog()
			if top == nil then
				return
			end
			local event = InputEvent.new()
			event.type = InputEvent.InputEventType.keyDown
			event.keyCode = KeyCode.escape
			top:fire(event)
		end,
		choose = function(n)
			if chooser == nil then
				return
			end
			local folder = Fi.new("new")
			local found = if folder:exists() then folder:list() else {}
			table.sort(found, function(a: any, b: any): boolean
				return a:name() < b:name()
			end)
			local files = {}
			for i = 1, math.min(n, #found) do
				files[i] = found[i]
			end
			local asked = chooser
			chooser = nil
			asked:handleChooseResult(files)
		end,
		icon = function()
			for _, m in mods:list() do
				if m.iconTexture == nil then
					m.iconTexture = Texture.new(Pixmap.new(7, 7))
				end
			end
		end,
		resize = function()
			Events.fire(EventType.ResizeEvent.new())
		end,
		order = function()
			local all = dialog.browser.modList
			tell(if all == nil
				then "null"
				else all:toString(" ", function(m: any): string
					return m.repo
				end))
		end,
		repo = function()
			mods:getMod("b"):setRepo("cab/bb")
		end,
		github = function(n)
			local repo, release = IMPORTS[n + 1][1], IMPORTS[n + 1][2]
			if release == nil then
				dialog:githubImportMod(repo, repo == "cab/cc", n == 0)
			else
				dialog:githubImportMod(repo, repo == "cab/bb", release, true)
			end
		end,
		releases = function(n)
			local repos = { "cab/dd", "cab/dd", "cab/ee", "cab/none", "cab/zz" }
			dialog:viewReleases(repos[n + 1], n == 0, n < 2)
		end,
		dependencies = function(n)
			local wanted = if n == 0 then Seq.with("b", "zz", "a", "yy") else Seq.with("zz")
			dialog.browser:downloadDependencies(wanted, function(got: any)
				tell(`got {Obj.toString(got)}`)
			end)
		end,
		state = function()
			tell(tostring(mods:requiresReload()))
			tell(core.settings:getString("lastmod", nil) or "null")
			for _, m in mods:list() do
				local repo, version = m:getRepo() or "null", m.meta.version or "null"
				tell(`{m.name} {version} {m:enabled()} {m:shouldBeEnabled()} {repo} {dialog:hasUpdate(m)};`)
			end
			local all = {}
			local folders = { tmp = "tmp", modIconCache = "modIconCache", mods = "mods", cache = "cache/modIconCache" }
			for folder, path in folders do
				local from = Fi.new(path)
				for _, child in if from:exists() then from:list() else {} do
					table.insert(all, `{folder}/{child:name()}`)
				end
			end
			table.sort(all)
			tell(`[{table.concat(all, ", ")}]`)
		end,
		look = function(n)
			local now = table.clone(posted)
			table.clear(posted)
			for _, run in now do
				run()
			end
			core.scene:act(n)
		end,
	}

	-- The steps whose names have words of their own.
	for _, step in vectors.cases[name] do
		local op: string = step[1]
		local want = string.match(op, "^press (.*)$")
		if want ~= nil then
			ops[op] = function(n)
				local same, like = {}, {}
				for _, b in seen(Button, core.scene.root) do
					local text = textOf(b)
					if text == want then
						table.insert(same, b)
					end
					if string.find(text, want, 1, true) ~= nil then
						table.insert(like, b)
					end
				end
				local found = (if #same > 0 then same else like)[n + 1]
				if found == nil then
					error(`{name}: no button to {op} {n}`, 0)
				end
				press(found)
			end
		end
		local text = string.match(op, "^type (.*)$")
		if text ~= nil then
			ops[op] = function(n)
				local all = seen(TextField, core.scene.root)
				local field = all[#all - n]
				if field ~= nil then
					-- The recorder's font has few letters.
					field:setOnlyFontChars(false)
					field:setText(text)
					field:change()
				end
			end
		end
	end

	if not whole then
		local last = ""
		for op, run in table.clone(ops) do
			ops[op] = function(n)
				run(n)
				local texts, places = {}, {}
				for _, label in seen(Label, core.scene.root) do
					table.insert(texts, `{tostring(label:getText())}|`)
					local at = scenes.bits(label.x, label.y, label:getWidth(), label:getHeight(), label.color.a)
					table.insert(places, at .. ";")
				end
				local shown = table.concat(texts)
				if shown ~= last then
					table.insert(told, shown)
				end
				last = shown
				tell(string.format("%d", CRC32.of(buffer.fromstring(table.concat(places)))))
			end
		end
	end

	screens.play(vectors.cases[name], build, ops, told, whole)
end

local tests: { [string]: () -> () } = {
	["a version's tag, a version and the release that matches are Java's"] = function()
		local build, revision = Version.build, Version.revision
		local ok, thrown = pcall(function()
			-- Each null keeps its place, as false.
			for _, row in json.decode(file, { null = false }).versions do
				local text: string? = row[1] or nil
				local where = tostring(text)
				assert.equal(ModsDialog.parseVersionTag(text), row[2] or nil, where)
				assert.equal(ModsDialog.parseVersion(text), row[3] or nil, where)
				local matches = {}
				for _, at in { { 160, 8 }, { 160, 0 }, { 159, 8 }, { -1, 0 } } do
					Version.build, Version.revision = at[1], at[2]
					local listing = ModListing.new()
					if text ~= nil then
						listing.releases = ArrayMap.new()
						listing.releases:put(text, ModListing.ModRelease.new())
						listing.releases:put("160", nil)
					end
					table.insert(matches, tostring(ModsDialog.matchesGameVersionString(text)))
					table.insert(matches, tostring(ModsDialog.matchesGameVersion(ModsDialog.parseVersion(text))))
					table.insert(matches, tostring(listing:getMatchingRelease() ~= nil))
				end
				assert.equal(table.concat(matches, " "), row[4], where)
			end
		end)
		Version.build, Version.revision = build, revision
		if not ok then
			error(thrown, 0)
		end
	end,
}
for name in vectors.cases do
	tests[`{name}: what is shown, fetched and done is Java's`] = function()
		local files, level, logger, transport = FileSystem.current, Log.level, Log.logger, Http.transport
		local millis = Time.millis()
		-- 2025-12-23, which a listing without a date has: a later one than any other's but those of 2100.
		Time.setMillis(1766448000000)
		local build, revision, kind = Version.build, Version.revision, Version.type
		FileSystem.current = FileSystem.memory()
		Vars.init()
		Vars.headless = false
		Log.level = Log.LogLevel.err
		Version.build, Version.revision, Version.type = 160, 8, "official"
		local ok, thrown = pcall(screens.hosted, vectors, function()
			Events.collect(function()
				play(name)
			end)()
		end, vectors.texts)
		FileSystem.current, Log.level, Log.logger, Http.transport = files, level, logger, transport
		Version.build, Version.revision, Version.type = build, revision, kind
		Time.setMillis(millis)
		if not ok then
			error(thrown, 0)
		end
	end
end

return keep({ Core, Vars }, tests)
