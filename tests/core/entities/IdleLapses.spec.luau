--!strict
-- Rodustry: original file (GPL-3.0).
-- Boosts that lapse and come back, as an overdrive dome's do in every second: a building that rests isn't asked again as long as none is
-- greater than the one it was asked at (Idle.luau's owns, paces and lasts), and what it charges is summed in one go (Idle.charge). The
-- world is what it is when nothing rests.
local Api = require("../../../src/api")
local Idle: any = require("../../../src/core/entities/Idle")
local Num = require("../../../src/core/java/Num")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")
local Mathf = require("../../../src/core/arc/math/Mathf")

local f32 = Num.f32

local ROWS = {
	["mend-projector"] = 6,
	mender = 12,
	["force-projector"] = 18,
	["silicon-smelter"] = 26,
	["mechanical-drill"] = 32,
	illuminator = 36,
	lancer = 40,
	["water-extractor"] = 46,
}
-- How long after the last boost the next one comes, less how long it lasts: before it is over, in its last tick, and after it.
local GAPS = { -7, -1, 0, 1, 2, 9 }

-- `within` has them boosted in the middle of a pass, by the first building in it, as a dome does, and not between two.
local function play(
	resting: boolean,
	within: boolean,
	length: (tick: number) -> number
): ({ string }, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 90, y = 8, team = "sharded" } }
	local ground: { any } = {}
	for i in GAPS do
		local x = i * 12
		for name, y in ROWS do
			table.insert(blocks, { block = name, x = x, y = y, team = "sharded" })
		end
		-- a battery that all of them drain, so that it shows in which tick each took more
		table.insert(blocks, { block = "battery-large", x = x + 5, y = 20, team = "sharded" })
		table.insert(blocks, { block = "surge-tower", x = x + 5, y = 28, team = "sharded" })
		table.insert(ground, { x = x, y = 32, x2 = x + 1, y2 = 33, floor = "stone", overlay = "ore-copper" })
	end
	local world = Api.createWorld({
		map = { width = 100, height = 60, blocks = blocks, ground = ground } :: any,
		mode = "survival",
		seed = 5,
	})
	local lines, asked = {}, {}
	local ok, err = pcall(function()
		local all = {}
		for i in GAPS do
			local battery = Vars.world:build(i * 12 + 5, 20)
			battery.power.status = 1
			for name, y in ROWS do
				local build = Vars.world:build(i * 12, y)
				assert.equal(build.block.name, name)
				if build.power ~= nil then
					build.power.links:add(battery:pos())
					battery.power.links:add(build:pos())
					battery.power.graph:addGraph(build.power.graph)
				end
				if build.idleFor ~= nil then
					local idleFor = build.idleFor
					build.idleFor = function(self: any, updated: boolean?): (number, number?)
						asked[name] = (asked[name] or 0) + 1
						return idleFor(self, updated)
					end
				end
				table.insert(all, { build = build, gap = GAPS[i], name = `{name} {i}`, due = 40 })
			end
			table.insert(all, { build = battery, gap = math.huge, name = `battery {i}`, due = math.huge })
			local phase, smelter = Vars.content:item("phase-fabric"), Vars.world:build(i * 12, ROWS["silicon-smelter"])
			Vars.world:build(i * 12, ROWS["mend-projector"]).items:add(phase, 5)
			smelter.items:add(Vars.content:item("coal"), 20)
			smelter.items:add(Vars.content:item("sand"), 30)
		end
		local now = 0
		local tick = 0
		local function boost()
			for _, one in all do
				if now >= one.due and tick < 560 then
					-- the third of four is less, the fourth is more
					local round = tick // 97 % 4
					one.build:applyBoost(if round == 2 then 1.5 elseif round == 3 then 3 else 2.5, 21)
					one.due = now + 21 + one.gap
				end
			end
		end
		if within then
			local core = Vars.world:build(90, 8)
			local update = core.updateTile
			core.updateTile = function(self: any)
				update(self)
				boost()
			end
		end
		while tick < 700 do
			tick += 1
			if not within then
				boost()
			end
			local ticks = length(tick)
			world:step(ticks, ticks)
			now += ticks
			local line = {}
			for _, one in all do
				local build = one.build
				table.insert(line, `{one.name}: {if build.power ~= nil then build.power.status else "-"}`)
				-- each of them after another number of ticks, so that some owe one and some many
				if tick % 41 == #line % 41 or tick == 700 then
					Idle.settled(build)
					table.insert(
						line,
						`{build.charge} {build.heat} {build.progressField} {build.warmupField} {build.radscl} `
							.. `{build.timeScale} {build.timeScaleDuration} {build.smoothTime} {build.pumpTime}`
					)
				end
			end
			if tick % 20 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	world:close()
	assert.truthy(ok, err)
	return lines, asked
end

local function same(most: number, within: boolean, length: (tick: number) -> number)
	local plain = play(false, within, length)
	local rested, asked = play(true, within, length)
	for tick, line in plain do
		assert.equal(rested[tick], line, `after {tick} updates`)
	end
	-- Each lapse and each return had it asked once more, which made 85 and 110.
	local menders = asked["mend-projector"] / #GAPS
	assert.truthy(menders < most, `each mend projector was asked {menders} times`)
end

return keep({ Idle, Time, Vars }, {
	["a boost that lapses and comes back leaves the world as it would be"] = function()
		same(65, false, function(): number
			return 1
		end)
	end,

	["and so it does where ticks are longer now and then"] = function()
		same(80, false, function(tick: number): number
			return if tick % 3 == 0 then 2 else 1
		end)
	end,

	["and so it does where they are boosted in the middle of a pass"] = function()
		same(65, true, function(): number
			return 1
		end)
	end,

	["a sum of many steps at once is what they come to one by one"] = function()
		local seed = 7
		local function random(): number
			seed = seed * 48271 % 2147483647
			return seed / 2147483647
		end
		for i = 1, 4000 do
			-- few bits, so that half a step comes up, and many; from nothing, and from far above
			local held = if i % 5 == 0
				then 0
				elseif i % 7 == 0 then f32(math.floor(random() * 2 ^ 24) * 2 ^ math.floor(random() * 27 - 24))
				else f32(random() * 10 ^ math.floor(random() * 10 - 4))
			local step = if i % 3 == 0
				then f32(math.ceil(random() * 64) / 2 ^ math.floor(random() * 27))
				else f32(random() * 10 ^ math.floor(random() * 9 - 6))
			local count, want = math.floor(random() * 300), held
			for _ = 1, count do
				want = f32(want + step)
			end
			assert.equal(Idle.added(held, step, count), want, `{count} times {step} on {held}`)
		end
	end,

	["a projector charges as each update would have it"] = function()
		for case = 1, 6 do
			-- ticks as long as each other, or not; from cold, from almost warm, and cooling down
			local idle = Idle.new()
			for pass = 1, 400 do
				local delta = if case % 2 == 0 and pass % 7 == 0 then 2 else 1
				if idle.deltas[(pass - 1) % Idle.KEPT + 1] ~= delta then
					idle.turned = pass
				end
				idle.pass, idle.deltas[pass % Idle.KEPT + 1] = pass, delta
			end
			local start, to = ({ 0, 0, f32(0.99), f32(0.99), 1, 1 })[case], if case > 4 then 0 else 1
			for _, first in { 0, 9, 350 } do
				local heat, charge = start, f32(3.7)
				for pass = first + 1, 400 do
					local delta = idle.deltas[pass % Idle.KEPT + 1]
					heat = Mathf.lerp(heat, to, Mathf.clamp(f32(f32(0.08) * delta)))
					charge = f32(charge + f32(heat * f32(delta * 1.5)))
				end
				local gotHeat, gotCharge = Idle.charge(idle, start, to, f32(0.08), f32(3.7), 1.5, first, 400)
				assert.equal(gotHeat, heat, `the heat of case {case} from {first}`)
				assert.equal(gotCharge, charge, `the charge of case {case} from {first}`)
			end
		end
	end,
})
