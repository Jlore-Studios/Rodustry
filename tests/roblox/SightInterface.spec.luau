--!strict
-- Rodustry: original file (GPL-3.0).
-- A few screens of the interface as tools/sight/interface looks at them all: what the client's objects show, beside upstream's own scene as its
-- sprite batch draws it. With images that are made up, for the packed ones are only there where upstream's packer has run.
local assert = require("../assert")
local behind = require("../../tools/sight/behind")
local Blocks = require("../../src/core/content/Blocks") :: any
local Core = require("../../src/core/arc/Core") :: any
local Events = require("../../src/core/arc/Events") :: any
local EventType = require("../../src/core/game/EventType") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Gamemode = require("../../src/core/game/Gamemode") :: any
local items = require("../../tools/sight/items")
local keep = require("../keep")
local Team = require("../../src/core/game/Team") :: any
local Tile = require("../../src/core/world/Tile") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any
local Window = require("../../tools/sight/window")

-- A few pixels at the edge of what is turned, or in a row that a scissor halves, are off, by however much. Nothing that a player sees.
local FEW = 6000

-- A game in a small world, which takes a tenth of the time that a map does.
local function play(it: any)
	Vars.ui:loadAnd(function()
		Vars.logic:reset()
		Vars.world:loadGenerator(40, 40, function(tiles: any)
			for x = 0, 39 do
				for y = 0, 39 do
					tiles:set(x, y, Tile.new(x, y, Vars.content:block("stone"), Blocks.air, Blocks.air))
				end
			end
			tiles:get(20, 20):setBlock(Vars.content:block("core-shard"), Team.sharded, 0)
		end)
		Gamemode.sandbox.applyRules(Vars.state.rules)
		Vars.logic:play()
		Events.fire(EventType.Trigger.newGame)
	end)
	for _ = 1, 60 do
		it.settle()
		if Vars.state:isGame() and not Vars.player:dead() then
			return
		end
	end
	error("the player isn't in the world")
end

local function check(name: string, look: Window.Look)
	local seen = {}
	for _, patch in look.patches do
		if patch.pixels * patch.worst > FEW then
			table.insert(seen, patch)
		end
	end
	assert.truthy(#seen == 0, `{name}: {#seen} patches\n{items.text(seen, 3)}`)
	assert.truthy(#look.shown > 40 and #look.wanted > 40, `{name}: {#look.shown} shown, {#look.wanted} wanted`)
	-- And each letter of a label that has several is within a pixel of one of upstream's, by where it is before the painter has it on a whole one.
	for _, letter in look.shown do
		local exact = letter.exact
		if exact ~= nil then
			local near = math.huge
			for _, one in look.wanted do
				if one.pixels == letter.pixels and math.abs(one.y - letter.y) <= 1 then
					near = math.min(near, math.abs(one.x - exact))
				end
			end
			assert.truthy(near <= 1.01, `{name}: {letter.name} is {near} pixels off`)
		end
	end
end

return keep({ Core, Vars, Time, FileSystem }, {
	["the interface is as upstream's sprite batch draws it, as it opens, stands and changes"] = Window.playing(
		{ width = 620, height = 680, edges = { 0, 0, 0, 0 }, fingers = false },
		function(it, looks)
			local function screen(name: string, open: () -> ())
				open()
				it.shown.frame(3)
				check(`{name}, halfway`, looks.now())
				it.shown.frame(30)
				check(name, looks.now())
			end
			play(it)
			check("the game", looks.now())
			behind.stir(1)
			it.shown.frame(30)
			check("the game, changed", looks.now())
			screen("a toast", function()
				Vars.ui.hudfrag:showToast("Something was found")
			end)
			screen("a color", function()
				Vars.ui.picker:showColor(Core.scene.root.color:cpy():set(0.8, 0.3, 0.2, 0.7), true, function() end)
			end)
			Vars.ui.picker:hide()
			screen("the settings", function()
				Vars.ui.settings:show()
			end)
			behind.stir(2)
			it.shown.frame(30)
			check("the settings, as the game goes on", looks.now())
		end,
		{ real = false }
	),
})
