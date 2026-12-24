--!strict
-- Rodustry: original file (GPL-3.0).
-- How far a unit's sprites reach (src/view/Reach): every unit of the content, drawn in many poses, stays within the box that
-- says whether it can be seen.
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Rand = require("../../src/core/arc/math/Rand")
local Reach = require("../../src/view/Reach")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

local POSES = 60

-- A unit as it may be while it walks, flies, falls back from its shots, sinks.
local function pose(unit: any, rand: any)
	local kind = unit.type
	unit.rotation = rand:random(360)
	Time.time = rand:random(10000)
	if kind.flying or kind.canBoost then
		unit.elevation = rand:random(1)
	end
	if unit.baseRotation ~= nil then
		unit.baseRotation = rand:random(360)
	end
	if unit.walkTime ~= nil then
		unit.walkTime = rand:random(500)
	end
	unit.drownTime = if rand:chance(0.2) then rand:random(1) else 0
	unit.hitTime, unit.healTime = rand:random(1), rand:random(1)
	for _, mount in unit.mounts do
		mount.recoil, mount.heat, mount.warmup = rand:random(1), rand:random(1), rand:random(1)
		mount.rotation = rand:random(360)
	end
	if unit.legs ~= nil then
		-- Where its feet are is its walk's.
		unit.deltaX, unit.deltaY = rand:range(4), rand:range(4)
		unit.x += unit.deltaX
		unit.y += unit.deltaY
		unit:update()
	end
end

