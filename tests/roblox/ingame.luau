--!strict
-- Rodustry: original file (GPL-3.0).
-- A test of the whole client in a server's game. built has a building in the middle of the view: a block's, by its name, of a team.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local rounds = require("../../roblox/server/Rounds")
local serving = require("./serving")
local Vars = require("../../src/core/Vars") :: any

local function ingame(test: (shown: clients.Shown, built: (name: string, team: any) -> any) -> ()): () -> ()
	return function()
		local by = table.unpack(serving.play(rounds, function(served: serving.Served): any
			served.ana.link:send({ type = "connectConfirm" })
			local fired = { served.take() }
			for i = 1, 60 do
				fired[i + 1] = served.tick()
			end
			return { fired }
		end))
		clients.playing(false, function(shown: clients.Shown)
			shown.load()
			shown.frame(30)
			Vars.ui.join:connect("roblox", Vars.port)
			shown.frame(5)
			for i, fired in by do
				serving.fire(shown.player, fired)
				shown.frame(if i == 1 then 5 else 1)
			end
			assert.equal(Vars.state:isGame(), true)
			test(shown, function(name: string, team: any): any
				local position = Core.camera.position
				local tile = Vars.world:tileWorld(position.x, position.y)
				tile:setBlock(Vars.content:block(name), team, 0)
				return tile.build
			end)
		end)()
	end
end

return ingame
