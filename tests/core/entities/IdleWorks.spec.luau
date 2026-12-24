--!strict
-- Rodustry: original file (GPL-3.0).
-- What works by itself rests between the times that it does something: generators, force projectors, overdrive projectors and
-- drills (Idle.luau). Some of them ask for a chance in each update, so the random source has to be taken from in the same
-- order. A base of them is the same in each tick whether its buildings rest or not, with one tick in an update and with
-- four, and each rest is what the updates would have been (tools/bases/check.luau).
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Drawf: any = require("../../../src/core/graphics/Drawf")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

local KINDS = {
	"rtg-generator",
	"combustion-generator",
	"force-projector",
	"overdrive-projector",
	"overdrive-dome",
	"mechanical-drill",
}

-- Where a power source stands three tiles above what needs it.
local POWERED = { 8, 14, 20, 26 }

local UPDATES = 900

local function play(resting: boolean, watching: boolean, length: number): ({ string }, any, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 50, y = 50, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	place("rtg-generator", 5, 5)
	place("combustion-generator", 9, 5)
	place("combustion-generator", 11, 5)
	-- one with phase fabric, one without
	place("force-projector", 8, 12)
	place("force-projector", 14, 12)
	place("overdrive-projector", 20, 12)
	place("overdrive-dome", 26, 12)
	for _, x in POWERED do
		place("power-source", x, 15)
	end
	-- on ore: one that gives into a conveyor, one that fills up, and one over nothing
	place("mechanical-drill", 20, 25)
	place("conveyor", 22, 25)
	place("mechanical-drill", 30, 25)
	place("mechanical-drill", 40, 25)
	place("mender", 20, 20)
	local world = Api.createWorld({
		map = {
			width = 60,
			height = 60,
			blocks = blocks,
			ground = {
				{ x = 19, y = 24, x2 = 22, y2 = 27, floor = "stone", overlay = "ore-copper" },
				{ x = 29, y = 24, x2 = 32, y2 = 27, floor = "stone", overlay = "ore-copper" },
			},
		} :: any,
		mode = "sandbox",
		seed = 7,
	})
	local checked = if watching then check(load) else nil
	local lines, updates = {}, {}
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local function give(build: any, item: string, amount: number)
			build.items:add(Vars.content:item(item), amount)
		end
		-- A sandbox's teams cheat, and one that cheats burns nothing.
		for _, build in Groups.build do
			local name, update = build.block.name, build.updateTile
			build.updateTile = function(self: any)
				updates[name] = (updates[name] or 0) + 1
				update(self)
			end
		end
		for _, x in POWERED do
			at(x, 15):configured(nil, at(x, 12):pos())
		end
		give(at(5, 5), "thorium", 3)
		give(at(9, 5), "coal", 4)
		give(at(8, 12), "phase-fabric", 3)
		give(at(26, 12), "silicon", 5)
		give(at(26, 12), "phase-fabric", 5)
		for tick = 1, UPDATES do
			if tick == 200 then
				at(9, 5):control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 230 then
				at(9, 5):control(LAccess.enabled, 1, 0, 0, 0)
			elseif tick == 300 then
				at(14, 12):absorbExplosion(14 * 8, 12 * 8, 100)
			elseif tick == 420 then
				-- its shield breaks
				at(14, 12):absorbExplosion(14 * 8, 12 * 8, 2000)
			elseif tick == 350 then
				at(20, 20).tile:remove()
			elseif tick == 450 then
				-- the boost finds one that wasn't there
				Vars.world:tile(24, 18):setNet(Vars.content:block("mechanical-drill"), at(26, 12).team, 0)
			elseif tick == 550 then
				give(at(11, 5), "spore-pod", 2)
			elseif tick == 600 then
				at(26, 12).items:clear()
			elseif tick == 640 then
				-- What burns meanwhile has it rest, and this may explode in it at any time.
				give(at(11, 5), "blast-compound", 1)
			elseif tick == 700 then
				at(30, 25).items:clear()
			end
			if tick == 549 then
				assert.truthy(at(24, 18).timeScale > 1, "the new drill is boosted too")
			end
			world:step(length, length)
			local line = { `{Mathf.rand.seed0hi} {Mathf.rand.seed0lo}` }
			for _, build in Groups.build do
				-- before it is settled, as a processor asks
				table.insert(line, `{build:sense(LAccess.progress)}`)
				Idle.settled(build)
				table.insert(
					line,
					`{build.block.name} {build.tile.x} {build.efficiency} {build.timeScale} {build.timeScaleDuration} {build.warmupField} `
						.. `{build.generateTime} {build.totalTime} {build.radscl} {build.phaseHeat} {build.buildup} {build.charge} `
						.. `{build.useProgress} {build.progressField} {build.timeDrilled} {build.lastDrillSpeed} {build.items and build.items:total()}`
				)
			end
			if tick % 50 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return lines, checked, updates
end

local tests: { [string]: () -> () } = {}
for _, length in { 1, 4 } do
	tests[`a base is the same whether its buildings rest or not, with {length} ticks in an update`] = function()
		local plain, _, all = play(false, false, length)
		local rested, _, some = play(true, false, length)
		for tick, line in plain do
			assert.equal(rested[tick], line, `after {tick} updates`)
		end
		for _, name in KINDS do
			assert.truthy(some[name] < all[name] * 0.8, `{name}: {some[name]} updates of {all[name]}`)
		end
	end
	tests[`a rest is what the updates would have been, with {length} ticks in each`] = function()
		local _, checked = play(true, true, length)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		for _, name in KINDS do
			assert.truthy((checked.checked[name] or 0) > 50, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end
end

tests["a landing pad that rests is drawn with the cooldown that it has now"] = function()
	local function shown(resting: boolean): { number }
		Idle.on = resting
		local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
		-- the first one keeps the timers that all share, and never rests
		for x = 5, 15, 10 do
			table.insert(blocks, { block = "landing-pad", x = x, y = 5, team = "sharded" })
		end
		local world =
			Api.createWorld({ map = { width = 40, height = 40, blocks = blocks }, mode = "sandbox", seed = 1 })
		local out, light = {}, Drawf.light
		local ok, err = pcall(function()
			local pad = Vars.world:build(15, 5)
			pad.cooldown = 1
			function Drawf.light(...: any)
				table.insert(out, (select(5, ...)))
			end
			for _ = 1, 20 do
				world:step(13)
				pad:drawLight()
			end
		end)
		Drawf.light = light
		world:close()
		assert.truthy(ok, err)
		return out
	end
	local plain, rested = shown(false), shown(true)
	assert.equal(#plain, 20)
	assert.truthy(plain[20] < plain[1], "it cools down")
	for i, alpha in plain do
		assert.equal(rested[i], alpha)
	end
end

return keep({ Drawf, Idle, Mathf, Time, Vars }, tests)
