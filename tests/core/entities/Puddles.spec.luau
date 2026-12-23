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
local Groups = require("../../../src/core/gen/Groups")
local Liquids = require("../../../src/core/content/Liquids")
local LiquidModule = require("../../../src/core/world/modules/LiquidModule")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Pools = require("../../../src/core/arc/util/pooling/Pools")
local Puddle = require("../../../src/core/entities/Puddle")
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
			-- a building's flammability is the world lane's; Java's is 0 for a wall
			function tile.getFlammability(_: any): number
				return 0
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
		for c, case in bullets.vectors("spill") do
			start(case)
			Mathf.rand:setSeed(c - 1)
			for i, op in case.ops do
				local label = `case {c}, step {i} (kind {op[1]})`
				local result = step(op)
				assert.equal(result, float(op[9]), `{label}: the answer`)
				assert.equal(bullets.takeLog(), op[10], `{label}: what happened`)
				assert.equal(spills(), op[11], `{label}: the puddles and fires`)
				assert.equal(bullets.state(), op[12], `{label}: the units and buildings`)
			end
			assert.equal(bits(Mathf.random()), case.rand, `case {c}: the random numbers drawn`)
		end
	end),
}
