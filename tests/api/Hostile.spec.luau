--!strict
-- Rodustry: original file (GPL-3.0).
-- A world whose players send what a changed client could (tests/hostile.luau): it goes on, nothing is thrown out of a tick
-- or an intent, and who has no part in it keeps what they have.

local Api = require("../../src/api") :: any
local Config = (require("../../src/core/net/Administration") :: any).Config
local ContentType = require("../../src/core/ctype/ContentType") :: any
local Core = require("../../src/core/arc/Core") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Log = require("../../src/core/arc/util/Log") :: any
local Rand = require("../../src/core/arc/math/Rand")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local assert = require("../assert")
local hostile = require("../hostile")
local keep = require("../keep")

local INTENTS_A_ROUND = 25

-- A world to be hostile in, which is closed after. What an intent or a handler of an event threw is logged, and fails.
local function hosting(options: any, play: (world: any) -> ())
	local err, errThrowable = Log.err, Log.errThrowable
	local thrown: { string } = {}
	Log.err = function(text: any, args: any)
		local all = { tostring(text) }
		if type(args) == "table" then
			for _, one in args do
				table.insert(all, tostring(one))
			end
		end
		table.insert(thrown, table.concat(all, " "))
	end
	Log.errThrowable = function(problem: any)
		table.insert(thrown, tostring(problem))
	end
	local world = Api.createWorld(options)
	-- So that what they ask for is looked at, and they aren't kicked for how often they do.
	Config.interactRateLimit:set(1000000)
	Config.interactRateKick:set(10000000)
	local ok, problem = xpcall(play :: any, debug.traceback, world)
	Log.err, Log.errThrowable = err, errThrowable
	world:close()
	if not ok then
		error(problem, 0)
	end
	assert.equal(thrown, {})
end

local function playerOf(id: string): any
	return Groups.player:find(function(player: any): boolean
		return player:uuid() == id
	end)
end

local function enter(world: any, id: string, team: string)
	assert.equal({ world:join({ id = id, name = `{id}'s name`, team = team, client = true }) }, { true })
	assert.equal({ world:apply(id, { type = "connectConfirm" }) }, { true })
end

-- What a team's buildings are, and what they hold. Groups.build has only those that update.
local function holdings(team: any): { string }
	local out = {}
	for _, build in team:data().buildings do
		local parts = { build.block.name, build.tile.x, build.tile.y, build.rotation } :: { any }
		if build.items ~= nil then
			for _, item in Vars.content:items() do
				table.insert(parts, build.items:get(item))
			end
		end
		local config = build:config()
		table.insert(parts, tostring(if type(config) == "table" then config.name else config))
		table.insert(out, table.concat(parts, " "))
	end
	table.sort(out)
	return out
end

-- Of each item, how many there are in the first team's buildings and in the units.
local function amounts(): { number }
	local out = {}
	for i, item in Vars.content:items() do
		local amount = 0
		for _, build in Team.sharded:data().buildings do
			amount += if build.items ~= nil then build.items:get(item) else 0
		end
		for _, unit in Groups.unit do
			amount += if unit.stack.amount > 0 and unit.stack.item == item then unit.stack.amount else 0
			for _, payload in unit.payloads or {} :: any do
				local build = payload.build
				amount += if build ~= nil and build.items ~= nil then build.items:get(item) else 0
			end
		end
		out[i] = amount
	end
	return out
end

