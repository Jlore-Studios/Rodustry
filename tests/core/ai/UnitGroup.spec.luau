--!strict
-- Rodustry: original file (GPL-3.0).
-- UnitGroup (src/core/ai/UnitGroup.luau) against Java's: pathgroups.json has the places that groups of 1 to 130 units
-- take about a destination, to the bit.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")
local ControlPathfinder = require("../../../src/core/ai/ControlPathfinder")
local Num = require("../../../src/core/java/Num")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local Team = require("../../../src/core/game/Team")
local UnitGroup = require("../../../src/core/ai/UnitGroup")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/pathgroups.json"))

local function float(bits: number): number
	return Num.intBitsToFloat(Num.int32(bits))
end

local function same(got: { number }, want: { number }, at: string)
	assert.equal(#got, #want, at)
	for i, value in want do
		if got[i] ~= float(value) then
			error(`{at}: {i - 1} is {got[i]}, not {float(value)}`, 2)
		end
	end
end

return pathworlds.tests({
	["the places match Java's, and those behind a wall are pulled in"] = function()
		pathworlds.load(vectors)
		Vars.pathfinder = Pathfinder.new()
		pathworlds.loaded()
		for g, want in vectors.groups do
			local group = UnitGroup.new()
			local commands = {}
			for i, u in want.units do
				commands[i] = {}
				group.units:add({
					x = float(u[2]),
					y = float(u[3]),
					hitSize = float(u[4]),
					team = Team.sharded,
					type = { pathCost = ControlPathfinder.costTypes:get(u[5]) },
					command = function(): any
						return commands[i]
					end,
				})
			end
			assert.equal(group.valid, false)
			local dest = Vec2.new(float(want.dest[1]), float(want.dest[2]))
			group:calculateFormation(dest, want.layer)
			assert.equal(group.valid, true)
			assert.equal(group.collisionLayer, want.layer)
			for i, index in want.index do
				assert.equal(commands[i].groupIndex, index)
			end
			same(group.originalPositions :: { number }, want.original, `group {g}, original`)
			same(group.positions :: { number }, want.positions, `group {g}`)
			local other = Vec2.new(float(want.other[1]), float(want.other[2]))
			for i = 0, #want.units - 1 do
				group:updateRaycast(i, other)
			end
			same(group.positions :: { number }, want.again, `group {g}, a new destination`)
		end
	end,
})
