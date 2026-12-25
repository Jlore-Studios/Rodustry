--!strict
-- Rodustry: original file (GPL-3.0).
-- What holds liquids rests while none flows (Idle.still and Idle.stays, and idleFor of LiquidRouter, LiquidBridge, Pump and
-- SolidPump): waterworks that fill up, are drained, cut and mixed are the same whether their buildings rest or not, and each rest is
-- what the updates would have been (tools/bases/check.luau). The parity scenarios hold the same blocks to Java.
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

local KINDS = {
	"mechanical-pump",
	"water-extractor",
	"liquid-router",
	"liquid-container",
	"liquid-tank",
	"bridge-conduit",
	"phase-conduit",
}

local function play(resting: boolean, watching: boolean): ({ string }, any, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation })
	end
	-- From the water to a tank, over a bridge, with a turret at its end.
	place("mechanical-pump", 5, 5)
	place("bridge-conduit", 6, 5)
	place("bridge-conduit", 9, 5)
	place("bridge-conduit", 12, 5)
	place("liquid-router", 13, 5)
	place("liquid-container", 15, 5)
	place("liquid-tank", 18, 5)
	place("wave", 21, 5)
	-- An extractor with two ways out, one of them over a phase conduit to a junction.
	place("power-source", 5, 15)
	place("water-extractor", 8, 15)
	place("liquid-router", 10, 15)
	place("phase-conduit", 10, 14)
	place("phase-conduit", 20, 14)
	place("liquid-junction", 21, 14)
	place("liquid-container", 23, 14)
	place("cryofluid-mixer", 8, 17)
	-- One that gives into a conduit, which sleeps, and one that nothing reaches.
	place("liquid-router", 30, 5)
	place("conduit", 31, 5, 0)
	place("liquid-router", 32, 5)
	place("liquid-router", 30, 20)
	-- Two that hold different liquids, until one of them is empty.
	place("liquid-router", 30, 30)
	place("liquid-router", 31, 30)
	local world = Api.createWorld({
		map = {
			width = 50,
			height = 50,
			blocks = blocks,
			ground = { { x = 3, y = 3, x2 = 5, y2 = 7, floor = "deep-water" } },
		} :: any,
		mode = "sandbox",
		seed = 3,
	})
	local checked = if watching then check(load) else nil
	local lines, updates = {}, {}
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local function liquid(name: string): any
			return Vars.content:liquid(name)
		end
		for _, build in Groups.build do
			local name, update = build.block.name, build.updateTile
			build.updateTile = function(self: any)
				updates[name] = (updates[name] or 0) + 1
				update(self)
			end
		end
		at(6, 5):configured(nil, at(9, 5):pos())
		at(9, 5):configured(nil, at(12, 5):pos())
		at(10, 14):configured(nil, at(20, 14):pos())
		at(5, 15):configured(nil, at(8, 15):pos())
		at(5, 15):configured(nil, at(10, 14):pos())
		at(30, 5).liquids:add(liquid("water"), 15)
		at(30, 30).liquids:add(liquid("water"), 15)
		at(31, 30).liquids:add(liquid("oil"), 5)
		-- What would take the pumps hours.
		for _, build in Groups.build do
			if build.liquids ~= nil and build.tile.x < 28 and build.block.name ~= "wave" then
				build.liquids:add(liquid("water"), build.block.liquidCapacity - 0.5)
			end
		end
		for tick = 1, 1800 do
			if tick == 700 then
				at(31, 30).liquids:remove(liquid("oil"), 5)
			elseif tick == 900 then
				at(18, 5).liquids:remove(liquid("water"), 200)
				at(23, 14).liquids:remove(liquid("water"), 100)
			elseif tick == 1100 then
				at(9, 5):control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 1150 then
				at(9, 5):control(LAccess.enabled, 1, 0, 0, 0)
			elseif tick == 1200 then
				at(12, 5).tile:remove()
			elseif tick == 1300 then
				Vars.world:tile(12, 5):setNet(Vars.content:block("bridge-conduit"), at(9, 5).team, 0)
			elseif tick == 1400 then
				at(30, 20).liquids:add(liquid("oil"), 5)
				at(10, 14):configured(nil, -1)
			elseif tick == 1500 then
				at(13, 5).liquids:reset(liquid("slag"), 10)
			end
			world:step()
			local line = {}
			for _, build in Groups.build do
				Idle.settled(build)
				if build.liquids ~= nil then
					local held = build.liquids:current()
					table.insert(
						line,
						`{build.block.name} {build.tile.x} {build.liquids:get(held)} {held.name} {build.cdump} {build.warmupField} {build.pumpTime} {build.moved} {build.time}`
					)
				end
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

