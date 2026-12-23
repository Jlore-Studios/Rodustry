--!strict
-- Rodustry: original file (GPL-3.0).
-- What a launcher does with Vars and the content, against Java's (data/upstream/vectors/world-launch.json, from
-- tools/extract/VectorsWorldMaps.java): loadSettings with made-up files and settings, what the loggers print, show and
-- write, and the blocks' colors from a made-up image. The files are in memory.
local fs = require("@lune/fs")
local assert = require("../assert")
local json = require("../../tools/json")
local keep = require("../keep")
local Application = require("../../src/core/arc/Application")
local AssetManager: any = require("../../src/core/arc/assets/AssetManager")
local Core: any = require("../../src/core/arc/Core")
local EventType = require("../../src/core/game/EventType")
local Events = require("../../src/core/arc/Events")
local Fi: any = require("../../src/core/arc/files/Fi")
local FileSystem = require("../../src/core/java/FileSystem")
local Files: any = require("../../src/core/arc/Files")
local Locale = require("../../src/core/java/Locale")
local Log: any = require("../../src/core/arc/util/Log")
local MockApplication: any = require("../../src/core/arc/mock/MockApplication")
local MockFiles: any = require("../../src/core/arc/mock/MockFiles")
local MockGraphics: any = require("../../src/core/arc/mock/MockGraphics")
local Pixmap: any = require("../../src/core/arc/graphics/Pixmap")
local Scl = require("../../src/core/arc/scene/ui/layout/Scl")
local Settings = require("../../src/core/arc/Settings")
local Strings = require("../../src/core/arc/util/Strings")
local Time = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/world-launch.json"))

local Rooted: any = setmetatable({}, MockFiles)
Rooted.__index = Rooted

-- Files whose internal and local paths are in one folder each.
function Rooted.get(_self: any, name: string, type_: any): any
	if type_ == Files.FileType.absolute then
		return Fi.new(name)
	end
	return Fi.new(`/root/{if type_ == Files.FileType.internal then "internal" else "local"}/{name}`)
end

local App: any = setmetatable({}, MockApplication)
App.__index = App

function App.getType(self: any): any
	local types = (Application :: any).ApplicationType
	return if self.android then types.android else types.desktop
end

function App.post(self: any, run: () -> ())
	table.insert(self.posted, run)
end

local function put(name: string, text: string)
	local file = Fi.new("/root/" .. name)
	file:parent():mkdirs()
	file:writeString(text)
end

-- Runs the test with files of its own, and puts back what the launch changes outside Core and Vars.
local function launching(test: () -> ()): () -> ()
	return function()
		local system, machine = FileSystem.current, Locale.getDefault()
		local logger, formatter, level, useColors = Log.logger, Log.formatter, Log.level, Log.useColors
		local ok, err = pcall(test)
		FileSystem.current = system
		Locale.setDefault(machine)
		Log.logger, Log.formatter, Log.level, Log.useColors = logger, formatter, level, useColors
		Scl.setProduct(1)
		local Binding: any = require("../../src/core/input/Binding")
		Core.settings = Settings.new()
		Binding.select:resetToDefault()
		if not ok then
			error(err, 0)
		end
	end
end

-- A launch's files, and settings some earlier one saved.
local function prepare(case: any)
	FileSystem.current = FileSystem.memory()
	for _, file in java.settings.files do
		-- An outside bundle's languages, only where there is one.
		if case.external ~= nil or string.sub(file[1], 1, 5) ~= "local" then
			put(file[1], file[2])
		end
	end
	if case.external ~= nil then
		put("local/bundle.properties", case.external)
	end
	Core.files = setmetatable({}, Rooted)
	-- A phone's scale reads the screen's density.
	Core.graphics = MockGraphics.new()
	Core.app = setmetatable({ android = case.isAndroid, posted = {} }, App)

	local saved = Settings.new()
	saved:setDataDirectory(Fi.new(if case.steam then "/root/local/saves" else "/root/data"))
	saved:load()
	if case.locale ~= nil then
		saved:put("locale", case.locale)
	end
	if case.uiscale ~= nil then
		saved:put("uiscale", case.uiscale)
	end
	saved:put("keybind-default-keyboard-select-key", case.key)
	saved:forceSave()

	Core.settings = Settings.new()
	Core.settings:setDataDirectory(Fi.new("/root/data"))
	Locale.setDefault(Locale.new(case.machine))
	Core.bundle = nil
	Vars.headless, Vars.steam, Vars.loadLocales = case.headless, case.steam, case.loadLocales
