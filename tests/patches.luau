--!strict
-- Rodustry: original file (GPL-3.0).
-- A game for the specs of mods and data patches, as upstream's ApplicationTests.launchApplication(false) makes one:
-- headless, with the base game's content, initialized.
local Attribute = require("../src/core/world/meta/Attribute")
local Core = require("../src/core/arc/Core")
local DataPatcher = require("../src/core/mod/DataPatcher")
local Groups = require("../src/core/gen/Groups")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Log = require("../src/core/arc/util/Log")
local Events = require("../src/core/arc/Events")
local Logic = require("../src/core/core/Logic")
local TechTree = require("../src/core/content/TechTree") :: any
local Vars = require("../src/core/Vars") :: any

local patches = {}

local logic: any = nil
-- What a Logic listens for stops at once: only its own methods are wanted, and its listeners would outlive the spec.
Events.collect(function()
	logic = Logic.new()
end)()

-- Vars.logic.reset().
function patches.reset()
	logic:reset()
end

-- The base game's content, new. The tech trees are statics that upstream never clears, and a node's parent is looked up
-- by name: without this, content would be put in the first tree the process made.
function patches.base()
	TechTree.all:clear()
	TechTree.roots:clear()
	Vars.init()
	Vars.content:createBaseContent()
end

-- Starts a headless game with a quiet log and no bundle. What it returns puts back all that the game and its content
-- change outside Vars, and makes the base content new for the specs after this one.
function patches.launch(): () -> ()
	local headless, bundle, logger, useColors = Vars.headless, Core.bundle, Log.logger, Log.useColors
	local atlas = Core.atlas
	local attributes, attributeMap = table.clone(Attribute.all), Attribute.map:copy()
	Vars.headless = true
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.atlas = nil :: any
	Log.logger = function() end
	-- An earlier spec's entities, the file the patcher's parser read last, and the content that failed in the last pack
	-- that had some.
	Groups.init()
	DataPatcher.parser = nil
	DataPatcher.dpMod.erroredContent:clear()
	patches.base()
	return function()
		Vars.headless, Core.bundle, Log.logger, Log.useColors = headless, bundle, logger, useColors
		Core.atlas = atlas
		Attribute.all, Attribute.map = attributes, attributeMap
		patches.base()
	end
end

-- The tests of an upstream class whose @BeforeAll launches the game, and which resets it before and after each: all in
-- one game, so that each also finds out what the one before it didn't undo.
function patches.suite(tests: { [string]: () -> () }): { [string]: () -> () }
	local out = {}
	local left = 0
	local restore: (() -> ())?
	for name, test in tests do
		left += 1
		out[name] = function()
			left -= 1
			local ok, thrown = pcall(function()
				if restore == nil then
					restore = patches.launch()
					Vars.content:init()
				end
				patches.reset()
				test()
			end)
			local undone, why = pcall(patches.reset)
			if left == 0 and restore ~= nil then
				restore()
			end
			if not ok or not undone then
				error(if ok then why else thrown, 0)
			end
		end
	end
	return out
end

return patches
