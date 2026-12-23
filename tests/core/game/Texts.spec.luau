--!strict
-- Rodustry: original file (GPL-3.0).
-- The texts Gamemode, Difficulty and Team (src/core/game/) take from the bundle, against Java
-- (data/upstream/vectors/game-objectives.json, by tools/extract/VectorsGame.java).
local assert = require("../../assert")
local gameobjects = require("../../gameobjects")
local Core = require("../../../src/core/arc/Core")
local Difficulty = require("../../../src/core/game/Difficulty") :: any
local Gamemode = require("../../../src/core/game/Gamemode") :: any
local Team = require("../../../src/core/game/Team")

local vectors = gameobjects.load("objectives")

local function withBundle(fn: () -> ())
	local bundle = Core.bundle
	Core.bundle = gameobjects.bundle()
	local ok, err = pcall(fn)
	Core.bundle = bundle
	if not ok then
		error(err, 0)
	end
end

return {
	["modes and difficulties are described as Java's are"] = function()
		withBundle(function()
			assert.equal(#vectors.modes, #Gamemode.all)
			for _, want in vectors.modes do
				local mode = Gamemode[want[1]]
				assert.equal({ mode:description(), mode:toString() }, { want[2], want[3] }, want[1])
			end
			assert.equal(#vectors.difficulties, #Difficulty.all)
			for _, want in vectors.difficulties do
				local difficulty = Difficulty[want[1]]
				assert.equal({ difficulty:info(), difficulty:localized() }, { want[2], want[3] }, want[1])
			end
		end)
	end,

	["a team shows by its name, in its color"] = function()
		withBundle(function()
			for i, want in vectors.teams do
				local team = Team.all[i]
				assert.equal({ team:localized(), team:coloredName() }, want, team.name)
			end
		end)
	end,
}