end

local ESC = string.char(27)

return keep({ Core, Vars }, {
	["settings load as Java's do, with the text of the player's language"] = launching(function()
		local Binding: any = require("../../src/core/input/Binding")
		for i, case in java.settings.cases do
			prepare(case)
			local logged: { string } = {}
			Log.logger = function(level: any, text: string)
				table.insert(logged, `{level.name} {text}`)
			end
			Vars.loadSettings()

			local texts: { [string]: string } = {}
			if Core.bundle ~= nil then
				for _, key in { "a", "b", "c", "global", "footer", "none" } do
					texts[key] = Core.bundle:get(key)
				end
			end
			assert.equal(
				{
					app = Core.settings:getAppName(),
					data = string.sub(Core.settings:getDataDirectory():path(), #"/root/" + 1),
					android = Vars.android,
					locale = Core.settings:getString("locale"),
					blocksync = Core.settings:getBool("blocksync"),
					key = Binding.select.value.key.ordinal,
					uiscale = Core.settings:getInt("uiscale"),
					scl = Scl.scl(),
					machine = Locale.getDefault():toString(),
					bundle = if Core.bundle == nil then nil else Core.bundle:getLocale():toString(),
					texts = texts,
					posts = #Core.app.posted,
					logged = logged,
				} :: any,
				case.after,
				`case {i}`
			)
			assert.equal(Core.settings.shouldAutosave, false)

			-- What a client posts loads the fonts of the languages that need their own.
			local Fonts: any = require("../../src/core/ui/Fonts")
			local loadExtraFonts, loaded = Fonts.loadExtraFonts, 0
			Fonts.loadExtraFonts = function()
				loaded += 1
			end
			local ok, err = pcall(function()
				for _, run in Core.app.posted do
					run()
				end
			end)
			Fonts.loadExtraFonts = loadExtraFonts
			assert.truthy(ok, tostring(err))
			assert.equal(loaded, case.after.posts, `case {i}, the fonts`)
		end
		assert.equal(#java.settings.cases, 12)
	end),

	["a client is told that its text comes from outside"] = launching(function()
		prepare({
			key = 40,
			machine = "en",
			external = "bundle.external = From {0}\n",
			headless = false,
			steam = false,
			isAndroid = false,
			loadLocales = true,
		})
		Log.logger = function() end
		local told: { string } = {}
		Vars.ui = {
			showInfo = function(_: any, text: string)
				table.insert(told, text)
			end,
		}
		Vars.loadSettings()
		Time.delta = 9
		Time.update()
		assert.equal(told, {})
		Time.delta = 2
		Time.update()
		assert.equal(told, { "From /root/local/bundle" })
	end),

	["a launcher's assets load the settings, and then the game's variables"] = launching(function()
		local before, did = table.clone(Vars), {}
		Core.files = MockFiles.new()
		Vars.loadSettings = function()
			table.insert(did, "loadSettings")
		end
		Vars.init = function()
			table.insert(did, "init")
		end
		local ok, err = pcall(function()
			local assets = AssetManager.new()
			local descriptor = assets:load(Vars.new())
			assert.equal(did, {}, "nothing before its turn")
			assets:finishLoading()
			assert.equal(did, { "loadSettings", "init" })
			assert.equal(descriptor.fileName, "Vars")
		end)
		Vars.loadSettings, Vars.init = before.loadSettings, before.init
		assert.truthy(ok, tostring(err))
	end),

	["what is logged is printed, shown and written as Java's"] = launching(function()
		for i, case in java.loggers do
			FileSystem.current = FileSystem.memory()
			Core.settings = Settings.new()
			Core.settings:setDataDirectory(Fi.new("/root/deep/data"))
			Vars.headless = case.headless
			Vars.ui = nil
			Vars.loadedLogger, Vars.loadedFileLogger = false, false
			Log.useColors, Log.level = case.colors, Log.LogLevel.debug
			local printed: { string } = {}
			local format = Log.DefaultLogFormatter.new()
			local printing = false
			Log.formatter = function(text: string, useColors: boolean, args: { any }): string
				local out = format(text, useColors, args)
				-- A line is formatted once for the logger, and then again as it is printed.
				if printing then
					table.insert(printed, out .. "\n")
				end
				return out
			end
			local function say(when: string)
				Log.debug("@ @", { when, 1 } :: { any })
				Log.info("&lgcolored&fr @ [accent]markup[]", { when })
				Log.warn("&ly" .. when .. " &unknown")
				Log.err("two\nlines, " .. when)
				Log.log(Log.LogLevel.info, `{ESC}[31mraw code{ESC}[0m {when}`)
				Log.logger(Log.LogLevel.info, `&lgunformatted&fr {when}`)
			end

			local shown: { string } = {}
			local drop = Events.collect(Vars.loadLogger)
			local logger = Log.logger
			Log.logger = function(level: any, text: string)
				printing = true
				logger(level, text)
				printing = false
			end
			local once = Log.logger
			Vars.loadLogger()
			assert.truthy(rawequal(Log.logger, once), "loaded once")
			if case.other then
				Vars.loadFileLogger(Fi.new("/root/other/log.txt"))
			else
				Vars.loadFileLogger()
			end
			once = Log.logger
			Vars.loadFileLogger()
			assert.truthy(rawequal(Log.logger, once), "loaded once")
			say("early")
			if not case.headless then
				Vars.ui = {
					consolefrag = {
						addMessage = function(_: any, message: string)
							table.insert(shown, message)
						end,
					},
				}
				Events.fire(EventType.ClientLoadEvent.new())
				say("late")
			end
			drop()

			local function escaped(text: string): string
				return Strings.replace(text, ESC, "<ESC>")
			end
			local file = Fi.new(if case.other then "/root/other/log.txt" else "/root/deep/data/last_log.txt")
			for k, message in shown do
				shown[k] = escaped(message)
			end
			assert.equal(Core.settings:getAppName(), case.app)
			assert.equal(escaped(table.concat(printed)), case.printed, `case {i}: printed`)
			assert.equal(shown, case.shown, `case {i}: shown`)
			assert.equal(escaped(file:readString()), case.file, `case {i}: written`)
		end
		assert.equal(#java.loggers, 4)
	end),

	["a log file that can't be made is an error in the log, and no more"] = launching(function()
		FileSystem.current = FileSystem.memory()
		local logged: { string } = {}
		Log.logger = function(level: any, _: string)
			table.insert(logged, level.name)
		end
		Fi.new("/root/data/last_log.txt"):mkdirs()
		Core.settings = Settings.new()
		Core.settings:setDataDirectory(Fi.new("/root/data"))
		Vars.loadedFileLogger = false
		Vars.loadFileLogger()
		assert.equal(logged, { "err" })
		assert.equal(Vars.loadedFileLogger, true)
		Log.info("still here")
		assert.equal(logged, { "err", "info" })
	end),

	["blocks take their colors from the image as Java's do"] = launching(function()
		local ColorMapper: any = require("../../src/core/world/ColorMapper")
		FileSystem.current = FileSystem.memory()
		Vars.init()
		Vars.content:createBaseContent()
		for i, case in java.colors do
			local width = #case.image
			local image = Pixmap.new(width, 2)
			for x, color in case.image do
				image:set(x - 1, 0, color)
				image:set(x - 1, 1, 0xff00ffff)
			end
			Core.files = setmetatable({}, Rooted)
			Core.files:internal("sprites"):mkdirs()
			Core.files:internal("sprites/block_colors.png"):writePng(image)
			Vars.content:loadColors()
			for id, want in case.blocks do
				local block = Vars.content:block(id - 1)
				assert.equal(
					{ block.mapColor:rgba(), block.squareSprite, block.hasColor } :: { any },
					want,
					`image {i}: {block.name}`
				)
			end
			for x, name in case.found do
				local color = bit32.bor(case.image[x] % 2 ^ 32, 255)
				assert.equal(
					ColorMapper.get(if color >= 2 ^ 31 then color - 2 ^ 32 else color).name,
					name,
					`image {i}, {x}`
				)
			end
		end
		assert.equal(#java.colors, 2)
		Vars.init()
	end),
})
