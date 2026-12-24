--!strict
-- Rodustry: original file (GPL-3.0).
-- The conveyors that are passed over (BeltRest.luau) are at every tick what they would be with all their updates, to the bit: worlds of
-- belts laid at random, whose buildings are boosted, slowed down, turned off, turned around, taken away, built over and
-- given items while ticks are of any length. Each is played with every update and then with those that rest, by the same
-- random numbers.
local assert = require("../../../../assert")
local check = require("../../../../../tools/bases/check")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local BeltRest: any = require("../../../../../src/core/world/blocks/distribution/BeltRest")
local Conveyor: any = require("../../../../../src/core/world/blocks/distribution/Conveyor")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Num = require("../../../../../src/core/java/Num")
local Rand: any = require("../../../../../src/core/arc/math/Rand")
local Seq: any = require("../../../../../src/core/arc/struct/Seq")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")

local WIDTH, HEIGHT = 24, 18
local BELTS = { "conveyor", "conveyor", "titanium-conveyor", "titanium-conveyor", "armored-conveyor" }
local OTHERS = { "router", "junction", "sorter", "overflow-gate", "container", "item-void", "bridge-conveyor", "duct" }
local ITEMS = { "copper", "lead", "sand", "coal" }

type Options = {
	seed: number,
	ticks: number,
	rests: boolean,
	-- How long a tick is.
	delta: (tick: number, rand: any) -> number,
	-- How many of a thousand ticks have something happen to a building.
	stir: number,
	checks: boolean?,
	-- One long line in place of the others.
	line: boolean?,
	-- What happens before each tick.
	before: ((tick: number, rand: any, updates: number) -> ())?,
}

