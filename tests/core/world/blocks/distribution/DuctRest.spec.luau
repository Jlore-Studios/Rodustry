--!strict
-- Rodustry: original file (GPL-3.0).
-- Ducts, duct routers, overflow ducts and routers that are passed over (DuctRest.luau, Router.luau) are at every tick what they would be
-- with all their updates, to the bit: worlds of them laid at random, which are boosted, slowed down, turned off, turned around, set to
-- another item, taken away and given items while ticks are of any length. Each is played with every update and then with those that rest.
local assert = require("../../../../assert")
local check = require("../../../../../tools/bases/check")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local DuctRouter: any = require("../../../../../src/core/world/blocks/distribution/DuctRouter")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Rand: any = require("../../../../../src/core/arc/math/Rand")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")

local WIDTH, HEIGHT = 24, 18
-- Those that this is about. A line is mostly of the first.
local KINDS = { "duct", "duct", "duct", "armored-duct", "duct-router", "overflow-duct", "underflow-duct", "router" }
local OTHERS = { "container", "item-void", "duct-bridge", "junction", "sorter", "overflow-gate", "conveyor" }
local ITEMS = { "beryllium", "tungsten", "sand" }

type Options = {
	seed: number,
	ticks: number,
	rests: boolean,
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

-- Lines that run on for a while and turn now and then, each from a source.
local function lay(rand: any): { any }
	local blocks: { any }, taken = { { block = "core-bastion", x = 3, y = 3, team = "malis" } }, {}
	local function put(block: string, x: number, y: number, rotation: number): boolean
		local far = if block == "container" then 1 else 0
		for tx = x, x + far do
			for ty = y, y + far do
				local inside = tx > 0 and ty > 0 and tx < WIDTH - 1 and ty < HEIGHT - 1
				if not inside or (tx < 7 and ty < 7) or taken[ty * WIDTH + tx] then
					return false
				end
			end
		end
		for tx = x, x + far do
			for ty = y, y + far do
				taken[ty * WIDTH + tx] = true
			end
		end
		table.insert(blocks, { block = block, x = x, y = y, rotation = rotation, team = "malis" })
		return true
	end
	for _ = 1, 20 do
		local x, y, rotation = rand:randomInt(WIDTH - 1), rand:randomInt(HEIGHT - 1), rand:randomInt(3)
		put("item-source", x, y, 0)
		for at = 1, 4 + rand:randomInt(18) do
			if rand:randomInt(7) == 0 then
				rotation = (rotation + (if rand:randomInt(1) == 0 then 1 else 3)) % 4
			end
			x += if rotation == 0 then 1 elseif rotation == 2 then -1 else 0
			y += if rotation == 1 then 1 elseif rotation == 3 then -1 else 0
			-- After a conveyor there are gaps between the items.
			local block = if at == 1 and rand:randomInt(1) == 0
				then "conveyor"
				elseif rand:randomInt(9) == 0 then pick(rand, OTHERS)
				elseif rand:randomInt(2) == 0 then pick(rand, KINDS)
				else "duct"
			if not put(block, x, y, rotation) then
				break
			end
		end
	end
	return blocks
end

-- Something that changes what a building does, from outside.
local function stir(rand: any)
	local tile = Vars.world:tile(1 + rand:randomInt(WIDTH - 3), 1 + rand:randomInt(HEIGHT - 3))
	local build, what = tile.build, rand:randomInt(11)
	if build == nil or build.block.name == "core-bastion" then
		if build == nil and what < 6 then
			tile:setBlock(Vars.content:block(pick(rand, KINDS)), Team.malis, rand:randomInt(3))
		end
		return
	end
	if what == 0 or what == 1 then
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
	elseif what == 6 and build.items ~= nil then
		local item = items(rand)
		local amount = build:acceptStack(item, 1 + rand:randomInt(3), nil)
		if amount > 0 then
			build:handleStack(item, amount, nil)
		end
	elseif what == 7 and build.block.name == "router" then
		-- as a rule's script may: one more than it takes
		build.items:add(items(rand), 2)
	elseif what == 7 and build.items ~= nil then
		build:removeStack(items(rand), 1)
	elseif what == 8 and rand:randomInt(3) == 0 then
		build:changeTeam(Team.crux)
	elseif what >= 9 then
		if DuctRouter.instanceOf(build.block) or build.block.name == "sorter" then
			build:configured(nil, if rand:randomInt(2) == 0 then nil else items(rand))
		end
	end
end

-- Everything of a building that an update here reads or writes.
local function read(build: any): string
	Idle.settled(build)
	local current = build.current or build.lastItem
	return `{build.block.name} {build.tile.x},{build.tile.y} {current and current.name} {build.items and build.items:total()} at {build.progressField} waits {rawget(
		build,
		"time"
	)} from {build.recDir} next {build.cdump} scale {build.timeScale} for {build.timeScaleDuration}`
end

local function play(options: Options): ({ string }, number, any)
	local rand = Rand.new(options.seed)
	local world = Api.createWorld({
		map = { width = WIDTH, height = HEIGHT, blocks = options.blocks or lay(rand) } :: any,
		mode = "sandbox",
		planets = { "erekir", "serpulo" },
		seed = options.seed,
	} :: any)
	local lines: { string }, updates = {}, 0
	local checked: any = nil
	Idle.on = options.rests
	local ok, err = pcall(function()
		for _, build in Groups.build do
			if build.block.name == "item-source" then
				build:configured(nil, items(rand))
			elseif build.block.name == "container" then
				build.items:add(items(rand), 290 + rand:randomInt(10))
			end
			if table.find(KINDS, build.block.name) ~= nil and not options.checks then
				local update = build.updateTile
				build.updateTile = function(self: any)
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
					if build.current ~= nil and build.next ~= nil and Idle.rests(build) then
						assert.truthy(build.progressField >= 0.75, "its item is drawn at the end")
					end
					-- asked before anything has it settled
					local progress = if build.current ~= nil then build:sense(LAccess.progress) else 0
					table.insert(lines, `tick {tick}: {progress} {read(build)}`)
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
local function uneven(rand: any): number
	return if rand:randomInt(30) == 0 then 1 + rand:randomInt(40) / 10 else 0.9 + rand:randomInt(20) / 100
end

local tests: { [string]: () -> () } = {
	["those that rest go as those that don't"] = function()
		local left = 0
		for seed = 1, 4 do
			left += same({ seed = seed, ticks = 260, rests = true, delta = even, stir = 0 }) / 4
		end
		assert.truthy(left < 0.7, `{left} of the updates`)
	end,

	["whatever is done to them"] = function()
		for seed = 11, 16 do
			same({ seed = seed, ticks = 240, rests = true, delta = even, stir = 300 })
		end
	end,

	["in ticks of any length"] = function()
		for seed = 21, 24 do
			same({ seed = seed, ticks = 240, rests = true, delta = uneven, stir = 150 })
		end
	end,

	["one of its three ways out opens, and shuts again"] = function()
		for seed, kind in { "duct-router", "overflow-duct", "underflow-duct", "router" } do
			local blocks: { any } = {
				{ block = "item-source", x = 8, y = 9, team = "malis" },
				{ block = "duct", x = 9, y = 9, rotation = 0, team = "malis" },
				{ block = kind, x = 10, y = 9, rotation = 0, team = "malis" },
			}
			-- Each is full of what comes: ahead, on the left and on the right.
			local ends = { { 11, 9 }, { 9, 10 }, { 10, 7 } }
			for _, at in ends do
				table.insert(blocks, { block = "container", x = at[1], y = at[2], team = "malis" })
			end
			local rested = 0
			same({
				seed = seed,
				ticks = 400,
				rests = true,
				delta = even,
				stir = 0,
				blocks = blocks,
				before = function(tick: number)
					if tick == 1 then
						for _, at in ends do
							for _, name in ITEMS do
								Vars.world:build(at[1], at[2]).items:set(Vars.content:item(name), 300)
							end
						end
					elseif tick % 60 == 0 and tick <= 360 then
						local router = Vars.world:build(10, 9)
						if Idle.rests(router) then
							rested += 1
						end
						local at = ends[tick // 60 % 3 + 1]
						Vars.world:build(at[1], at[2]).items:remove(router.current or router.lastItem, 3)
					end
				end,
			})
			assert.equal(rested, 6, `{kind} rests until then`)
		end
	end,

	["a router that a player takes has its unit kept up"] = function()
		local blocks: { any } = {
			{ block = "item-source", x = 8, y = 9, team = "malis" },
			{ block = "duct", x = 9, y = 9, team = "malis" },
			{ block = "router", x = 10, y = 9, team = "malis" },
		}
		local held: { any } = {}
		same({
			seed = 3,
			ticks = 200,
			rests = true,
			delta = even,
			stir = 0,
			blocks = blocks,
			before = function(tick: number)
				local router = Vars.world:build(10, 9)
				if tick == 100 then
					assert.equal(Idle.rests(router), Idle.on, "nobody takes its item")
					router:unit().isPlayer = function(): boolean
						return true
					end
					assert.truthy(not Idle.rests(router), "its unit is to be kept up")
				elseif tick == 110 then
					router.health = 11
				elseif tick == 120 then
					table.insert(held, router:unit().health)
					table.insert(held, router:unit().ammo)
				end
			end,
		})
		assert.equal(held[1], 11)
		assert.equal(held[2], 1)
		assert.equal(held[3], held[1], "its health")
		assert.equal(held[4], held[2], "its ammo")
	end,

	["each update that is passed over would have done what is made up for it"] = function()
		for seed = 41, 43 do
			local _, _, checked =
				play({ seed = seed, ticks = 200, rests = true, delta = uneven, stir = 100, checks = true })
			local _, at = next(checked.wrong)
			assert.truthy(at == nil, at and at.first)
			assert.truthy((checked.checked.duct or 0) > 500, `{checked.checked.duct} updates of ducts checked`)
		end
	end,
}

return keep({ Idle, Vars }, tests)