local function goesOn(seed: number, rounds: number)
	local options = hostile.options(seed)
	for _, block in
		{
			{ block = "core-shard", x = 8, y = 190, team = "green" },
			{ block = "container", x = 12, y = 190, team = "green" },
			{ block = "sorter", x = 14, y = 190, team = "green" },
			{ block = "message", x = 15, y = 190, team = "green" },
			{ block = "switch", x = 16, y = 190, team = "green" },
			{ block = "conveyor", x = 17, y = 190, team = "green", rotation = 1 },
		} :: { any }
	do
		table.insert(options.map.blocks, block)
	end
	hosting(options, function(world)
		local rand = Rand.new(seed)
		-- Nobody can shoot it down, so that whatever happens to it is a fault.
		local rule = Vars.state.rules.teams:get(Team.green)
		rule.blockHealthMultiplier, rule.unitHealthMultiplier = 1e6, 1e6
		local source = hostile.new(rand, hostile.fill(rand))
		-- Aimed at as often as a tenth of all the rest.
		for _, x in { 8, 12, 14, 15, 16, 17 } do
			for _ = 1, #source.places // 60 do
				table.insert(source.places, { x = x, y = 190 })
			end
		end
		Vars.world:build(12, 190).items:add(Vars.content:getByName(ContentType.item, "copper"), 100)
		Vars.world:build(14, 190):configureAny(Vars.content:getByName(ContentType.item, "lead"))
		Vars.world:build(15, 190):configureAny("mine")
		enter(world, "bystander", "green")
		world:step(120)
		local bystander = playerOf("bystander")
		local unit, had = bystander.unit, holdings(Team.green)
		assert.equal(bystander:dead(), false)
		assert.equal(#had, 6)

		local names, came, taken = { "a", "b" }, 0, 0
		for i, name in names do
			enter(world, name, if i == 1 then "sharded" else "crux")
		end
		for _ = 1, rounds do
			for i, name in names do
				local player = playerOf(name)
				if player == nil then
					-- Kicked, for one that upstream kicks for.
					came += 1
					names[i] = `{string.sub(name, 1, 1)}{came}`
					enter(world, names[i], if i == 1 then "sharded" else "crux")
					continue
				end
				source:move(player)
				for each = 1, INTENTS_A_ROUND do
					local intent = source:intent(player)
					if each % 5 == 0 then
						intent = source:spoil(intent)
					end
					local ok, why = world:apply(name, intent)
					taken += if ok then 1 else 0
					assert.equal(type(ok), "boolean")
					assert.truthy(ok or type(why) == "string", intent.type)
				end
			end
			world:step(1 + rand:randomInt(12))
			for _, one in world:players() do
				world:packets(one.id)
			end
		end
		assert.truthy(taken > rounds * INTENTS_A_ROUND / 4, `{taken} were taken`)

		assert.truthy(playerOf("bystander") == bystander, "they are still there")
		assert.equal(
			{ bystander.name, bystander.team.name, bystander.admin, bystander:dead(), bystander.unit == unit } :: { any },
			{ "bystander's name", "green", false, false, true } :: { any }
		)
		assert.equal(holdings(Team.green), had)
		-- What is there can be saved, and is a world again.
		local saved = world:save()
		assert.truthy(buffer.len(saved) > 0)
		world:hash()
	end)
end

return keep({ Core, Vars }, {
	["a world goes on whatever its players send"] = function()
		goesOn(1, 40)
	end,

	["and one with other rules"] = function()
		goesOn(2, 40)
	end,

	["Tower Defense: what one player built stands, whatever the others send but votes"] = function()
		local options = { mode = "towerDefense", config = { firstWave = 100000000 }, seed = 1 }
		hosting(options, function(world)
			local rand = Rand.new(1)
			for _, id in { "a", "b", "c" } do
				assert.equal({ world:join({ id = id, name = id }) }, { true })
			end
			world:step(5)
			for _, item in Vars.content:items() do
				Team.sharded:core().items:set(item, 4000)
			end
			local plans: { any }, places = {}, {}
			for i, block in { "duo", "router", "copper-wall", "hail", "sorter", "container" } do
				plans[i] = { x = 13 + 2 * i, y = 9, block = block }
				places[i] = { x = 13 + 2 * i, y = 9 }
			end
			assert.equal({ world:apply("a", { type = "clientSnapshot", plans = plans, building = true }) }, { true })
			world:step(600)
			-- What could carry them off.
			for _, name in { "mega", "poly", "quad" } do
				Vars.content:getByName(ContentType.unit, name):spawn(Team.sharded, 160, 80)
			end
			local source, taken = hostile.new(rand, places), 0
			for _ = 1, 60 do
				for _, id in { "b", "c" } do
					local player = playerOf(id)
					source:move(player)
					for _ = 1, INTENTS_A_ROUND do
						taken += if world:apply(id, source:intent(player)) then 1 else 0
					end
					-- Something in the way of each, and one of them taken down.
					local wanted: { any } = {}
					for i, at in places do
						local block = ({ "hail", "salvo", "titanium-wall", "junction", "vault" })[1 + rand:randomInt(4)]
						wanted[i] = { x = at.x, y = at.y, block = block, rotation = 0 }
					end
					local at = places[1 + rand:randomInt(#places - 1)]
					wanted[1 + rand:randomInt(#places - 1)] = { x = at.x, y = at.y, breaking = true }
					world:apply(id, { type = "clientSnapshot", plans = wanted, building = true })
				end
				world:step(20)
			end
			assert.truthy(taken > 500, `{taken} were taken`)
			local left = {}
			for i, at in places do
				local build = Vars.world:build(at.x, at.y)
				left[i] = if build == nil then "nothing" else build.block.name
			end
			assert.equal(left, { "duo", "router", "copper-wall", "hail", "sorter", "container" })
		end)
	end,

	["nobody makes items by asking for them"] = function()
		local options = {
			map = {
				width = 60,
				height = 60,
				blocks = { { block = "core-shard", x = 10, y = 10 } },
			},
			rules = { canGameOver = false },
			seed = 5,
		}
		hosting(options, function(world)
			local rand = Rand.new(5)
			local places = { { x = 10, y = 10 } }
			for i, name in
				{ "container", "vault", "router", "duo", "ripple", "silicon-smelter", "battery", "mass-driver" }
			do
				local at = { x = 16 + 5 * (i % 4), y = 10 + 5 * (i // 4) }
				Vars.world:tile(at.x, at.y):setBlock(Vars.content:block(name), Team.sharded, 0)
				table.insert(places, at)
			end
			for _, item in Vars.content:items() do
				Vars.world:build(10, 10).items:set(item, 500)
			end
			enter(world, "a", "sharded")
			world:step(120)
			local player = playerOf("a")
			local source = hostile.new(rand, places)
			player:setUnit(Vars.content:getByName(ContentType.unit, "mega"):spawn(Team.sharded, 80, 80))
			world:step(1)
			local had, moved = amounts(), 0
			for round = 1, 300 do
				local at = places[1 + rand:randomInt(#places - 1)]
				player.unit:set(at.x * 8, at.y * 8)
				for _, name in
					{
						"requestItem",
						"transferInventory",
						"requestItem",
						"dropItem",
						"requestBuildPayload",
						"requestDropPayload",
					}
				do
					if world:apply("a", source:intent(player, name)) then
						moved += 1
					end
				end
				world:step(1)
				local have = amounts()
				for i, amount in have do
					if amount > had[i] then
						assert.equal(amount, had[i], `round {round}: {Vars.content:item(i - 1).name}`)
					end
				end
				had = have
			end
			assert.truthy(moved > 100, `{moved} were taken`)
		end)
	end,
})
