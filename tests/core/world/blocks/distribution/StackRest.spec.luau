--!strict
-- Rodustry: original file (GPL-3.0).
-- Conveyors for stacks that are passed over (StackConveyor.luau), and the junctions between them (Junction.luau), are at every tick what
-- they would be with all their updates, to the bit: worlds of them laid at random, which are boosted, slowed down, turned off, turned
-- around, taken away, given items and cut off from power while ticks are of any length. Each is played with every update and then with
-- those that rest.
local assert = require("../../../../assert")
local check = require("../../../../../tools/bases/check")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Rand: any = require("../../../../../src/core/arc/math/Rand")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")

local WIDTH, HEIGHT = 30, 24
local STACKS = { ["plastanium-conveyor"] = true, ["surge-conveyor"] = true }
local COUNTED = { ["plastanium-conveyor"] = true, ["surge-conveyor"] = true, junction = true }
-- What a line begins and ends with, and what may be in the middle of one.
local FEEDS = { "item-source", "item-source", "conveyor", "titanium-conveyor", "duct", "junction", "router", "bridge" }
local ENDS = { "container", "item-void", "conveyor", "router", "junction", "duct", "core", "nothing" }
local ITEMS = { "titanium", "sand", "beryllium" }

type Options = {
	seed: number,
	ticks: number,
	delta: (rand: any) -> number,
	-- How many of a thousand ticks have something happen to a building.
	stir: number,
	checks: boolean?,
	blocks: { any }?,
	before: ((tick: number) -> ())?,
}

