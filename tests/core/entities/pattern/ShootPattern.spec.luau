--!strict
-- Rodustry: original file (GPL-3.0).
-- The shoot patterns (src/core/entities/pattern/): each pattern's handler calls - offsets, rotations and delays -
-- copy, and flip. The values below are upstream's formulas worked out by hand for these inputs; the patterns off
-- the content dump are held by tests/ContentParity.spec, through UnitType.init's mirror flips.

local assert = require("../../../assert")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local ShootAlternate = require("../../../../src/core/entities/pattern/ShootAlternate")
local ShootBarrel = require("../../../../src/core/entities/pattern/ShootBarrel")
local ShootHelix = require("../../../../src/core/entities/pattern/ShootHelix")
local ShootMulti = require("../../../../src/core/entities/pattern/ShootMulti")
local ShootPattern = require("../../../../src/core/entities/pattern/ShootPattern")
local ShootSine = require("../../../../src/core/entities/pattern/ShootSine")
local ShootSpread = require("../../../../src/core/entities/pattern/ShootSpread")
local ShootSummon = require("../../../../src/core/entities/pattern/ShootSummon")

local f32 = Num.f32

-- Runs a pattern and records what the handler is told: { x, y, rotation, delayTicks, hasMover } per bullet.
local function run(pattern: any, totalShots: number): { any }
	local out = {}
	pattern:shoot(
		totalShots,
		function(x: number, y: number, rotation: number, delayTicks: number, mover: ((any) -> ())?)
			table.insert(out, { x, y, rotation, delayTicks, mover ~= nil })
		end,
		nil
	)
	return out
end

return {
	["the plain pattern fires its shots on schedule, centered"] = function()
		local p = ShootPattern.new()
		assert.equal(p.shots, 1)
		assert.equal(run(p, 0), { { 0, 0, 0, 0, false } })

		p.shots = 3
		p.firstShotDelay = 2
		p.shotDelay = 5
		assert.equal(run(p, 7), {
			{ 0, 0, 0, 2, false },
			{ 0, 0, 0, 7, false },
			{ 0, 0, 0, 12, false },
		})
	end,

	["alternate cycles its barrels and counts them"] = function()
		local p = ShootAlternate.new(4)
		assert.equal(p.spread, 4)
		assert.equal(p.barrels, 2)
		p.shots = 3
		local barrels = 0
		local out = {}
		p:shoot(0, function(x: number, y: number, rotation: number, delayTicks: number)
			table.insert(out, { x, y, rotation, delayTicks })
		end, function()
			barrels += 1
		end)
		-- indices 0, 1, 0 less half of (barrels - 1): -0.5, 0.5, -0.5, at spread 4 against -sign(false) = 1.
		assert.equal(out, {
			{ -2, 0, 0, 0 },
			{ 2, 0, 0, 0 },
			{ -2, 0, 0, 0 },
		})
		assert.equal(barrels, 3)

		p:flip()
		assert.equal(p.mirror, true)
		assert.equal(run(p, 0)[1][1], 2)
	end,

	["barrel reads its barrels flat and flips a clone"] = function()
		local p = ShootBarrel.new()
		assert.equal(p.barrels, { 0, 0, 0 })
		p.barrels = { 1, 2, 30, -4, 5, -60 }
		p.shots = 3
		assert.equal(run(p, 1), {
			{ -4, 5, -60, 0, false },
			{ 1, 2, 30, 0, false },
			{ -4, 5, -60, 0, false },
		})

		local before = p.barrels
		p:flip()
		assert.truthy(p.barrels ~= before, "flip clones the barrels")
		assert.equal(p.barrels, { -1, 2, -30, 4, 5, 60 })
		assert.equal(before, { 1, 2, 30, -4, 5, -60 })
	end,

	["spread centers its cone, and circle wraps it"] = function()
		local p = ShootSpread.new(3, 10)
		assert.equal(run(p, 0), {
			{ 0, 0, -10, 0, false },
			{ 0, 0, 0, 0, false },
			{ 0, 0, 10, 0, false },
		})

		local c = ShootSpread.circle(4)
		assert.equal(c.shots, 4)
		assert.equal(c.spread, 90)
	end,

	["sine offsets by the shot's running index"] = function()
		local p = ShootSine.new(4, 20)
		p.shots = 2
		local out = run(p, 3)
		assert.equal(out[1][3], Mathf.sin(3, 4, 20))
		assert.equal(out[2][3], Mathf.sin(4, 4, 20))
	end,

	["helix fires both signs with a mover each"] = function()
		local p = ShootHelix.new()
		assert.equal(p.scl, 2)
		assert.equal(p.mag, f32(1.5))
		local out = run(p, 0)
		assert.equal(#out, 2)
		assert.equal(out[1][5], true)
		assert.equal(out[2][5], true)
	end,

	["multi composes its patterns and deep-copies on flip"] = function()
		local source = ShootSpread.new(2, 10)
		local dest = ShootPattern.new()
		dest.shots = 2
		dest.shotDelay = 3
		local p = ShootMulti.new(source, { dest })
		assert.equal(run(p, 0), {
			{ 0, 0, -5, 0, false },
			{ 0, 0, -5, 3, false },
			{ 0, 0, 5, 0, false },
			{ 0, 0, 5, 3, false },
		})

		p:flip()
		assert.truthy(p.source ~= source and p.dest[1] ~= dest, "flip deep-copies")
	end,

	["summon scatters around its point within its radius"] = function()
		local p = ShootSummon.new(10, 20, 5, 30)
		local out = run(p, 0)
		assert.equal(#out, 1)
		assert.truthy(math.abs(out[1][1] - 10) <= 5 and math.abs(out[1][2] - 20) <= 5, "inside the radius")
		assert.truthy(math.abs(out[1][3]) <= 30, "inside the spread")
	end,

	["copy is a shallow clone under the same class"] = function()
		local p = ShootAlternate.new(7)
		p.shots = 5
		local c = p:copy()
		assert.truthy(c ~= p)
		assert.truthy(ShootAlternate.instanceOf(c))
		assert.equal(c.spread, 7)
		assert.equal(c.shots, 5)
		c.shots = 1
		assert.equal(p.shots, 5)
	end,
}
