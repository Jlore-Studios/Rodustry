--!strict
-- Rodustry: original file (GPL-3.0).
-- How far a defence holds in Tower Defense: turrets of one or more kinds stand where they reach most of the path from the
-- first wave on, always have ammo, power and water if asked, and nothing else is built. So a turret's worth is measured
-- apart from how well anybody plays, and what a wave takes is known in items.
--
--   lune run tools/rounds/hold duo=40:graphite map=Spiral
--   lune run tools/rounds/hold lancer=20 ripple=6:graphite waves=30
--
-- <turret>=<count>[:ammo]   any number of kinds
-- map                       Switchback, Spiral or Longshore
-- water                     1: they are cooled with water
-- from                      the first wave
-- waves                     ends after so many cleared
-- config, rules             changes to the mode's numbers and to the round's rules: coreDamage:5,firstWave:600
--
-- It prints what the turrets cost, what they were given to shoot, how many enemies of each wave got through, and when the core fell.
local process = require("@lune/process")
local Api = require("../../src/api") :: any
local Vars = require("../../src/core/Vars") :: any
local TowerDefense = require("../../src/core/modes/TowerDefense") :: any

local LENGTH = 4

local given: { [string]: string } =
	{ map = "Switchback", water = "0", from = "1", waves = "60", config = "", rules = "" }
local kinds: { { name: string, count: number, ammo: string? } } = {}
for _, arg in process.args do
	local name, value = string.match(arg, "^([%w%-]+)=(.*)$")
	if name == nil then
		error(`{arg} is none of what this file's header lists`, 0)
	elseif given[name] ~= nil then
		given[name] = value :: string
	else
		local count, ammo = string.match(value :: string, "^(%d+):?([%w%-]*)$")
		table.insert(
			kinds,
			{ name = name, count = tonumber(count) or error(arg, 0), ammo = if ammo == "" then nil else ammo }
		)
	end
end

local function changes(text: string): { [string]: any }
	local out: { [string]: any } = {}
	for name, value in string.gmatch(text, "(%w+):([^,]+)") do
		out[name] = if value == "true" then true elseif value == "false" then false else tonumber(value) or value
	end
	return out
end

local mode: any
local make = TowerDefense.new
TowerDefense.new = function(...: any): any
	mode = make(...)
	return mode
end
local world = Api.createWorld({
	mode = "towerDefense",
	seed = 1,
	round = given.map,
	config = changes(given.config),
	rules = changes(given.rules),
})
local state = Vars.state
local team = state.rules.defaultTeam
state.wave = tonumber(given.from)

local points: { { number } } = {}
for along = 0, mode.path.length, 16 do
	local x, y = mode.path:point(along)
	table.insert(points, { x, y })
end

-- The free place whose range covers most of the path.
local taken: { [number]: boolean } = {}
local function place(block: any): any?
	local best, bx, by = -1, 0, 0
	local o, size = block.sizeOffset, block.size
	for y = 2, Vars.world:height() - 3 do
		for x = 2, Vars.world:width() - 3 do
			local fits = true
			for dy = o, o + size - 1 do
				for dx = o, o + size - 1 do
					local tile = Vars.world:tile(x + dx, y + dy)
					if
						not fits
						or tile == nil
						or taken[tile:pos()]
						or tile:solid()
						or tile.build ~= nil
						or mode:onPath(x + dx, y + dy)
					then
						fits = false
						break
					end
				end
			end
			if not fits then
				continue
			end
			local score, wx, wy = 0, x * 8 + block.offset, y * 8 + block.offset
			for _, point in points do
				if (point[1] - wx) ^ 2 + (point[2] - wy) ^ 2 <= block.range * block.range then
					score += 1
				end
			end
			if score > best then
				best, bx, by = score, x, y
			end
		end
	end
	if best <= 0 then
		return nil
	end
	for dy = o, o + size - 1 do
		for dx = o, o + size - 1 do
			taken[Vars.world:tile(bx + dx, by + dy):pos()] = true
		end
	end
	Vars.world:tile(bx, by):setNet(block, team, 0)
	return Vars.world:build(bx, by)