return keep({ Core, Vars, DrawList, Draw }, {
	["what a unit draws is within its reach, for every unit of the content"] = function()
		local busy = busyworld.new(0, 900, 400)
		local time = Time.time
		local list: any = busy.list
		local bounded = {}
		local ok, why = pcall(function()
			busyworld.look(360, 280, 1)
			-- As the game has it.
			Draw.sclField = 1 / 4
			local rand: any = Rand.new(11)
			Draw.reset()
			for _, kind in Vars.content:units() do
				if kind.internal or Reach.of(kind) == nil then
					continue
				end
				local unit = kind:spawn(Team.sharded, 360, 280)
				local most, far = 0, 0
				for _ = 1, POSES do
					pose(unit, rand)
					local left, bottom, right, top = Reach.box(unit)
					if left == nil then
						continue
					end
					list:begin()
					unit:draw()
					list:finish()
					for i = 0, list.count - 1 do
						for n = 0, 3 do
							local x, y = list:corner(i, n)
							if x < left or x > right or y < bottom or y > top then
								error(
									`{kind.name}: a sprite of {tostring(list:source(i) and list:source(i).name)} at {x - unit.x}, {y - unit.y} is outside {left - unit.x}, {bottom - unit.y}, {right - unit.x}, {top - unit.y}`
								)
							end
							most = math.max(most, math.abs(x - unit.x), math.abs(y - unit.y))
						end
					end
					far = right - unit.x
				end
				assert.truthy(most > 2, `{kind.name} drew nothing`)
				bounded[kind.name] = { most, far }
				unit:remove()
			end
		end)
		Time.time = time
		busy.close()
		if not ok then
			error(why, 0)
		end
		for _, name in { "dagger", "mace", "fortress", "nova", "atrax", "flare" } do
			assert.truthy(bounded[name] ~= nil, `{name} has a reach`)
			assert.truthy(
				bounded[name][2] < bounded[name][1] * 2 + 16,
				`{name} reaches {bounded[name][1]}, not {bounded[name][2]}`
			)
		end
	end,

	["a unit is drawn until nothing of it can be in view, and one that does more is always"] = function()
		local busy = busyworld.new(0, 900, 400)
		local ok, why = pcall(function()
			-- 450 by 200 units.
			busyworld.look(360, 280, 2)
			Draw.sclField = 1 / 4
			local dagger = Vars.content:unit("dagger"):spawn(Team.sharded, 360, 280)
			local reach = Reach.of(dagger.type) :: number
			local function at(x: number, y: number): boolean
				dagger.x, dagger.y = x, y
				local n = busy.list.owned
				local seen = busy.list:own(dagger)
				busy.list:own(nil)
				assert.equal(busy.list.owned - n, if seen then 1 else 0)
				return seen
			end
			local edge = 360 + 225
			-- Without a client to ask, all are.
			assert.equal(at(9000, 280), true)
			DrawList.sees = Reach.sees
			assert.equal({ at(360, 280), at(edge + reach - 1, 280), at(edge + reach + 1, 280) }, { true, true, false })
			assert.equal({ at(360, 280 - 100 - reach + 1), at(360, 280 - 100 - reach - 1) }, { true, false })
			-- What is drawn beside the view for the next frame counts.
			Core.camera.margin = 10
			assert.equal({ at(edge + reach + 9, 280), at(edge + reach + 11, 280) }, { true, false })
			Core.camera.margin = 0
			for field, value in { shieldAlpha = 1, itemTime = 1, dead = true, lastActive = {} } :: { [string]: any } do
				local was = dagger[field]
				dagger[field] = value
				assert.equal(at(9000, 280), true, field)
				dagger[field] = was
			end
			-- A status that draws nothing, as all of the game's, doesn't have it seen: rain makes every unit wet. One that does, has.
			local wet = Vars.content:statusEffect("wet")
			dagger:apply(wet, 100)
			assert.equal(dagger.statuses.size, 1)
			assert.equal(at(9000, 280), false)
			wet.draw = function() end
			local drawn = at(9000, 280)
			wet.draw = nil
			assert.equal(drawn, true)
			assert.equal(busy.list:own({ x = 9000, y = 0 }), true)
		end)
		busy.close()
		if not ok then
			error(why, 0)
		end
	end,

	["in the dark a unit out of view gives the light that it gives as it draws itself"] = function()
		local busy = busyworld.new(0, 900, 400)
		local rules, lights = Vars.state.rules, Vars.renderer.lights
		local time = Time.time
		local ok, why = pcall(function()
			busyworld.look(360, 280, 2)
			Draw.sclField = 1 / 4
			rules.lighting = true
			local given: { any } = {}
			function lights.add(_self: any, x: any, y: any, radius: any, color: any, opacity: any)
				table.insert(given, { x, y, radius, color:rgba8888(), opacity })
			end
			local rand: any = Rand.new(3)
			local out, swayed = 0, 0
			for _, kind in Vars.content:units() do
				if kind.internal then
					continue
				end
				local unit = kind:spawn(Team.sharded, 1400, 280)
				for _ = 1, 10 do
					pose(unit, rand)
					local x, y = unit.x, unit.y
					table.clear(given)
					if Reach.sees(unit) then
						assert.equal(given, {}, "one that is drawn gives its own")
						continue
					end
					local kept = table.clone(given)
					assert.equal({ unit.x, unit.y }, { x, y }, kind.name)
					table.clear(given)
					busy.list:begin()
					unit:draw()
					busy.list:finish()
					assert.equal(kept, given, kind.name)
					out += #kept
					swayed += if #kept > 0 and kept[1][1] ~= x then 1 else 0
				end
				unit:remove()
			end
			assert.truthy(out > 100, `{out} lights`)
			assert.truthy(swayed > 10, `{swayed} of a mech that sways`)
			-- What the player doesn't see gives none.
			local dagger = Vars.content:unit("dagger"):spawn(Team.crux, 1400, 280)
			for _, fog in { false, true } do
				table.clear(given)
				function dagger.inFogTo(): boolean
					return fog
				end
				assert.equal(Reach.sees(dagger), false)
				assert.equal(#given, if fog then 0 else 1)
			end
			rules.lighting = false
			table.clear(given)
			assert.equal(Reach.sees(dagger), false)
			assert.equal(given, {})
		end)
		lights.add, rules.lighting, Time.time = nil, false, time
		busy.close()
		if not ok then
			error(why, 0)
		end
	end,
})
