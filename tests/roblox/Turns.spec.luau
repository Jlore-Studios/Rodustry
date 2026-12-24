--!strict
-- Rodustry: original file (GPL-3.0).
-- Whose turn a frame is (roblox/client/Turns): what a team counts waits for one frame, on a client alone.
local Core = require("../../src/core/arc/Core") :: any
local Shots = require("../../src/view/Shots") :: any
local Turrets = require("../../src/view/Turrets") :: any
local Vars = require("../../src/core/Vars") :: any
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")

return keep({ Core, Vars }, {
	["the teams' statistics wait while the world is drawn, for a frame at most, and only in a server's game"] = function()
		local Turns = host.new().load("roblox/client/Turns")
		local client = true
		Vars.net = {
			client = function(): boolean
				return client
			end,
		}
		local function newTeams(): any
			return {
				runs = 0,
				updateTeamStats = function(self: any)
					self.runs += 1
				end,
			}
		end
		-- In which of some frames they ran: where the world was drawn as draws says.
		local function frames(teams: any, draws: string): string
			local out = ""
			for i = 1, #draws do
				Turns.draws = draws:sub(i, i) == "1"
				local before = teams.runs
				Turns.updateTeamStats(teams)
				out ..= tostring(teams.runs - before)
			end
			return out
		end
		local teams = newTeams()
		-- The first of a world don't wait.
		assert.equal(frames(teams, "101010"), "110101")
		assert.equal(frames(teams, "0000"), "1111")
		assert.equal(frames(teams, "111111"), "010101")
		assert.equal(frames(newTeams(), "1111"), "1010")
		client = false
		assert.equal(frames(teams, "1111"), "1111")
	end,

	["bullets, effects and turrets have their update in the frames that draw the world"] = function()
		local Turns = host.new().load("roblox/client/Turns")
		local waited: { [string]: { boolean } } = {}
		local before = {}
		for name, module in { updateBullets = Shots, updateEffects = Shots, updateAll = Shots, update = Turrets } do
			waited[name], before[name] = {}, (module :: any)[name];
			(module :: any)[name] = function(waits: boolean)
				table.insert(waited[name], waits)
			end
		end
		for _, draws in { true, false } do
			Turns.draws = draws
			Turns.updateBullets()
			Turns.updateEffects()
			Turns.updateAll()
			Turns.updateBuildings()
		end
		Shots.updateBullets, Shots.updateEffects, Shots.updateAll =
			before.updateBullets, before.updateEffects, before.updateAll
		Turrets.update = before.update
		for _, name in { "updateBullets", "updateEffects", "updateAll", "update" } do
			assert.equal(waited[name], { false, true }, name)
		end
	end,
})