end

local turrets: { { build: any, ammo: any } } = {}
local cost: { [string]: number } = {}
for _, kind in kinds do
	local block = Vars.content:block(kind.name) or error(`no block {kind.name}`, 0)
	for _ = 1, kind.count do
		local build = place(block)
		if build == nil then
			print(`no room for all of {kind.name}`)
			break
		end
		table.insert(turrets, {
			build = build,
			ammo = if kind.ammo ~= nil then Vars.content:item(kind.ammo) or Vars.content:liquid(kind.ammo) else nil,
		})
		for _, stack in block.requirements do
			cost[stack.item.name] = (cost[stack.item.name] or 0) + stack.amount
		end
	end
end
local costs = {}
for item, amount in cost do
	table.insert(costs, `{item} {amount}`)
end
table.sort(costs)
print(`{given.map}, {#turrets} turrets: {table.concat(costs, ", ")}`)

-- One source for all that take power, linked to each as a power node would be, however far they are.
local source: any = nil
for _, turret in turrets do
	local power = turret.build.power
	if power == nil then
		continue
	elseif source == nil then
		Vars.world:tile(1, 1):setNet(Vars.content:block("power-source"), team, 0)
		source = Vars.world:build(1, 1)
	end
	power.links:addUnique(source:pos())
	source.power.links:addUnique(turret.build:pos())
	source.power.graph:addGraph(power.graph)
end

local water = Vars.content:liquid("water")
local reached: { [number]: number } = {}
local shot: { [string]: number } = {}
local power = 0
local ticks = 0
local over = false
while not over do
	for _, turret in turrets do
		local build = turret.build
		if turret.ammo ~= nil and ticks % 60 == 0 then
			if build.block.ammoTypes:get(turret.ammo) == nil then
				error(`{build.block.name} doesn't shoot {turret.ammo.name}`, 0)
			end
			if build.liquids ~= nil and turret.ammo.temperature ~= nil then
				build.liquids:add(turret.ammo, build.block.liquidCapacity - build.liquids:get(turret.ammo))
			else
				for _ = 1, 20 do
					if not build:acceptItem(build, turret.ammo) then
						break
					end
					build:handleItem(build, turret.ammo)
					shot[turret.ammo.name] = (shot[turret.ammo.name] or 0) + 1
				end
			end
		end
		if given.water == "1" and build.liquids ~= nil then
			build.liquids:add(water, build.block.liquidCapacity - build.liquids:get(water))
		end
	end
	world:step(LENGTH, LENGTH)
	ticks += LENGTH
	if source ~= nil then
		power += source.power.graph:getLastPowerNeeded() * LENGTH
	end
	for _, event in world:events() do
		if event.type == "coreReached" then
			local wave = state.wave - 1
			reached[wave] = (reached[wave] or 0) + 1
		elseif event.type == "towerRoundOver" then
			over = true
			print(
				`the core falls in wave {state.wave - 1}, at {ticks // 3600}:{string.format("%02d", ticks // 60 % 60)}; {event.waves} cleared`
			)
		end
	end
	if not over and mode.cleared >= (tonumber(given.waves) :: number) then
		over = true
		print(`holds after {mode.cleared} waves, the core at {math.round(mode:core().health)}`)
	end
end
for item, amount in shot do
	print(`given to shoot: {amount} {item}, {math.round(amount / ticks * 3600)} a minute`)
end
if power > 0 then
	-- As the game shows it, a second. A solar panel gives 7, a combustion generator 60.
	print(`power taken: {math.round(power / ticks * 60 / LENGTH)} a second on average`)
end
local through = {}
for wave, count in reached do
	table.insert(through, { wave, count })
end
table.sort(through, function(a, b)
	return a[1] < b[1]
end)
for i, one in through do
	through[i] = `{one[1]}: {one[2]}` :: any
end
print(`got through, by the wave they came in: {table.concat(through :: any, ", ")}`)
process.exit(0)
