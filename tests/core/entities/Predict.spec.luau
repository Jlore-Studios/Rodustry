--!strict
-- Rodustry: original file (GPL-3.0).
-- Predict (src/core/entities/Predict.luau), against Java's results to the bit (bullets-predict.json): every overload,
-- with targets that stand still, that sit on the source and that move as fast as the bullet.

local assert = require("../../assert")
local keep = require("../../keep")
local bullets = require("../../bullets")
local Predict = require("../../../src/core/entities/Predict")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

return keep({}, {
	["intercept is Java's, however it is called"] = bullets.headless(function()
		local dagger = Vars.content:unit("dagger")
		for i, row in bullets.vectors("predict") do
			bullets.emptyWorld(3, 3)
			local at = {}
			for n = 1, 12 do
				at[n] = bullets.float(row[n])
			end
			local delta, sx, sy, tx, ty, vx, vy, v, ox, oy, sdx, sdy = table.unpack(at)
			Time.delta = delta
			local src = bullets.addUnit(dagger, Team.sharded, sx, sy, 0, 8, 100)
			local dst = bullets.addUnit(dagger, Team.crux, tx, ty, 0, 8, 100)
			src.deltaX, src.deltaY = sdx, sdy
			dst.deltaX, dst.deltaY = vx, vy
			local bullet = { speed = v, keepVelocity = row[13] == 1 }
			for n, run in
				{
					function()
						return Predict.intercept(sx, sy, tx, ty, vx, vy, v)
					end,
					function()
						return Predict.intercept(src, dst, v)
					end,
					function()
						return Predict.intercept(src, dst, bullet)
					end,
					function()
						return Predict.intercept(src, dst, ox, oy, v)
					end,
					function()
						return Predict.intercept(src, dst, ox, oy, false, v)
					end,
					function()
						return Predict.intercept(Vec2.new(sx, sy), Vec2.new(tx, ty), v)
					end,
					function()
						return Predict.interceptHitbox(src, dst, v)
					end,
				}
			do
				local found = run()
				local expected = { row[12 + 2 * n], row[13 + 2 * n] }
				assert.equal({ bullets.bits(found.x), bullets.bits(found.y) }, expected, `row {i}, form {n}`)
			end
		end
	end),
})
