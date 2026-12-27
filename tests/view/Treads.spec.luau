--!strict
-- Rodustry: original file (GPL-3.0).
-- An insect whose legs its type's sheet shows (src/view/Treads), beside one that has upstream's update in every tick: its feet come down as often
-- and in the same places, and its own legs are where the other's are as soon as somebody asks for them.
local Api = require("../../src/api")
local Core: any = require("../../src/core/arc/Core")
local Footfall: any = require("../../src/core/entities/Footfall")
local LegsComp: any = require("../../src/core/entities/comp/LegsComp")
local Mathf: any = require("../../src/core/arc/math/Mathf")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Treads = require("../../src/view/Treads")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

local PLAIN = { "atrax" }

-- Both walk `ticks` ticks along a way that bends. at is called after each.
local function walk(name: string, ticks: number, at: (tick: number, short: any, full: any) -> ()): (number, number)
	local shorts, fulls = 0, 0
	keep({ Core, Vars, Footfall, Time }, {
		run = function()
			local server = Vars.netServer
			local game = Api.createWorld({ map = { width = 100, height = 100 }, mode = "sandbox", seed = 1 })
			local ok, why = pcall(function()
				local kind = Vars.content:unit(name)
				local short, full = kind:create(Team.sharded), kind:create(Team.sharded)
				for _, unit in { short, full } do
					unit:set(200, 200)
					unit:resetLegs()
					unit.totalLength = 0
				end
				Footfall.lands = function(unit: any)
					if unit == short then
						shorts += 1
					else
						fulls += 1
					end
				end
				Time.delta = 1
				-- As on a client: a server leaves the joints where they were.
				Vars.netServer = nil
				local x, y = 200, 200
				for tick = 1, ticks do
					local way = math.rad(20 + 40 * math.sin(tick / 90))
					local dx, dy = kind.speed * math.cos(way), kind.speed * math.sin(way)
					x += dx
					y += dy
					for _, unit in { short, full } do
						unit.x, unit.y, unit.deltaX, unit.deltaY = x, y, dx, dy
						unit.vel:set(dx, dy)
					end
					LegsComp.update(full)
					if not short.sheeted or not Treads.step(short) then
						LegsComp.update(short)
					end
					at(tick, short, full)
				end
			end)
			Vars.netServer = server
			game:close()
			if not ok then
				error(why, 0)
			end
		end,
	}).run()
	return shorts, fulls
end

local function far(a: any, b: any): number
	return Mathf.dst(a.x, a.y, b.x, b.y)
end

return {
	["its feet come down as often as upstream's, and it has walked as far"] = function()
		for _, name in PLAIN do
			local steps = 0
			local shorts, fulls = walk(name, 600, function(tick, short, full)
				if tick == 30 then
					Treads.sheeted(short)
				end
				steps += if short.asksLegs ~= nil then 1 else 0
				assert.near(short.totalLength, full.totalLength, 0.01, name)
				assert.near(short.baseRotation, full.baseRotation, 0.01, name)
			end)
			assert.equal(steps, 570, `{name} had the short step`)
			assert.truthy(fulls > 20, `{fulls} steps`)
			assert.equal(shorts, fulls, name)
		end
	end,

	["whoever asks for its own legs finds them where upstream has them"] = function()
		for _, name in PLAIN do
			for asked = 200, 260, 6 do
				walk(name, asked, function(tick, short, full)
					if tick == 30 then
						Treads.sheeted(short)
					elseif tick == asked then
						local long = short.type.legLength
						assert.truthy(short.asksLegs ~= nil, "it had the short step")
						short.asksLegs(short)
						assert.equal(short.asksLegs, nil)
						for i, leg in short.legs do
							local own = full.legs[i]
							local foot, joint = far(leg.base, own.base) / long, far(leg.joint, own.joint) / long
							assert.truthy(foot < 0.2, `{name}, tick {tick}: foot {i} is {foot} of a leg off`)
							assert.truthy(joint < 0.2, `{name}, tick {tick}: joint {i} is {joint} of a leg off`)
						end
					end
				end)
			end
		end
	end,

	["one whose steps do more, and any while it is off, keep upstream's update"] = function()
		local function never(name: string)
			walk(name, 60, function(_, short)
				Treads.sheeted(short)
				assert.equal(short.asksLegs, nil, name)
			end)
		end
		-- It hurts what it treads on.
		never("arkyid")
		Treads.on = false
		local ok, why = pcall(never, "atrax")
		Treads.on = true
		assert.truthy(ok, tostring(why))
		-- Switched off as it walks, its own legs are back at once.
		walk("atrax", 100, function(tick, short)
			if tick == 30 then
				Treads.sheeted(short)
			elseif tick == 60 then
				assert.truthy(short.asksLegs ~= nil)
				Treads.on = false
			elseif tick == 61 then
				assert.equal(short.asksLegs, nil)
				assert.equal(short.sheeted, nil)
				Treads.on = true
			end
		end)
	end,
}