local function pick(rand: any, from: { any }): any
	return from[rand:randomInt(#from - 1) + 1]
end

local function items(rand: any): any
	return Vars.content:item(pick(rand, ITEMS))
end

-- Lines of stacks, each with what gives to it and what it ends in.
local function lay(rand: any): { any }
	local blocks: { any }, taken = { { block = "core-shard", x = 3, y = 3, team = "sharded" } }, {}
	local function put(block: string, x: number, y: number, rotation: number): boolean
		local far = if block == "container" then 1 else 0
		for tx = x, x + far do
			for ty = y, y + far do
				local inside = tx > 0 and ty > 0 and tx < WIDTH - 1 and ty < HEIGHT - 1
				if not inside or (tx < 6 and ty < 6) or taken[ty * WIDTH + tx] then
					return false
				end
			end
		end
		for tx = x, x + far do
			for ty = y, y + far do
				taken[ty * WIDTH + tx] = true
			end
		end
		table.insert(blocks, { block = block, x = x, y = y, rotation = rotation, team = "sharded" })
		return true
	end
	for _ = 1, 16 do
		local x, y, rotation = rand:randomInt(WIDTH - 1), rand:randomInt(HEIGHT - 1), rand:randomInt(3)
		local kind = if rand:randomInt(2) == 0 then "surge-conveyor" else "plastanium-conveyor"
		local feed = pick(rand, FEEDS)
		put("item-source", x, y, 0)
		local function ahead()
			x += if rotation == 0 then 1 elseif rotation == 2 then -1 else 0
			y += if rotation == 1 then 1 elseif rotation == 3 then -1 else 0
		end
		if feed ~= "item-source" then
			for _ = 1, 1 + rand:randomInt(2) do
				ahead()
				put(if feed == "bridge" then "bridge-conveyor" else feed, x, y, rotation)
			end
		end
		local laid = true
		for at = 1, 2 + rand:randomInt(9) do
			if at > 2 and rand:randomInt(6) == 0 then
				rotation = (rotation + (if rand:randomInt(1) == 0 then 1 else 3)) % 4
			end
			ahead()
			laid = put(kind, x, y, rotation)
			if not laid then
				break
			end
			if rand:randomInt(8) == 0 then
				-- power, or another that gives
				put(
					if kind == "surge-conveyor" then "power-source" else "item-source",
					x - 1,
					y - 1 + rand:randomInt(2),
					0
				)
			end
		end
		local last = pick(rand, ENDS)
		if laid and last ~= "core" and last ~= "nothing" then
			for _ = 1, 1 + rand:randomInt(3) do
				ahead()
				put(last, x, y, rotation)
			end
		end
	end
	return blocks
end

-- Something that changes what a building does, from outside.
local function stir(rand: any)
	local tile = Vars.world:tile(1 + rand:randomInt(WIDTH - 3), 1 + rand:randomInt(HEIGHT - 3))
	local build, what = tile.build, rand:randomInt(11)
	if build == nil or build.block.name == "core-shard" then
		if build == nil and what < 4 then
			local kind = pick(rand, { "plastanium-conveyor", "surge-conveyor", "junction" })
			tile:setBlock(Vars.content:block(kind), Team.sharded, rand:randomInt(3))
		end
		return
	end
	if what <= 1 then
		build:applyBoost(1 + rand:randomInt(3) / 2, 5 + rand:randomInt(80))
	elseif what == 2 then
		build:applySlowdown(0.25 + rand:randomInt(2) / 4, 5 + rand:randomInt(60))
	elseif what == 3 then
		build:control(LAccess.enabled, rand:randomInt(1))
	elseif what == 4 then
		tile:remove()
	elseif what == 5 then
		build.rotation = (build.rotation + 1) % 4
		build:updateProximity()
		build:noSleep()
	elseif what <= 7 and build.items ~= nil then
		local item = items(rand)
		local amount = build:acceptStack(item, 1 + rand:randomInt(9), nil)
		if amount > 0 then
			build:handleStack(item, amount, nil)
		end
	elseif what <= 9 and build.items ~= nil then
		build:removeStack(build.items:first() or items(rand), 1 + rand:randomInt(9))
	elseif what == 10 and rand:randomInt(3) == 0 then
		build:changeTeam(Team.crux)
	elseif build.block.name == "item-source" then
		build:configured(nil, if rand:randomInt(2) == 0 then nil else items(rand))
	end
end

-- Everything of a building that an update here reads or writes. Whether it takes an item is asked before anything has it settled.
local function read(build: any): string
	local takes = ""
	if STACKS[build.block.name] then
		for _, near in build.proximity do
			for _, name in ITEMS do
				takes ..= if build:acceptItem(near, Vars.content:item(name)) then "y" else "n"
			end
		end
	end
	Idle.settled(build)
	local last = build.lastItem or build.current
	local held = if build.block.name == "junction" then table.concat(build.buffer.indexes, " ") else ""
	return `{build.block.name} {build.tile.x},{build.tile.y} {last and last.name} {build.items and build.items:total()} {held} link {rawget(
		build,
		"link"
	)} cools {rawget(build, "cooldown")} takes {takes} next {build.cdump} scale {build.timeScale} for {build.timeScaleDuration} power {build.power and build.power.status}`
end

local function play(options: Options, rests: boolean): ({ string }, number, any)
	local rand = Rand.new(options.seed)
	local world = Api.createWorld({
		map = { width = WIDTH, height = HEIGHT, blocks = options.blocks or lay(rand) } :: any,
		mode = "sandbox",
		planets = { "erekir", "serpulo" },
		seed = options.seed,
	} :: any)
	local lines: { string }, updates = {}, 0
	local checked: any = nil
	Idle.on = rests
	local ok, err = pcall(function()
		for _, build in Groups.build do
			if build.block.name == "item-source" then
				build:configured(nil, items(rand))
			elseif build.block.name == "container" then
				build.items:add(items(rand), 270 + rand:randomInt(30))
			end
			if COUNTED[build.block.name] and not options.checks then
				local update = build.update
				build.update = function(self: any)
					updates += 1
					update(self)
				end
			end
		end
		if options.checks then
			checked = check(function(path: string): any
				return (require :: any)("../../../../../" .. path)
			end)
		end
		local delta = 1
		Time.setDeltaProvider(function(): number
			return delta
		end)
		local due = 1
		for tick = 1, options.ticks do
			delta = options.delta(rand)
			if options.before ~= nil then
				options.before(tick)
			end
			for _ = 1, 3 do
				if rand:randomInt(999) < options.stir then
					stir(rand)
				end
			end
			world:step()
			if tick == due or tick == options.ticks then
				due += 1 + rand:randomInt(30)
				for _, build in Groups.build do
					table.insert(lines, `tick {tick}: {read(build)}`)
				end
				table.insert(lines, world:hash())
			end
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	Idle.on = true
	world:close()
	assert.truthy(ok, err)
	return lines, updates, checked
end

-- Plays it both ways. How many of the updates are left.
local function same(options: Options): number
	local all, before = play(options, false)
	local some, after = play(options, true)
	for i, was in all do
		assert.equal(some[i], was, `seed {options.seed}`)
	end
	assert.equal(#some, #all)
	return after / before
end

local function even(): number
	return 1
end

-- What a server's ticks are like when one now and then takes long.
local function uneven(rand: any): number
	return if rand:randomInt(30) == 0 then 1 + rand:randomInt(40) / 10 else 0.9 + rand:randomInt(20) / 100
end

local tests: { [string]: () -> () } = {
	["those that rest go as those that don't"] = function()
		local left = 0
		for seed = 1, 4 do
			left += same({ seed = seed, ticks = 300, delta = even, stir = 0 }) / 4
		end
		assert.truthy(left < 0.3, `{left} of the updates`)
	end,

	["whatever is done to them"] = function()
		for seed = 11, 17 do
			same({ seed = seed, ticks = 260, delta = even, stir = 300 })
		end
	end,

	["in ticks of any length"] = function()
		for seed = 21, 25 do
			same({ seed = seed, ticks = 260, delta = uneven, stir = 150 })
		end
	end,

	["each update that is passed over would have done what is made up for it"] = function()
		for seed = 41, 43 do
			local _, _, checked = play({ seed = seed, ticks = 200, delta = uneven, stir = 100, checks = true }, true)
			local _, at = next(checked.wrong)
			assert.truthy(at == nil, at and at.first)
			local count = checked.checked["plastanium-conveyor"] or 0
			assert.truthy(count > 500, `{count} updates checked`)
		end
	end,
}

return keep({ Idle, Vars }, tests)
