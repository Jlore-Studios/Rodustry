--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of Rodustry's modes: each test in a world of its own, with a Logic of its own, on the base game's content.
-- Everything it set or left listening goes with it.
local Core = require("../src/core/arc/Core") :: any
local Events = require("../src/core/arc/Events")
local Groups = require("../src/core/gen/Groups") :: any
local keep = require("./keep")
local latest = require("./latest")
local Logic = require("../src/core/core/Logic")
local Mathf = require("../src/core/arc/math/Mathf")
local MockSettings = require("../src/core/arc/mock/MockSettings")
local Team = require("../src/core/game/Team")
local Time = require("../src/core/arc/util/Time") :: any
local Vars = require("../src/core/Vars") :: any

local modegames = {}

local content: any = nil

function modegames.games(tests: { [string]: (logic: Logic.Logic) -> () }): { [string]: () -> () }
	local out: { [string]: () -> () } = {}
	for name, test in tests do
		out[name] = function()
			if not latest(content) then
				Vars.init()
				Vars.content:createBaseContent()
				Vars.content:init()
				content = Vars.content
			end
			Vars.content = content
			Vars.headless = true
			Core.settings = MockSettings.new()
			Core.app = nil
			Time.setDeltaProvider(function()
				return 1
			end)
			Mathf.rand:setSeed(1)
			local ok, err = true, nil :: any
			local drop = Events.collect(function()
				ok, err = pcall(function()
					Vars.initWorld()
					test(Logic.new())
				end)
			end)
			Groups.clear()
			Time.clear()
			drop()
			if not ok then
				error(err, 0)
			end
		end
	end
	return keep({ Vars, Core }, out)
end

-- A player with what a mode uses of one (PlayerComp). cleared counts the units taken from it.
function modegames.player(name: string): any
	local player = { name = name, team = Team.derelict, cleared = 0 }
	function player.uuid(_self: any): string
		return `{name}'s id`
	end
	function player.setTeam(self: any, team: any)
		self.team = team
	end
	function player.clearUnit(self: any)
		self.cleared += 1
	end
	return player
end

-- What fires of an event class from here on, in order.
function modegames.heard(class: any): { any }
	local events = {}
	Events.on(class, function(e: any)
		table.insert(events, e)
	end)
	return events
end

return modegames
