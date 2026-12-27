--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees of each building, or could ask of it, as plain numbers: its health, what it holds, how it does. Each side reads its own.
-- A belt or a drill is never the same on both at one moment, so Mirror.luau reads several and holds the least and the most of each number.
local BlockGroup = require("../../src/core/world/meta/BlockGroup") :: any
local Conveyor = require("../../src/core/world/blocks/distribution/Conveyor") :: any
local Drill = require("../../src/core/world/blocks/production/Drill") :: any
local Turret = require("../../src/core/world/blocks/defense/turrets/Turret") :: any
local Vars = require("../../src/core/Vars") :: any

export type Gauge = { block: string, numbers: { [string]: number } }

-- box: left, bottom, right and top, in world units.
return function(box: { number }): { [number]: Gauge }
	local out: { [number]: Gauge } = {}
	local world = Vars.world
	local seen: { [any]: boolean } = {}
	for x = math.max(0, box[1] // 8), math.min(world:width() - 1, box[3] // 8) do
		for y = math.max(0, box[2] // 8), math.min(world:height() - 1, box[4] // 8) do
			local build = world:build(x, y)
			if build == nil or seen[build] then
				continue
			end
			seen[build] = true
			if not Vars.net:server() and build:inFogTo(Vars.player.team) then
				-- The server doesn't tell of it.
				continue
			end
			local numbers: { [string]: number } = {
				health = build.health / build.maxHealth,
				efficiency = build.efficiency or 0,
				enabled = if build.enabled then 1 else 0,
				timeScale = build.timeScale or 1,
			}
			if Drill.instanceOf(build.block) then
				-- What one holds that has just come into view isn't asked for (docs/lanes/horizon.md), and it fills up slowly.
				numbers.efficiency = nil :: any
			end
			local total = 0
			if build.items ~= nil and not Drill.instanceOf(build.block) then
				local most = math.max(1, build:getMaximumAccepted(Vars.content:items():first()))
				-- Which of several comes next on a belt or a router is each side's own.
				local mixes = build.block.group == BlockGroup.transportation
				build.items:each(function(item: any, amount: number)
					if not mixes then
						numbers[`item {item.name}`] = amount / most
					end
					total += amount
				end)
				-- One more or less has been handed on before the server's answer came (src/view/Asks).
				numbers.items = if mixes then math.max(total - 1, 0) / most else total / most
			end
			if build.liquids ~= nil then
				build.liquids:each(function(liquid: any, amount: number)
					numbers[`liquid {liquid.name}`] = amount / math.max(1, build.block.liquidCapacity)
				end)
			end
			if build.power ~= nil then
				numbers.power = build.power.status
			end
			if Turret.instanceOf(build.block) then
				numbers.ammo = build.totalAmmo / math.max(1, build.block.maxAmmo)
			end
			if type(build.warmup) == "number" then
				numbers.warmup = build.warmup
			end
			-- A shield that is down.
			if type(build.broken) == "boolean" then
				numbers.broken = if build.broken then 1 else 0
			end
			if Conveyor.instanceOf(build.block) then
				numbers.belt = math.max(build.len - 1, 0) / 4
			end
			-- A turret's is where it aims.
			if build.block.rotate and build.rotationField == nil then
				numbers.rotation = build.rotation
			end
			out[build:pos()] = { block = build.block.name, numbers = numbers }
		end
	end
	return out
end
