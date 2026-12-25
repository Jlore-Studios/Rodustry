--!strict
-- Rodustry: original file (GPL-3.0).
-- Ruins rest, and so does whatever a processor has turned off: conveyors with items on them, drills, turrets and generators
-- (Idle.luau, BeltRest.luau). Small worlds of them, laid at random, are at every tick what they would be with all their
-- updates, to the bit, while they are turned on and off, given and robbed of items, boosted, taken over by a team, turned
-- around and taken away.
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Conveyor: any = require("../../../src/core/world/blocks/distribution/Conveyor")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local Items: any = require("../../../src/core/content/Items")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")

local WIDTH, HEIGHT = 30, 22
local BELTS = { "conveyor", "titanium-conveyor", "armored-conveyor" }
local ENDS = { "router", "junction", "container", "duo", "combustion-generator", "conveyor", "bridge-conveyor" }
local ITEMS = { "copper", "lead", "coal", "graphite" }
local FIELDS = {
	"enabled",
	"efficiency",
	"timeScale",
	"timeScaleDuration",
	"sleepTime",
	"len",
	"minitem",
	"mid",
	"clogHeat",
	"progressField",
	"timeDrilled",
	"warmupField",
	"lastDrillSpeed",
	"generateTime",
	"totalTime",
	"productionEfficiency",
	"reloadCounter",
	"rotationField",
	"heatReq",
	"curRecoil",
	"heat",
	"totalAmmo",
	"charge",
	"health",
}

