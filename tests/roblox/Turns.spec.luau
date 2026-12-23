--!strict
-- Rodustry: original file (GPL-3.0).
-- Whose turn a frame is (roblox/client/Turns): what a team counts waits for one frame, on a client alone.
local Core = require("../../src/core/arc/Core") :: any
local Vars = require("../../src/core/Vars") :: any
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")

return keep({ Core, Vars }, {
	["the teams' statistics wait while the world is drawn, for a frame at most, and only in a server's game"] = function()
		local Turns = host.new().load("roblox/client/Turns")
		local seconds, client = 1 / 60, true
		Core.graphics = {
			getDeltaTime = function(): number
				return seconds
			end,
		}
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
		-- With few frames a second none does.
		seconds = 1 / 10
		assert.equal(frames(teams, "1111"), "1010")
		seconds = 1 / 7
		assert.equal(frames(teams, "1111"), "1111")
		seconds, client = 1 / 60, false
		assert.equal(frames(teams, "1111"), "1111")
	end,
})