local function pick(rand: any, from: { any }): any
	return from[rand:randomInt(#from - 1) + 1]
end

local function items(rand: any): any
	return Vars.content:item(pick(rand, ITEMS))
end

-- Lines that run on for a while and turn now and then, with sources at some and other blocks in their way.
local function lay(rand: any): { any }
	local blocks: { any }, taken = { { block = "core-shard", x = 3, y = 3, team = "sharded" } }, {}
	local function put(block: string, x: number, y: number, rotation: number): boolean
		local size = if block == "container" then 2 else 1
		for tx = x, x + size - 1 do
			for ty = y, y + size - 1 do
				if
					tx < 1
					or ty < 1
					or tx > WIDTH - 2
					or ty > HEIGHT - 2
					or (tx < 6 and ty < 6)
					or taken[ty * WIDTH + tx]
				then
					return false
				end
			end
		end
		for tx = x, x + size - 1 do
			for ty = y, y + size - 1 do
				taken[ty * WIDTH + tx] = true
			end
		end
		table.insert(blocks, { block = block, x = x, y = y, rotation = rotation, team = "sharded" })
		return true
	end
	for _ = 1, 22 do
		local x, y, rotation = rand:randomInt(WIDTH - 1), rand:randomInt(HEIGHT - 1), rand:randomInt(3)
		local belt = pick(rand, BELTS)
		put(if rand:randomInt(3) == 0 then "unloader" else "item-source", x, y, 0)
		for _ = 1, 4 + rand:randomInt(18) do
			if rand:randomInt(7) == 0 then
				rotation = (rotation + (if rand:randomInt(1) == 0 then 1 else 3)) % 4
			elseif rand:randomInt(9) == 0 then
				belt = pick(rand, BELTS)
			end
			x += if rotation == 0 then 1 elseif rotation == 2 then -1 else 0
			y += if rotation == 1 then 1 elseif rotation == 3 then -1 else 0
			if not put(if rand:randomInt(11) == 0 then pick(rand, OTHERS) else belt, x, y, rotation) then
				break
			end
		end
	end
	return blocks
end

-- Where a line's belts are, from its source to its end.
local function along(at: number): any
	return Vars.world:tile(6 + at % 16, 8 + at // 16)
end

-- Routers that something may take away, one that updates after them, the end of the line, and the line, whose last belts are the last to
-- have their turn.
local function line(rand: any): { any }
	local blocks: { any } = {}
	for x = 6, 21 do
		table.insert(blocks, { block = "router", x = x, y = 1 + x % 2 * 2, team = "sharded" })
	end
	table.insert(blocks, { block = "junction", x = 1, y = 14, team = "sharded" })
	table.insert(blocks, { block = "item-void", x = 22, y = 8, team = "sharded" })
	table.insert(blocks, { block = "item-source", x = 5, y = 8, team = "sharded" })
	local belt = pick(rand, BELTS)
	for at = 0, 15 do
		table.insert(blocks, { block = belt, x = 6 + at, y = 8, rotation = 0, team = "sharded" })
	end
	return blocks
end

-- Something that changes what a building does, from outside.
local function stir(rand: any, log: { string })
	local tile = Vars.world:tile(1 + rand:randomInt(WIDTH - 3), 1 + rand:randomInt(HEIGHT - 3))
	local build, what = tile.build, rand:randomInt(12)
	if build == nil or build.block.name == "core-shard" then
		if build == nil and what < 6 then
			tile:setBlock(Vars.content:block(pick(rand, BELTS)), Team.sharded, rand:randomInt(3))
		end
		return
	end
	local belt = Conveyor.instanceOf(build.block)
	if what == 0 or what == 1 then
		build:applyBoost(1 + rand:randomInt(3) / 2, 5 + rand:randomInt(80))
	elseif what == 2 then
		build:applySlowdown(0.25 + rand:randomInt(2) / 4, 5 + rand:randomInt(60))
	elseif what == 3 then
		build:control(LAccess.enabled, rand:randomInt(1))
	elseif what == 4 then
		tile:remove()
	elseif what == 5 and belt then
		-- as ConstructBlock has it when one is built over another
		local prev = Seq.with(build)
		tile:setBlock(Vars.content:block(pick(rand, BELTS)), Team.sharded, build.rotation)
		tile.build:overwrote(prev)
	elseif what == 6 then
		build.rotation = (build.rotation + 1) % 4
		build:updateProximity()
		build:noSleep()
	elseif what == 7 and build.items ~= nil then
		local item = items(rand)
		local amount = build:acceptStack(item, 1 + rand:randomInt(3), nil)
		if amount > 0 then
			build:handleStack(item, amount, nil)
		end
	elseif what == 8 and build.items ~= nil then
		build:removeStack(items(rand), 1 + rand:randomInt(2))
	elseif what == 9 and rand:randomInt(4) == 0 then
		build:changeTeam(Team.crux)
	elseif what == 10 and belt then
		local pushed = { x = build.x + 1, y = build.y - 2 }
		pushed.impulse = function(_: any, x: number, y: number)
			table.insert(log, `pushes {x} {y}`)
		end
		build:unitOn(pushed)
	elseif what == 11 and belt then
		table.insert(log, `{build:sense(LAccess.progress)} {build:shouldAmbientSound()}`)
	elseif what == 12 and belt then
		build:setProp(items(rand), rand:randomInt(3))
	end
end

local function bits(values: { number }, count: number): string
	local out = {}
	for i = 1, count do
		out[i] = tostring(Num.floatToIntBits(values[i]))
	end
	return table.concat(out, ",")
end

-- Everything of a belt that an update reads or writes.
local function read(build: any): string
	Idle.settled(build)
	local ids = {}
	for i = 1, build.len do
		ids[i] = build.ids[i].name
	end
	return `{build.block.name} {build.tile.x},{build.tile.y} {table.concat(ids, " ")} at {bits(build.ys, build.len)} beside {bits(
		build.xs,
		build.len
	)} last {build.minitem} mid {build.mid} heat {build.clogHeat} sleeps {build.sleepTime} {build.sleeping} scale {build.timeScale} for {build.timeScaleDuration}`
end

local function play(options: Options): ({ string }, number, any)
	local rand = Rand.new(options.seed)
	local world = Api.createWorld({
		map = { width = WIDTH, height = HEIGHT, blocks = if options.line then line(rand) else lay(rand) } :: any,
		mode = "sandbox",
		seed = options.seed,
	})
	local lines: { string }, updates = {}, 0
	local update = Conveyor.ConveyorBuild.updateTile
	Conveyor.ConveyorBuild.updateTile = function(self: any)
		updates += 1
		update(self)
	end
	local checked: any = nil
	Idle.on = options.rests
	local ok, err = pcall(function()
		for _, build in Groups.build do
			if build.block.name == "item-source" then
				build:configured(nil, items(rand))
			elseif build.block.name == "container" then
				build.items:add(items(rand), 50 + rand:randomInt(250))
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
		-- They are read now and then, since that alone has them settled.
		local due = 1
		for tick = 1, options.ticks do
			delta = options.delta(tick, rand)
			if options.before ~= nil then
				options.before(tick, rand, updates)
			end
			for _ = 1, 3 do
				if rand:randomInt(999) < options.stir then
					stir(rand, lines)
				end
			end
			world:step()
			if tick == due or tick == options.ticks then
				due += 1 + rand:randomInt(30)
				for _, build in Groups.build do
					table.insert(
						lines,
						if Conveyor.instanceOf(build.block)
							then `tick {tick}: {read(build)}`
							else `tick {tick}: {build.block.name} {build.items and build.items:total()}`
					)
				end
				table.insert(lines, world:hash())
			end
		end
	end)
	Conveyor.ConveyorBuild.updateTile = update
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
	options.rests = false
	local all, before = play(options)
	options.rests = true
	local some, after = play(options)
	for i, was in all do
		assert.equal(some[i], was, `seed {options.seed}`)
	end
	assert.equal(#some, #all)
	return after / before
end

local function even(): number
	return 1
end

-- What a client's frames are like, with one now and then that takes long.
local function uneven(_: number, rand: any): number
	return if rand:randomInt(30) == 0 then 1 + rand:randomInt(40) / 10 else 0.9 + rand:randomInt(20) / 100
end

local tests: { [string]: () -> () } = {
	["belts that rest go as those that don't, and most of their updates are passed over"] = function()
		local left = 0
		for seed = 1, 4 do
			left += same({ seed = seed, ticks = 260, rests = true, delta = even, stir = 0 }) / 4
		end
		assert.truthy(left < 0.35, `{left} of the updates`)
	end,

	["whatever is done to them"] = function()
		for seed = 11, 16 do
			same({ seed = seed, ticks = 240, rests = true, delta = even, stir = 300 })
		end
	end,

	["a full line that is meddled with all the time"] = function()
		for seed = 51, 56 do
			same({
				seed = seed,
				ticks = 300,
				rests = true,
				line = true,
				delta = if seed < 54 then even else uneven,
				stir = 0,
				before = function(tick: number, rand: any)
					if tick % 60 == 0 then
						-- those that were turned off
						for at = 0, 15 do
							along(at).build:control(LAccess.enabled, 1)
						end
					end
					local build, what = along(rand:randomInt(15)).build, rand:randomInt(40)
					if what < 4 then
						local item = items(rand)
						local amount = build:acceptStack(item, 1 + what % 2, nil)
						if amount > 0 then
							build:handleStack(item, amount, nil)
						end
					elseif what == 5 then
						build:removeStack(build.ids[1] or items(rand), 1)
					elseif what < 8 then
						build:control(LAccess.enabled, 0)
					elseif what == 9 then
						build:applyBoost(1.5, 40)
					elseif what == 10 then
						build:applySlowdown(0.5, 9)
					end
				end,
			})
		end
	end,

	-- The last in the group takes the place of one that leaves. If that had its turn already, the last has none in this tick.
	["one that loses its turn, as something before it leaves while they are updated"] = function()
		for seed = 61, 64 do
			same({
				seed = seed,
				ticks = 260,
				rests = true,
				line = true,
				delta = even,
				stir = 0,
				before = function(tick: number)
					local junction = Vars.world:tile(1, 14).build
					junction.idleFor = function(): number
						return 0
					end
					junction.updateTile = function()
						if tick > 90 and tick % 11 == 0 then
							local x = 5 + tick // 11 - 7
							local tile = Vars.world:tile(x, 1 + x % 2 * 2)
							if tile ~= nil and tile.build ~= nil then
								tile:remove()
							end
						end
					end
				end,
			})
		end
	end,

	["in ticks of any length"] = function()
		for seed = 21, 23 do
			same({ seed = seed, ticks = 240, rests = true, delta = uneven, stir = 0 })
			same({ seed = seed + 10, ticks = 240, rests = true, delta = uneven, stir = 200 })
		end
	end,

	["one that has backed up isn't updated for a boost, and only now and then by the net under a forgotten wake"] = function()
		local ticks, full = 1200, 600
		local first, last, size = 0, 0, 0
		same({
			seed = 63,
			ticks = ticks,
			rests = true,
			line = true,
			delta = even,
			stir = 0,
			before = function(tick: number, _: any, updates: number)
				if tick == 1 then
					Vars.world:tile(22, 8):remove()
				elseif tick == full then
					first = updates
				elseif tick == ticks then
					last, size = updates, Groups.build:size()
				elseif tick > full and tick % 50 == 0 then
					for at = 0, 15 do
						along(at).build:applyBoost(1.5, 30)
					end
				end
			end,
		})
		-- What the second time leaves, which is the one that rests. In a world as small as this the net has one of them asked in
		-- each tick.
		local rounds = math.ceil((ticks - full) / size)
		assert.truthy(last > first, "nobody was asked")
		assert.truthy(last - first <= 16 * rounds, `{last - first} updates of 16 belts in {rounds} rounds`)
	end,

	["each update that is passed over would have done what is made up for it"] = function()
		for seed = 41, 42 do
			local _, _, checked =
				play({ seed = seed, ticks = 200, rests = true, delta = uneven, stir = 100, checks = true })
			local count = 0
			for _, updates in checked.checked do
				count += updates
			end
			local _, at = next(checked.wrong)
			assert.truthy(at == nil, at and at.first)
			assert.truthy(count > 1000, `{count} updates checked`)
		end
	end,
}

assert.truthy(BeltRest.FREE)
return keep({ Idle, Vars, Conveyor.ConveyorBuild }, tests)