local function pick(rand: any, from: { any }): any
	return from[rand:randomInt(#from - 1) + 1]
end

-- Rows of belts that run into something, with drills and turrets between them. Half of the rows are ruins.
local function lay(rand: any): { any }
	local blocks: { any } = { { block = "core-shard", x = 27, y = 19, team = "sharded" } }
	for row = 0, 5 do
		local y = 2 + row * 3
		local team = if row % 2 == 0 then "derelict" else "sharded"
		local rotation = if rand:randomInt(3) == 0 then 2 else 0
		local from, to = 3, 6 + rand:randomInt(12)
		for x = from, to do
			table.insert(blocks, {
				block = pick(rand, BELTS),
				x = x,
				y = y,
				rotation = if rand:randomInt(9) == 0 then 1 else rotation,
				-- a line that is a ruin in part
				team = if rand:randomInt(9) == 0 then "derelict" else team,
			})
		end
		table.insert(blocks, { block = pick(rand, ENDS), x = to + 2, y = y, rotation = 0, team = team })
		table.insert(blocks, { block = pick(rand, ENDS), x = 1, y = y, rotation = 0, team = team })
		-- beside the line, so that it gives into it
		table.insert(blocks, { block = "mechanical-drill", x = 7, y = y + 1, team = team })
		table.insert(blocks, { block = "duo", x = 4, y = y + 1, rotation = 1, team = team })
		table.insert(blocks, { block = "combustion-generator", x = 5, y = y + 1, team = team })
	end
	return blocks
end

local function fill(rand: any, build: any)
	local name = build.block.name
	if name == "core-shard" then
		return
	elseif Conveyor.instanceOf(build.block) then
		for _ = 1, rand:randomInt(4) do
			local item = Items[pick(rand, ITEMS)]
			if build:acceptStack(item, 1, nil) > 0 then
				build:handleStack(item, 1, nil)
			end
		end
	elseif name == "duo" then
		if rand:randomInt(1) == 0 then
			build:handleItem(build, Items.graphite)
		end
	elseif build.items ~= nil then
		build.items:add(if name == "mechanical-drill" then Items.copper else Items.coal, rand:randomInt(3))
	end
end

-- Something that changes what a ruin does, from outside.
local function stir(rand: any)
	local build = Groups.build:index(rand:randomInt(Groups.build:size() - 1))
	local what = rand:randomInt(11)
	if build.block.name == "core-shard" then
		return
	elseif what <= 2 then
		build:control(LAccess.enabled, rand:randomInt(1))
	elseif what == 3 then
		build:changeTeam(if rand:randomInt(1) == 0 then Team.derelict else Team.sharded)
	elseif what <= 5 then
		fill(rand, build)
	elseif what == 6 and build.items ~= nil then
		build:removeStack(Items[pick(rand, ITEMS)], 1 + rand:randomInt(2))
	elseif what == 7 then
		build:applyBoost(1 + rand:randomInt(3) / 2, 5 + rand:randomInt(60))
	elseif what == 8 then
		build:applySlowdown(0.5, 5 + rand:randomInt(60))
	elseif what == 9 then
		build.rotation = (build.rotation + 1) % 4
		build:updateProximity()
		build:noSleep()
	elseif what == 10 and rand:randomInt(4) == 0 then
		build.tile:remove()
	elseif what == 11 then
		build:damage(1)
	end
end

local function shown(value: any): string
	return if type(value) == "number" then `{Num.floatToIntBits(value)}` else tostring(value)
end

local function read(build: any): string
	Idle.settled(build)
	local out = { build.block.name, `{build.tile.x},{build.tile.y}`, tostring(build.team.id) }
	for _, field in FIELDS do
		table.insert(out, `{field} {shown(build[field])}`)
	end
	if Conveyor.instanceOf(build.block) then
		for i = 1, build.len do
			table.insert(out, `{build.ids[i].name} at {shown(build.xs[i])},{shown(build.ys[i])}`)
		end
	elseif build.items ~= nil then
		table.insert(out, `holds {build.items:total()}`)
	end
	return table.concat(out, " ")
end

type Options = { seed: number, ticks: number, stirs: number, checks: boolean? }

-- What stands there after each tick, and how many of the ruins are awake at the end.
local function play(options: Options, rests: boolean): ({ string }, { string }, any)
	local rand = Rand.new(options.seed)
	local ground = {}
	for row = 0, 5 do
		local y = 3 + row * 3
		table.insert(ground, { x = 7, y = y, x2 = 8, y2 = y + 1, floor = "stone", overlay = "ore-copper" })
	end
	Idle.on = rests
	local world = Api.createWorld({
		map = { width = WIDTH, height = HEIGHT, blocks = lay(rand), ground = ground } :: any,
		mode = "survival",
		seed = options.seed,
	})
	local checked = if options.checks
		then check(function(path: string): any
			return (require :: any)("../../../" .. path)
		end)
		else nil
	local lines, awake = {}, {}
	local ok, err = pcall(function()
		for _, build in Groups.build do
			fill(rand, build)
		end
		for tick = 1, options.ticks do
			if rand:randomInt(999) < options.stirs then
				stir(rand)
			end
			world:step()
			if tick % 7 == 0 or tick == options.ticks then
				local line = { `after {tick}: {Mathf.rand.seed0hi} {Mathf.rand.seed0lo}` }
				for _, build in Groups.build do
					table.insert(line, read(build))
				end
				table.insert(line, world:hash())
				table.insert(lines, table.concat(line, "\n"))
			end
		end
		local idle = Groups.build.idle
		for place, build in Groups.build.array.items do
			local name = build.block.name
			local rests = Conveyor.instanceOf(build.block)
				or name == "mechanical-drill"
				or name == "duo"
				or name == "combustion-generator"
			if rests and build.team == Team.derelict and idle.untils[place] <= idle.clock then
				table.insert(awake, `{build.block.name} at {build.tile.x}, {build.tile.y}`)
			end
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	Idle.on = true
	world:close()
	assert.truthy(ok, err)
	return lines, awake, checked
end

local function same(options: Options): { string }
	local all = play(options, false)
	local some, awake = play(options, true)
	for i, was in all do
		if some[i] ~= was then
			local plain, rested = string.split(was, "\n"), string.split(some[i], "\n")
			for at, line in plain do
				assert.equal(rested[at], line, `seed {options.seed}, {plain[1]}`)
			end
		end
	end
	return awake
end

local tests: { [string]: () -> () } = {
	["ruins rest for good, and are what their updates would have made of them"] = function()
		for seed = 1, 3 do
			local awake = same({ seed = seed, ticks = 300, stirs = 0 })
			assert.equal(#awake, 0, table.concat(awake, "; "))
		end
	end,

	["whatever is done to them"] = function()
		for seed = 11, 17 do
			same({ seed = seed, ticks = 300, stirs = 150 })
		end
	end,

	["or done to them all the time"] = function()
		for seed = 31, 36 do
			same({ seed = seed, ticks = 300, stirs = 1000 })
		end
	end,

	-- The belt that it leads into goes on without updates of its own (FREE), so nothing says when there is room.
	["one that is off still gives its last item as soon as the belt beside it has room"] = function()
		local function played(rests: boolean, scale: number): ({ string }, boolean)
			Idle.on = rests
			local blocks: { any } = { { block = "core-shard", x = 20, y = 20, team = "sharded" } }
			for x = 5, 12 do
				table.insert(blocks, { block = "conveyor", x = x, y = 5, rotation = 0, team = "sharded" })
			end
			table.insert(blocks, { block = "conveyor", x = 5, y = 4, rotation = 1, team = "sharded" })
			local world =
				Api.createWorld({ map = { width = 26, height = 26, blocks = blocks }, mode = "survival", seed = 1 })
			local lines, gave = {}, false
			local ok, err = pcall(function()
				local giver, taker = Vars.world:build(5, 4), Vars.world:build(5, 5)
				taker:handleStack(Items.copper, 3, nil)
				taker:control(LAccess.enabled, 0)
				giver:handleStack(Items.lead, 2, nil)
				for tick = 1, 260 do
					if tick == 100 then
						giver:control(LAccess.enabled, 0)
					elseif tick == 110 then
						-- one that has room only once it is most of the way
						taker:removeStack(Items.copper, 3)
						taker:handleStack(Items.copper, 1, nil)
						taker:applyBoost(scale, 400)
						-- as one whose items somebody watches: it keeps out of the list of those that work (BeltFlow.luau)
						taker.flowAway = math.huge
						taker:control(LAccess.enabled, 1)
					end
					world:step()
					-- only what gives, since who reads the other one has it settled
					table.insert(lines, `{tick}: {read(giver)}`)
				end
				gave = giver.len == 1
			end)
			Idle.on = true
			world:close()
			assert.truthy(ok, err)
			return lines, gave
		end
		for _, scale in { 1, 1.5, 2.5 } do
			local plain, gave = played(false, scale)
			local rested = played(true, scale)
			assert.truthy(gave, "it gave nothing")
			for i, line in plain do
				assert.equal(rested[i], line)
			end
		end
	end,

	["each update that is passed over would have done what is made up for it"] = function()
		local names = { "conveyor", "mechanical-drill", "duo", "combustion-generator" }
		local counts: { [string]: number } = {}
		for seed = 41, 42 do
			local _, _, checked = play({ seed = seed, ticks = 200, stirs = 100, checks = true }, true)
			for _, at in checked.wrong do
				error(at.first)
			end
			for name, count in checked.checked do
				counts[name] = (counts[name] or 0) + count
			end
		end
		for _, name in names do
			assert.truthy((counts[name] or 0) > 500, `{name} was checked {counts[name] or 0} times`)
		end
	end,
}

return keep({ Idle, Vars }, tests)
