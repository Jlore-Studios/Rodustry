--!strict
-- Rodustry: original file (GPL-3.0).
-- A game for the data patch specs, as upstream's ApplicationTests.launchApplication(false) makes one: headless, with the
-- base game's content, initialized.
local Core = require("../src/core/arc/Core")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Log = require("../src/core/arc/util/Log")
local Logic = require("../src/core/core/Logic")
local Vars = require("../src/core/Vars") :: any

local patches = {}

local logic = Logic.new()

-- Vars.logic.reset().
function patches.reset()
	logic:reset()
end

function patches.launch()
	Vars.headless = true
	Core.bundle = I18NBundle.createEmptyBundle()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

-- The tests, each in a game of its own that is reset before and after it, and with the log quiet. Everything global goes
-- back as it was, and later specs get the base content new.
function patches.suite(tests: { [string]: () -> () }): { [string]: () -> () }
	local out = {}
	for name, test in tests do
		out[name] = function()
			local old = { Vars.headless, Core.bundle, Log.logger } :: { any }
			Log.logger = function() end
			local ok, thrown = pcall(function()
				patches.launch()
				patches.reset()
				test()
				patches.reset()
			end)
			Vars.headless, Core.bundle, Log.logger = table.unpack(old, 1, 3)
			Vars.init()
			Vars.content:createBaseContent()
			if not ok then
				error(thrown, 0)
			end
		end
	end
	return out
end

return patches
