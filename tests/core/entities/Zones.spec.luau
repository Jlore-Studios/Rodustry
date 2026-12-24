--!strict
-- Rodustry: original file (GPL-3.0).
-- Turrets that rest until somebody comes (src/core/entities/Zones.luau, and idleFor of Turret, PointDefenseTurret and
-- TractorBeamTurret): a world in which units, bullets, buildings and fires come and go is the same whether its turrets
-- rest or not, tick by tick, and each rest is what the updates would have been (tools/bases/check.luau).
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Fires: any = require("../../../src/core/entities/Fires")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Team: any = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

local TURRETS = { "duo", "hail", "wave", "lancer", "segment", "parallax", "arc", "salvo" }

local function item(name: string): any
	return Vars.content:item(name)
end

-- What a turret is, to the bit.
local function told(build: any): string
	local target = build.target
	return `{build.reloadCounter} {build.rotationField} {build.shootWarmup} {build.strength} {build.totalAmmo} `
		.. `{build.timerField.times[build.block.timerTarget + 1]} {build.efficiency} `
		.. `{if target == nil then "-" else `{target.x},{target.y}`} {if build.unitField
			then build.unitField.health
			else 0}`
end

local function play(resting: boolean, watching: boolean): ({ string }, any, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 20, y = 30, team = "sharded" } }
	local at: { [string]: number } = {}
	for i, name in TURRETS do
		at[name] = 4 + i * 4
		table.insert(blocks, { block = name, x = at[name], y = 12, team = "sharded" })
		if i % 2 == 1 then
			table.insert(blocks, { block = "power-node", x = at[name] + 2, y = 15, team = "sharded" })
		end
	end
	table.insert(blocks, { block = "power-source", x = 20, y = 17, team = "sharded" })
	local world = Api.createWorld({ map = { width = 160, height = 60, blocks = blocks }, mode = "sandbox", seed = 3 })
	local checked = if watching then check(load) else nil
	local lines, updates = {}, {}
	local ok, err = pcall(function()
		local function turret(name: string): any
			local build = Vars.world:build(at[name], 12)
			assert.truthy(build ~= nil and build.block.name == name, name)
			return build
		end
		local source = Vars.world:build(20, 17)
		for _, name in { "lancer", "segment", "parallax", "arc" } do
			source:configured(nil, turret(name):pos())
		end
		local function unit(name: string, x: number, y: number): any
			return Vars.content:unit(name):spawn(Team.crux, x * 8, y * 8)
		end
		for _, name in TURRETS do
			local build = turret(name)
			local update = build.updateTile
			updates[name] = 0
			build.updateTile = function(self: any)
				updates[name] += 1
				update(self)
			end
		end
		local come: any = nil
		for tick = 1, 900 do
			if tick == 60 then
				turret("duo"):handleItem(nil, item("copper"))
				turret("hail"):handleItem(nil, item("graphite"))
				turret("wave"):handleLiquid(nil, Vars.content:liquid("water"), 10)
			elseif tick == 150 then
				come = unit("flare", 100, 14)
			elseif tick > 150 and tick <= 320 and come ~= nil and not come.dead then
				come:set((100 - (tick - 150) * 0.5) * 8, 14 * 8)
			elseif tick == 330 then
				Groups.unit:each(function(u: any)
					u:remove()
				end)
			elseif tick == 450 then
				Vars.world:tile(16, 22):setNet(Vars.content:block("copper-wall"), Team.crux, 0)
			elseif tick == 500 then
				Vars.world:tile(16, 22):remove()
			elseif tick == 510 then
				turret("wave"):handleLiquid(nil, Vars.content:liquid("water"), 10)
			elseif tick == 560 then
				Fires.create(Vars.world:tile(14, 18))
			elseif tick == 640 then
				turret("arc"):control(LAccess.shoot, 30, 30, 1, 0)
			elseif tick == 700 then
				turret("salvo"):damage(30)
				turret("salvo"):handleItem(nil, item("graphite"))
				turret("duo"):applyBoost(2, 50)
			elseif tick == 760 then
				-- a bullet of the other team's, over the segment
				Vars.content
					:block("hail").ammoTypes
					:get(item("graphite"))
					:create(nil, Team.crux, at.segment * 8 - 60, 12 * 8, 0)
			elseif tick == 800 then
				turret("lancer"):control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 830 then
				unit("dagger", 14, 20)
			end
			world:step()
			local line = {}
			for _, name in TURRETS do
				local build = Vars.world:build(at[name], 12)
				if build ~= nil and build.block.name == name then
					Idle.settled(build)
					table.insert(line, `{name} {told(build)}`)
				end
			end
			if tick % 10 == 0 then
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
	["turrets are the same in every tick whether they rest or not"] = function()
		local plain, _, all = play(false, false)
		local rested, _, some = play(true, false)
		for tick, line in plain do
			assert.equal(rested[tick], line, `after {tick} ticks`)
		end
		for _, name in TURRETS do
			assert.truthy(some[name] < all[name] * 0.75, `{name}: {some[name]} updates of {all[name]}`)
		end
	end,

	["a turret's rest is what its updates would have been"] = function()
		local _, checked = play(true, true)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		for _, name in TURRETS do
			assert.truthy((checked.checked[name] or 0) > 200, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end,
})
