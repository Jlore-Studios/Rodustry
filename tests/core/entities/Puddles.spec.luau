--!strict
-- Rodustry: original file (GPL-3.0).
-- Fires, Puddles, FireComp, PuddleComp and CellLiquid's spread (src/core/entities, src/core/type/CellLiquid.luau): random
-- worlds of floors, walls and units, liquids poured and fires lit on them, replayed from Java's (bullets-spill.json) with
-- every puddle and fire compared to the bit after each step.

local assert = require("../../assert")
local bullets = require("../../bullets")
local Attribute = require("../../../src/core/world/meta/Attribute")
local Bullets = require("../../../src/core/content/Bullets")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Fire = require("../../../src/core/entities/Fire")
local Fires = require("../../../src/core/entities/Fires")
local Fx = require("../../../src/core/content/Fx")
local Groups = require("../../../src/core/gen/Groups")
local Liquids = require("../../../src/core/content/Liquids")
local LiquidModule = require("../../../src/core/world/modules/LiquidModule")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Pools = require("../../../src/core/arc/util/pooling/Pools")
local Puddle = require("../../../src/core/entities/Puddle")
local Puddle: any = require("../../../src/core/entities/Puddle")
local Puddles = require("../../../src/core/entities/Puddles")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local float, bits, bit = bullets.float, bullets.bits, bullets.bit
local f32 = Num.f32
local Trigger = EventType.Trigger

local function spills(): { any }
	local out: { any } = {}
	for _, tile in Vars.world.tiles do
		local p = Puddles.get(tile)
		if p ~= nil then
			table.insert(out, {
				tile:array(),
				p.liquid.id,
				bits(p.x),
				bits(p.y),
				bits(p.amount),
				bit(p:isAdded()),
				bits(p.accepting),
				bits(p.updateTime),
				bits(p.lastRipple),
				bits(p.effectTime),
			})
		end
		local f = Fires.get(tile)
		if f ~= nil then
			table.insert(out, {
				1000 + tile:array(),
				bits(f.time),
				bits(f.lifetime),
				bits(f.damageTimer),
				bits(f.spreadTimer),
				bits(f.fireballTimer),
				bits(f.puddleFlammability),
				bits(f.warmup),
				bits(f.animation),
			})
		end
	end
	return out
end

local function start(case: any)
	bullets.emptyWorld(6, 5)
	Pools.get(Fire, Fire.new):clear()
	Pools.get(Puddle, Puddle.new):clear()
	Vars.state.rules.env = case.env
	Vars.state.rules.fire = case.fire
	Vars.state.envAttrs:set(Attribute.water, float(case.water))
	local tiles = {}
	for i, row in case.tiles do
		local x, y = (i - 1) % 6, Num.idiv(i - 1, 6)
		local water = float(row[3])
		local tile = bullets.setTile(x, y, row[1], if water >= 0 then "copper-wall" else row[2])
		tiles[tile] = true
		if water >= 0 then
			-- how a building burns is the world lane's, so both sides are told
			local burn = float(row[4])
			function tile.getFlammability(_: any): number
				return burn
			end
			local build = bullets.addBuild(Vars.content:block("copper-wall"), Team.sharded, x, y, 1000)
			if water > 0 then
				build.liquids = LiquidModule.new()
				build.liquids:add(Liquids.water, water)
			end
		end
	end
	for tile in tiles do
		-- walking to a tile's neighbors is the world lane's
		function tile.nearby(self: any, to: any): any
			return Vars.world:tile(self.x + to.x, self.y + to.y)
		end
	end
	for _, row in case.units do
		bullets.addUnit(
			Vars.content:unit("dagger"),
			Team.get(row[1]),
			float(row[2]),
			float(row[3]),
			float(row[4]),
			8,
			5000
		)
	end
	Groups.unit:updatePhysics()
	bullets.updateTeams()
end

local function step(op: any): number
	local tiles = Vars.world.tiles
	local tile, source = tiles:geti(op[2]), tiles:geti(op[3])
	local liquid = Vars.content:liquids():get(op[4])
	local kind, amount, initial, cap = op[1], float(op[5]), op[6] == 1, op[7] == 1
	if kind <= 1 then
		Puddles.deposit(tile, source, liquid, amount, initial, cap)
	elseif kind == 2 then
		Puddles.deposit(tile, source, liquid, amount)
	elseif kind == 3 then
		Puddles.deposit(tile, liquid, amount)
	elseif kind == 4 then
		Fires.create(tile)
	elseif kind == 5 then
		Fires.extinguish(tile, f32(amount * 20))
		return bit(Fires.has(tile.x, tile.y))
	elseif kind == 6 then
		return bit(Puddles.hasLiquid(tile, liquid))
	else
		Time.delta = float(op[8])
		for _ = 1, 5 do
			Groups.updatePooling()
			Time.time = f32(Time.time + Time.delta)
			-- a unit isn't in this group, so it holds only the fires and puddles
			Groups.all:update()
		end
	end
	return 0
