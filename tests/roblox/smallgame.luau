--!strict
-- Rodustry: original file (GPL-3.0).
-- A game for what looks at the interface alone, which a client begins without a server.
local Blocks = require("../../src/core/content/Blocks") :: any
local Events = require("../../src/core/arc/Events") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Gamemode = require("../../src/core/game/Gamemode") :: any
local Team = require("../../src/core/game/Team") :: any
local Tile = require("../../src/core/world/Tile") :: any
local Vars = require("../../src/core/Vars") :: any

local smallgame = {}

-- A game in a small world, which takes a tenth of the time that a map does.
function smallgame.play(it: any)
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

return smallgame
