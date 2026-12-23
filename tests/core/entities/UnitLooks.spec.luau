--!strict
-- Rodustry: original file (GPL-3.0).
-- What only a client sees of units and players, held to Java: steps, treads, sounds and shakes, how legs break, wakes,
-- a builder's beams and plans, a player's name, chat and pings, and a group that draws what the camera shows or updates
-- at a rate of its own (tests/unitruns.luau, looks).
local assert = require("../../assert")
local keep = require("../../keep")
local unitruns = require("../../unitruns")
local PhysicsProcess = require("../../../src/core/async/PhysicsProcess")
local UnderwaterMoveComp = require("../../../src/core/entities/comp/UnderwaterMoveComp")
local Vars = require("../../../src/core/Vars")

return keep({ Vars }, {
	["steps, wakes, beams, names and groups look as Java's do"] = unitruns.looks,

	-- No unit of upstream's is made of this component, so it stands alone.
	["a unit under water is drawn there, and nothing hits it"] = function()
		local calls: { string } = {}
		local floor = {
			drawUnderwater = function(_self: any, run: () -> ())
				table.insert(calls, "under")
				run()
				table.insert(calls, "over")
			end,
		}
		Vars.renderer = { blocks = { floor = floor } }
		local unit: any = {}
		unit.type = {
			draw = function(_self: any, drawn: any)
				assert.truthy(drawn == unit)
				table.insert(calls, "unit")
			end,
		}
		UnderwaterMoveComp.draw(unit)
		assert.equal(calls, { "under", "unit", "over" })
		assert.equal(UnderwaterMoveComp.collisionLayer(unit), PhysicsProcess.layerUnderwater)
		assert.equal({ UnderwaterMoveComp.hittable(unit), UnderwaterMoveComp.targetable(unit, unit) }, { false, false })
	end,
})