return keep({ Idle, Time, Vars }, {
	["liquids flow the same way whether what holds them rests or not"] = function()
		local plain, _, all = play(false, false)
		local rested, _, some = play(true, false)
		for tick, line in plain do
			assert.equal(rested[tick], line, `after {tick} ticks`)
		end
		for _, name in KINDS do
			assert.truthy(some[name] < all[name] * 0.95, `{name}: {some[name]} updates of {all[name]}`)
		end
	end,

	["a rest without a flow is what the updates would have been"] = function()
		local _, checked = play(true, true)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		for _, name in KINDS do
			assert.truthy((checked.checked[name] or 0) > 50, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end,

	-- Whether it is to have its power goes by whether it led anywhere in the update before, so one update after its other end came back it has none.
	-- It poured until then, and one whose liquid just stopped is asked once whether it can rest (Idle.stand).
	["a phase conduit whose other end is built again leads there at once"] = function()
		local function goes(resting: boolean): { string }
			Idle.on = resting
			local world = Api.createWorld({
				map = {
					width = 40,
					height = 40,
					blocks = {
						{ block = "core-shard", x = 30, y = 30, team = "sharded" },
						{ block = "power-source", x = 10, y = 12, team = "sharded" },
						{ block = "phase-conduit", x = 10, y = 10, team = "sharded" },
						{ block = "phase-conduit", x = 16, y = 10, team = "sharded" },
						{ block = "liquid-tank", x = 18, y = 10, team = "sharded" },
					},
				} :: any,
				mode = "sandbox",
				seed = 3,
			})
			local lines = {}
			local ok, err = pcall(function()
				local first, last = Vars.world:build(10, 10), Vars.world:build(16, 10)
				local node = Vars.world:build(10, 12)
				node:configured(nil, first:pos())
				node:configured(nil, last:pos())
				first:configured(nil, last:pos())
				local tile = Vars.world:tile(16, 10)
				local link = first.link
				for i = 1, 260 do
					if i == 20 then
						tile:remove()
						first.link = link
					elseif i == 120 then
						tile:setNet(Vars.content:block("phase-conduit"), first.team, 0)
					end
					world:step(1)
					if i > 121 then
						-- only one look in ten, which settles it
						table.insert(
							lines,
							if i % 10 == 0 then `{first.hadValidLink} {first.efficiency} {first.warmupField}` else ""
						)
					end
				end
			end)
			world:close()
			Idle.on = true
			assert.truthy(ok, err)
			return lines
		end
		local plain, rested = goes(false), goes(true)
		assert.truthy(string.find(plain[#plain], "true 1 1", 1, true), plain[#plain])
		for i, line in plain do
			assert.equal(rested[i], line, `after update {i + 121}`)
		end
	end,
<<<<<<< HEAD

	-- As with the last of a conduit that brings less than it needs: each update uses up what there is, and there is none after it.
	["what used up its last liquid doesn't go on without"] = function()
		local function runs(resting: boolean): { string }
			Idle.on = resting
			local world = Api.createWorld({
				map = {
					width = 40,
					height = 40,
					blocks = {
						{ block = "core-shard", x = 30, y = 30, team = "sharded" },
						{ block = "differential-generator", x = 10, y = 10, team = "sharded" },
						{ block = "mechanical-drill", x = 20, y = 10, team = "sharded" },
					},
					ground = { { x = 18, y = 8, x2 = 22, y2 = 12, overlay = "ore-copper" } },
				} :: any,
				mode = "survival",
				seed = 3,
			})
			local lines = {}
			local ok, err = pcall(function()
				local generator, drill = Vars.world:build(10, 10), Vars.world:build(20, 10)
				-- it burns for 220 ticks
				generator:handleItem(generator, Vars.content:item("pyratite"))
				for i = 1, 150 do
					if i <= 100 then
						generator.liquids:add(Vars.content:liquid("cryofluid"), 0.04)
						drill.liquids:add(Vars.content:liquid("water"), 0.02)
					end
					world:step(1)
					if i % 25 == 0 then
						Idle.settled(generator)
						Idle.settled(drill)
					end
					table.insert(
						lines,
						if i % 25 == 0
							then `{generator.productionEfficiency} {drill.optionalEfficiency} {drill.progressField}`
							else ""
					)
				end
			end)
			world:close()
			Idle.on = true
			assert.truthy(ok, err)
			return lines
		end
		local plain, rested = runs(false), runs(true)
		assert.truthy(string.find(plain[125], "^0 0 "), plain[125])
		for i, line in plain do
			assert.equal(rested[i], line, `after update {i}`)
		end
	end,
=======
>>>>>>> origin/main
})
