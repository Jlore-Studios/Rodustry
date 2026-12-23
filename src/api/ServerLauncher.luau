--!strict
-- Rodustry: derived from Mindustry server/src/mindustry/server/ServerLauncher.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no console, mods or sockets; end() is end_().

-- What the dedicated server's application does as it starts: loads the content, then adds the listeners that make up a
-- frame, in upstream's order. Host starts it.
--
-- Left out, for a host has its own: main()'s platform, log and crash handler, ServerControl's console, the settings'
-- folder and the mods. Not yet ported: UI.loadColors, Fonts.loadContentIconsHeadless, NetServer, and bases.load(), which
-- reads the schematics that enemy bases are built from.
local ApplicationListener = require("../core/arc/ApplicationListener")
local Core = require("../core/arc/Core")
local EventType = require("../core/game/EventType")
local Events = require("../core/arc/Events")
local Logic = require("../core/core/Logic")
local Vars = require("../core/Vars")

local ServerLauncher: any = setmetatable({}, { __index = ApplicationListener })
ServerLauncher.__index = ServerLauncher

function ServerLauncher.new(): any
	return setmetatable({ logic = nil }, ServerLauncher)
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
	Vars.headless = true

	Vars.init()
	Vars.initWorld()

	Vars.content:createBaseContent()
	Vars.content:init()

	Core.app:addListener(updating(function()
		Vars.asyncCore:begin()
	end))
	self.logic = Logic.new()
	Core.app:addListener(setmetatable({
		update = function(_self: any)
			self.logic:update()
		end,
	}, { __index = ApplicationListener }))
	Core.app:addListener(updating(function()
		Vars.asyncCore:end_()
	end))

	Events.fire(EventType.ServerLoadEvent.new())
end

return ServerLauncher
