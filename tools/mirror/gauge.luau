--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees of each building, or could ask of it, as plain numbers: its health, what it holds, how it does. Each side reads its own.
-- A belt or a drill is never the same on both at one moment, so Mirror.luau reads several and holds the least and the most of each number.
local Conveyor = require("../../src/core/world/blocks/distribution/Conveyor") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Turret = require("../../src/core/world/blocks/defense/turrets/Turret") :: any
local Vars = require("../../src/core/Vars") :: any

export type Gauge = { block: string, numbers: { [string]: number } }

-- positions: those to read, or nil for all whose tile is in the box.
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
			local numbers: { [string]: number } = {
				health = build.health / build.maxHealth,
				efficiency = build.efficiency or 0,
				enabled = if build.enabled then 1 else 0,
				timeScale = build.timeScale or 1,
			}
			local total = 0
			if build.items ~= nil then
				local most = math.max(1, build:getMaximumAccepted(Vars.content:items():first()))
				build.items:each(function(item: any, amount: number)
					numbers[`item {item.name}`] = amount / most
					total += amount
				end)
				numbers.items = total / most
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
			if Conveyor.instanceOf(build.block) then
				numbers.belt = build.len / 4
			end
			if build.block.rotate then
				numbers.rotation = build.rotation
			end
			out[build:pos()] = { block = build.block.name, numbers = numbers }
		end
	end
	local _ = Groups
	return out
end