end

local listening = false

return {
	["liquids poured and fires lit do what Java's do, step by step"] = bullets.headless(function()
		if not listening then
			listening = true
			for _, trigger in { Trigger.fireCreate, Trigger.fireExtinguish, Trigger.neoplasmReact } do
				Events.run(trigger, function()
					bullets.log("trigger", trigger.ordinal)
				end)
			end
		end
		function Bullets.fireball.createNet(_: any, team: any, ...: number)
			local row: { any } = { "fireball", team.id }
			for _, value in { ... } do
				table.insert(row, bits(value))
			end
			bullets.log(table.unpack(row))
		end
		function Bullets.spaceLiquid.create(_: any, owner: any, team: any, ...: any)
			assert.equal(owner, nil)
			local values = { ... }
			local row: { any } = { "spaceLiquid", team.id }
			for i = 1, 6 do
				table.insert(row, bits(values[i]))
			end
			table.insert(row, values[7].id)
			bullets.log(table.unpack(row))
		end
		-- what earlier tests left to free would draw on the random source as it is reset
		Groups.updatePooling()
		for c, case in bullets.vectors("spill") do
			start(case)
			Mathf.rand:setSeed(c - 1)
			for i, op in case.ops do
				local label = `case {c}, step {i} (kind {op[1]})`
				Time.time = float(op[9])
				local result = step(op)
				assert.equal(result, float(op[10]), `{label}: the answer`)
				assert.equal(bullets.takeLog(), op[11], `{label}: what happened`)
				assert.equal(spills(), op[12], `{label}: the puddles and fires`)
				assert.equal(bullets.state(), op[13], `{label}: the units and buildings`)
			end
			assert.equal(bits(Mathf.random()), case.rand, `case {c}: the random numbers drawn`)
		end
	end),

	["they show what Java's do"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local tile, other = Vars.world:tile(1, 1), Vars.world:tile(2, 1)
		local FX = { "steam", "ripple", "vapor", "fireRemove", "none" }
		local function shows(run: () -> ()): { any }
			return bullets.shown(FX, run)
		end
		local function clear()
			for _, at in { tile, other } do
				Puddles.remove(at)
				Fires.remove(at)
			end
		end

		-- hot meets cold: steam between the two tiles, and the puddle shrinks
		Puddles.deposit(tile, Liquids.slag, 60)
		assert.equal(
			shows(function()
				Puddles.deposit(tile, other, Liquids.cryofluid, 50)
			end),
			{ { "steam", 12, 8 } } :: { any }
		)
		assert.equal(Puddles.get(tile).amount, 55)
		clear()
		Puddles.deposit(tile, Liquids.cryofluid, 60)
		assert.equal(
			shows(function()
				Puddles.deposit(tile, other, Liquids.slag, 50)
			end),
			{ { "steam", 12, 8 } } :: { any }
		)
		assert.equal(Puddles.get(tile).amount, 25)
		clear()

		-- a full enough puddle ripples when more is poured, once in 40 ticks
		Puddles.deposit(tile, Liquids.water, 35)
		local puddle = Puddles.get(tile)
		puddle.lastRipple = 10
		local function pour(): { any }
			return shows(function()
				Puddles.deposit(tile, other, Liquids.water, 1)
			end)
		end
		Time.time = 49
		assert.equal(pour(), {})
		Time.time = 50
		assert.equal(pour(), { { "ripple", 12, 8, 1, Liquids.water.color } } :: { any })
		assert.equal(puddle.lastRipple, 50)
		assert.equal(pour(), {})
		Time.time = 500
		puddle.amount = 34
		assert.equal(pour(), {})
		assert.equal(puddle.lastRipple, 50)

		-- on a floor of another liquid, the floor ripples
		local pool = bullets.setTile(3, 3, "shallow-water", "air")
		Puddles.deposit(pool, Liquids.oil, 20)
		assert.equal(Puddles.get(pool).liquid, Liquids.oil)
		Puddles.get(pool).lastRipple = 460
		local function onPool(): { any }
			return shows(function()
				Puddles.deposit(pool, Liquids.cryofluid, 1)
			end)
		end
		assert.equal(onPool(), { { "ripple", 24, 24, 1, Liquids.water.color } } :: { any })
		assert.equal(Puddles.get(pool).lastRipple, 500)
		assert.equal(onPool(), {})
		clear()

		-- what boils here leaves a vapor, now and then, and no puddle
		Mathf.rand:setSeed(1)
		local gas = shows(function()
			for _ = 1, 400 do
				Puddles.deposit(tile, other, Liquids.hydrogen, 5)
			end
		end)
		assert.truthy(#gas > 40 and #gas < 90, `{#gas} of 400`)
		assert.equal(gas[1], { "vapor", 12, 8, Liquids.hydrogen.gasColor } :: { any })
		assert.equal(Puddles.get(tile), nil)

		-- a fire put out steams, and one that goes shows it
		Fires.create(tile)
		local fire = Fires.get(tile)
		assert.equal(
			shows(function()
				Fires.extinguish(tile, 5)
			end),
			{ { "steam", fire } } :: { any }
		)
		assert.equal(fire.time, 5)
		fire.animation = 7
		assert.equal(
			shows(function()
				fire:remove()
			end),
			{ { "fireRemove", 8, 8, 7 } } :: { any }
		)
		assert.equal(Fires.get(tile), nil)
	end),

	["a puddle ripples under what moves in it, and wets it"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local tile = Vars.world:tile(1, 1)
		local dagger, atrax = Vars.content:unit("dagger"), Vars.content:unit("atrax")
		local moving = bullets.addUnit(dagger, Team.crux, 9, 8, 0, 8, 100)
		moving.vel:set(1, 0)
		bullets.addUnit(dagger, Team.crux, 8, 9, 0, 8, 100)
		local slow = bullets.addUnit(dagger, Team.crux, 7, 9, 0, 8, 100)
		slow.vel:set(0, f32(0.1))
		local flying = bullets.addUnit(dagger, Team.crux, 8, 8, 1, 8, 100)
		local hovering = bullets.addUnit(atrax, Team.crux, 8, 8, 0, 8, 100)
		local far = bullets.addUnit(dagger, Team.crux, 17.5, 8, 0, 8, 100)
		Groups.unit:updatePhysics()
		bullets.updateTeams()
		Puddles.deposit(tile, Liquids.water, 60)
		local puddle = Puddles.get(tile)
		Time.delta = 1
		atrax.hovering = true
		assert.equal(
			bullets.shown({ "ripple" }, function()
				puddle:update()
			end),
			{ { "ripple", 9, 8, dagger.rippleScale, Liquids.water.color } } :: { any }
		)
		for i, unit in bullets.units do
			local wet = unit ~= flying and unit ~= hovering and unit ~= far
			assert.equal(unit:hasEffect(Liquids.water.effect), wet, `unit {i}`)
		end
		assert.equal(moving:getDuration(Liquids.water.effect), 120)
		assert.equal(puddle.updateTime, 39)
	end),

	["a client's puddle shows its particles, and its fire waits for its sound"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local tile = Vars.world:tile(1, 1)
		Puddles.deposit(tile, Liquids.slag, 20)
		local puddle = Puddles.get(tile)
		-- no liquid of the base game has one
		local particle: any = {}
		Liquids.slag.particleEffect = particle
		local shown: { any } = {}
		particle.at = function(_: any, x: number, y: number)
			table.insert(shown, { x, y })
		end
		Time.delta = 2
		puddle.effectTime = f32(Liquids.slag.particleSpacing - 2)
		puddle:update()
		assert.equal(#shown, 0)
		Vars.headless = false
		local ok, err = pcall(function()
			Mathf.rand:setSeed(3)
			puddle:update()
			assert.equal(#shown, 1)
			-- over 4 units once it is deep enough to spread, less before
			local size = f32(f32(puddle.amount / f32(70 / 1.5)) * 4)
			Mathf.rand:setSeed(3)
			local x = f32(8 + Mathf.range(size))
			assert.equal(shown[1], { x, f32(8 + Mathf.range(size)) })
			assert.equal(puddle.effectTime, 0)
			puddle:update()
			assert.equal(puddle.effectTime, 2)
			assert.equal(#shown, 1)
		end)
		Liquids.slag.particleEffect = Fx.none
		Vars.headless = true
		assert.truthy(ok, err)

		Fires.create(tile)
		local fire = Fires.get(tile)
		Vars.headless = false
		assert.errors(function()
			fire:update()
		end, "not yet ported (sounds)")
		assert.errors(function()
			fire:draw()
		end, "not yet ported (rendering)")
		assert.errors(function()
			puddle:draw()
		end, "not yet ported (rendering)")
		Vars.headless = true
		assert.equal({ fire:clipSize(), puddle:clipSize() }, { 25, 50 })
	end),

	["a fire goes once it has no tile, or has burned out"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		for _, spoil in
			{
				function(fire: any)
					fire.tile = nil
				end,
				function(fire: any)
					fire.lifetime = 0 / 0
				end,
				function(fire: any)
					fire.time = 999
				end,
			}
		do
			Fires.create(Vars.world:tile(1, 1))
			local fire = Fires.get(1, 1)
			spoil(fire)
			fire.damageTimer = 0
			fire:update()
			assert.truthy(not fire:isAdded())
			assert.equal(fire.damageTimer, 0)
			Fires.remove(Vars.world:tile(1, 1))
		end
	end),

	["a puddle another took the place of leaves its groups, and isn't freed"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local tile = Vars.world:tile(1, 1)
		assert.equal(Puddle.create().amount, 0)
		Puddles.deposit(tile, Liquids.water, 20)
		local first = Puddles.get(tile)
		Puddles.remove(tile)
		Puddles.deposit(tile, Liquids.oil, 20)
		local second = Puddles.get(tile)
		assert.truthy(first ~= second)
		assert.equal({ Groups.all:size(), Groups.draw:size() }, { 2, 2 })
		first:update()
		assert.equal({ Groups.all:size(), Groups.draw:size() }, { 1, 1 })
		assert.equal(first:isAdded(), false)
		assert.equal(Puddles.get(tile), second)
		-- it keeps its liquid: a freed one would be reset
		Groups.updatePooling()
		assert.equal(first.liquid, Liquids.water)
	end),

	["they are found, kept and dropped by tile"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local tile = Vars.world:tile(1, 1)
		assert.equal(Fires.get(nil), nil)
		assert.equal(Fires.get(4, 0), nil)
		assert.equal(Fires.has(4, 0), false)
		assert.equal(Fires.has(1, 1), false)
		Fires.extinguish(nil, 5)
		Fires.extinguish(tile, 5)
		Fires.remove(nil)
		Fires.create(tile)
		local fire = Fires.get(1, 1)
		assert.equal(fire, Fires.get(tile))
		assert.equal({ fire.x, fire.y, fire.lifetime }, { 8, 8, 1000 })
		assert.equal(Fires.has(1, 1), true)
		-- a fire that has burned out doesn't count
		fire.time = 1000
		assert.equal(Fires.has(1, 1), false)
		-- a second one there only starts it over
		fire.lifetime = 5
		Fires.create(tile)
		assert.equal(Fires.get(tile), fire)
		assert.equal({ fire.time, fire.lifetime }, { 0, 1000 })
		-- loading and syncing put it back on its tile, if it has one
		Fires.remove(tile)
		assert.equal(Fires.get(tile), nil)
		fire:afterRead()
		assert.equal(Fires.get(tile), fire)
		Fires.remove(tile)
		fire:afterSync()
		assert.equal(Fires.get(tile), fire)
		fire.tile = Vars.world:tile(2, 2)
		assert.equal(Fires.has(1, 1), false)
		fire.tile = nil
		assert.equal(Fires.has(1, 1), false)
		fire:afterSync()

		assert.equal(Puddles.get(nil), nil)
		assert.equal(Puddles.hasLiquid(nil, Liquids.water), false)
		Puddles.remove(nil)
		Puddles.deposit(nil, tile, Liquids.water, 5)
		Puddles.deposit(tile, Liquids.water, 5)
		local puddle = Puddles.get(tile)
		assert.equal(puddle:getFlammability(), 0)
		assert.equal(Puddles.hasLiquid(tile, Liquids.water), true)
		assert.equal(Puddles.hasLiquid(tile, Liquids.oil), false)
		puddle.amount = 0.5
		assert.equal(Puddles.hasLiquid(tile, Liquids.water), true)
		puddle.amount = 0.25
		assert.equal(Puddles.hasLiquid(tile, Liquids.water), false)
		Puddles.remove(tile)
		puddle:afterSync()
		assert.equal(Puddles.get(tile), puddle)
		Puddles.remove(tile)
		puddle:afterRead()
		assert.equal(Puddles.get(tile), puddle)
		Puddles.remove(tile)
		puddle.liquid = nil
		puddle:afterSync()
		assert.equal(Puddles.get(tile), nil)
		-- without a liquid it goes
		assert.truthy(puddle:isAdded())
		puddle:update()
		assert.truthy(not puddle:isAdded())
	end),

	["a client makes neither"] = bullets.headless(function()
		bullets.emptyWorld(4, 4)
		local tile = Vars.world:tile(1, 1)
		Fires.create(tile)
		local fire = Fires.get(tile)
		local client = rawget(Vars.net :: any, "client");
		(Vars.net :: any).client = function(): boolean
			return true
		end
		local ok, err = pcall(function()
			Puddles.deposit(tile, Liquids.water, 5)
			assert.equal(Puddles.get(tile), nil)
			Fires.create(Vars.world:tile(2, 2))
			assert.equal(Fires.get(2, 2), nil)
			-- a fire only gets older
			fire.time = 500
			fire.damageTimer = 0
			fire:update()
			-- once as a fire, once as a timed entity
			assert.equal({ fire.time, fire.damageTimer }, { 502, 0 })
			assert.truthy(fire:isAdded())
		end);
		(Vars.net :: any).client = client
		assert.truthy(ok, err)
		fire:update()
		assert.equal(fire.damageTimer, 1)
	end),
}
