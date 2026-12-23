--!strict
-- Rodustry: derived from Mindustry server/src/mindustry/server/ServerLauncher.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host stands in for main() and the console.

-- What the dedicated server's application does as it starts: loads the content, then adds the listeners that make up a
-- frame, in upstream's order. Host starts it.
--
-- Left out, for a host has its own: main()'s platform, log and crash handler, and ServerControl's console. A mod has no
-- code here, so there are no scripts to load and no class to init. asyncCore.end() is end_(). Java's Net gets the
-- platform's provider: here, the host's. Where upstream exits, with a mod's errors told, this errors.
--
-- The host's files (java/FileSystem) have the parts that enemy bases are built from: basepartnames and baseparts/, as
-- tools/files packs them. A host without them starts with no parts, and then upstream makes no enemy bases.
local ApplicationListener = require("../core/arc/ApplicationListener")
local Core = require("../core/arc/Core")
local EventType = require("../core/game/EventType")
local Events = require("../core/arc/Events")
local Fonts = require("../core/ui/Fonts")
local Log = require("../core/arc/util/Log")
local Logic = require("../core/core/Logic")
local Net = require("../core/net/Net")
local NetServer = require("../core/core/NetServer")
local Strings = require("../core/arc/util/Strings")
local UI = require("../core/core/UI")
local Vars = require("../core/Vars")

local ServerLauncher: any = setmetatable({}, { __index = ApplicationListener })
ServerLauncher.__index = ServerLauncher

function ServerLauncher.new(provider: any): any
	return setmetatable({ logic = nil, provider = provider }, ServerLauncher)
end

-- A listener that only updates.
local function updating(update: () -> ()): any
	return setmetatable({
		update = function(_self: any)
			update()
		end,
	}, { __index = ApplicationListener })
end

function ServerLauncher.init(self: any)
	Vars.net = Net.new(self.provider)
	Core.settings:setDataDirectory(Core.files:localString("config"))
	Vars.loadLocales = false
	Vars.headless = true

	Vars.loadSettings()
	Vars.init()
	Vars.initWorld()

	UI.loadColors()
	Fonts.loadContentIconsHeadless()

	Vars.content:createBaseContent()
	Vars.content:createModContent()
	Vars.content:init()
	Vars.mods:loadModPatches()

	if Vars.mods:hasContentErrors() then
		Log.err("Error occurred loading mod content:")
		for _, mod in Vars.mods:list() do
			if mod:hasContentErrors() then
				Log.err("| &ly[@]", { mod.name })
				for _, cont in mod.erroredContent do
					Log.err(
						"| | &y@: &c@",
						{
							cont.minfo.sourceFile:name(),
							(string.gsub(Strings.getSimpleMessage(cont.minfo.baseError), "\n", " ")),
						} :: { any }
					)
				end
			end
		end
		Log.err("The server will now exit.")
		error("ServerLauncher: a mod's content has errors", 0)
	end

	if Core.files:internal("basepartnames"):exists() then
		Vars.bases:load()
	end

	Core.app:addListener(updating(function()
		Vars.asyncCore:begin()
	end))
	self.logic = Logic.new()
	Vars.logic = self.logic
	Core.app:addListener(setmetatable({
		update = function(_self: any)
			self.logic:update()
		end,
	}, { __index = ApplicationListener }))
	Vars.netServer = NetServer.new()
	Core.app:addListener(updating(function()
		-- Host.reset makes a new one for each game.
		Vars.netServer:update()
	end))
	Core.app:addListener(updating(function()
		Vars.asyncCore:end_()
	end))

	Events.fire(EventType.ServerLoadEvent.new())
end

return ServerLauncher
