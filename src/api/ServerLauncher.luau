--!strict
-- Rodustry: derived from Mindustry server/src/mindustry/server/ServerLauncher.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the frame's listeners and the content; no enemy bases, icons or mods yet.

-- What the dedicated server's application does as it starts: loads the content, then adds the listeners that make up a
-- frame, in upstream's order. Host starts it.
--
-- Left out, for a host has its own: main()'s platform, log and crash handler, ServerControl's console, the settings'
-- folder and the mods. asyncCore.end() is end_(). Java's Net gets the platform's provider: here, the host's.
--
-- Partial, each left out here though a game that needs it would miss it:
--   - bases.load(), which reads the schematics that enemy bases are built from out of the game's assets.
--   - UI.loadColors and Fonts.loadContentIconsHeadless (not yet ported): names of colors and icons in text.
local ApplicationListener = require("../core/arc/ApplicationListener")
local Core = require("../core/arc/Core")
local EventType = require("../core/game/EventType")
local Events = require("../core/arc/Events")
local Logic = require("../core/core/Logic")
local Net = require("../core/net/Net")
local NetServer = require("../core/core/NetServer")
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
	Vars.headless = true

	Vars.init()
	Vars.initWorld()

	Vars.content:createBaseContent()
	Vars.content:init()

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
