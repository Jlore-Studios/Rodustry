--!strict
-- Rodustry: original file (GPL-3.0).
-- Whose turn a frame is (roblox/client/Turns): what a team counts waits for one frame, on a client alone.
local Core = require("../../src/core/arc/Core") :: any
local FarUnits = require("../../src/view/FarUnits") :: any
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

	["calm units have their update once for each picture, in the frame before it"] = function()
		local Turns = host.new().load("roblox/client/Turns")
		local update = FarUnits.update
		local out, said = "", ""
		function FarUnits.update(_: any, rests: boolean?, draws: boolean?)
			out ..= if rests == nil then "." elseif rests then "0" else "1"
			said ..= if draws == nil then "." elseif draws then "1" else "0"
		end
		-- What they do in some frames, of which those with a 1 draw the world. waits: for how long it may go undrawn (Slow, Behind).
		local function frames(pictures: string, delta: number, waits: number): string
			out, said = "", ""
			local ticks = 0
			Turns.next(true, 0, 1, 0)
			for i = 1, #pictures do
				Turns.updateUnits()
				local draws = pictures:sub(i, i) == "1"
				ticks = if draws then 0 else ticks + delta
				Turns.next(not draws, ticks, delta, waits)
			end
			return out
		end
		-- As Stage draws with frames of 4 ticks and Slow's steps, and a dialog over it with short ones.
		assert.equal(frames("1001001001", 4, 9):sub(5), "010010")
		-- And they are told which frame it is.
		assert.equal(said:sub(4), "1001001")
		assert.equal(frames("1000100010001", 4, 13):sub(6), "00100010")
		assert.equal(frames("1000000010000000100000001", 1, 8):sub(10), "0000001000000010")
		-- A frame longer than the wait.
		assert.equal(frames("1010101", 12, 9):sub(4), "1010")
		-- Every other frame draws: they go as the others do.
		assert.equal(frames("101010", 4, 0), "......")
		assert.equal(said, "......")
		-- The world is drawn in each, as while the player drags something: they don't go without for two pictures.
		local each = frames("1111111111", 4, 9):sub(3)
		assert.equal(each:find("00"), nil, each)
		-- A picture that comes too soon is made up for at once.
		assert.equal(frames("10011001", 4, 9):sub(5, 6), "01")
		FarUnits.update = update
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
