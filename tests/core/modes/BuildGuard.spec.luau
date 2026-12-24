--!strict
-- Rodustry: original file (GPL-3.0).
-- Who may build and take down what in Tower Defense (src/core/modes/BuildGuard.luau): a block is its builder's, unless
-- the players vote to open it, and each player begins only so many in a while. Asked through an Administration, as a
-- server asks.
local Administration = require("../../../src/core/net/Administration") :: any
local assert = require("../../assert")
local modegames = require("../../modegames")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Build = require("../../../src/core/world/Build") :: any
local BuildGuard = require("../../../src/core/modes/BuildGuard")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan") :: any
local ConstructBlock = require("../../../src/core/world/blocks/ConstructBlock") :: any
local ModeEvents = require("../../../src/core/modes/ModeEvents")
local Team = require("../../../src/core/game/Team") :: any
local TowerConfig = require("../../../src/core/modes/TowerConfig")
local TowerDefense = require("../../../src/core/modes/TowerDefense")
local TowerMaps = require("../../../src/core/modes/TowerMaps")
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any

local ActionType = Administration.ActionType
local heard = modegames.heard
local team = Team.sharded

local map: TowerMaps.TowerMap = {
	name = "Field",
	width = 40,
	height = 30,
	floor = "stone",
	path = { { 5, 5 }, { 34, 5 } },
	patches = {},
}

type Scene = {
	mode: TowerDefense.TowerDefense,
	guard: BuildGuard.BuildGuard,
	-- Whether the server lets a player do something at a tile, with a block if it places one.
	may: (who: any, type_: any, x: number, y: number, block: any?) -> boolean,
	-- Places a block, or takes one down, at once, by a unit of this player's (nil: a unit of nobody's).
	place: (who: any?, block: any, x: number, y: number) -> any,
	begin: (who: any?, block: any, x: number, y: number) -> any,
	takeDown: (who: any?, x: number, y: number) -> any,
}

local function unitOf(who: any?): any
	return {
		getPlayer = function()
			return who
		end,
		getControllerName = function()
			return if who == nil then nil else who.name
		end,
		plans = { size = 0 },
	}
end

local function scene(logic: any, names: { string }, changes: { [string]: any }?): (Scene, { any })
	local all: { [string]: any } = { firstWave = 1000000, core = "core-shard" }
	for field, value in changes or {} :: { [string]: any } do
		all[field] = value
	end
	local mode = TowerDefense.new(logic, TowerConfig.with(all), { map })
	mode:start()
	local players = {}
	for i, name in names do
		players[i] = modegames.player(name)
		mode:join(players[i])
	end
	local admins = Administration.new()
	admins.actionFilters:clear()
	admins:addActionFilter(function(action)
		return mode.guard:allow(action)
	end)

	local out = {} :: any
	out.mode, out.guard = mode, mode.guard
	function out.may(who: any, type_: any, x: number, y: number, block: any?): boolean
		return admins:allowAction(who, type_, Vars.world:tile(x, y), function(action: any)
			action.block = block
		end)
	end
	function out.begin(who: any?, block: any, x: number, y: number): any
		Build.beginPlace(unitOf(who), block, team, x, y, 0)
		return Vars.world:build(x, y)
	end
	function out.place(who: any?, block: any, x: number, y: number): any
		out.begin(who, block, x, y)
		ConstructBlock.constructed(Vars.world:tile(x, y), block, nil, 0, team, nil)
		return Vars.world:build(x, y)
	end
	function out.takeDown(who: any?, x: number, y: number): any
		Build.beginBreak(unitOf(who), team, x, y)
		return Vars.world:build(x, y)
	end
	return out, players
end

local function frames(logic: any, count: number)
	for _ = 1, count do
		logic:update()
	end
end

return modegames.games({
	["only a block's builder may take it down"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob" })
		s.place(p[1], Blocks.duo, 10, 15)
		assert.equal(
			{ s.may(p[1], ActionType.breakBlock, 10, 15), s.may(p[2], ActionType.breakBlock, 10, 15) },
			{ true, false }
		)
		-- By any of its tiles, and by lifting it.
		s.place(p[2], Blocks.lancer, 20, 15)
		assert.equal(
			{ s.may(p[1], ActionType.breakBlock, 21, 16), s.may(p[2], ActionType.breakBlock, 21, 16) },
			{ false, true }
		)
		assert.equal(
			{ s.may(p[1], ActionType.pickupBlock, 21, 16), s.may(p[2], ActionType.pickupBlock, 21, 16) },
			{ false, true }
		)
		assert.equal(s.may(p[1], ActionType.pickupBlock, 1, 20), true)
		-- One that is still going up, too.
		s.begin(p[1], Blocks.duo, 12, 15)
		assert.equal(
			{ s.may(p[1], ActionType.breakBlock, 12, 15), s.may(p[2], ActionType.breakBlock, 12, 15) },
			{ true, false }
		)
		-- Everything else about it is anyone's.
		for _, type_ in { ActionType.configure, ActionType.rotate, ActionType.depositItem, ActionType.withdrawItem } do
			assert.equal(s.may(p[2], type_, 10, 15), true)
		end
		assert.equal(s.guard:allow({ type = ActionType.respawn, player = p[2] }), true, "or about no tile")
	end,

	["nobody's block is nobody's to take down, and derelict is anyone's"] = function(logic)
		local s, p = scene(logic, { "Ann" })
		s.place(nil, Blocks.duo, 10, 15)
		assert.equal(s.may(p[1], ActionType.breakBlock, 10, 15), false)
		assert.equal(s.may(p[1], ActionType.breakBlock, 34, 5), false, "the core")
		Vars.world:build(10, 15):changeTeam(Team.derelict)
		assert.equal(s.may(p[1], ActionType.breakBlock, 10, 15), true)
	end,

	["another's block can't be replaced, but anyone may help build it"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob" })
		s.place(p[1], Blocks.conveyor, 10, 15)
		assert.equal({
			s.may(p[1], ActionType.placeBlock, 10, 15, Blocks.titaniumConveyor),
			s.may(p[2], ActionType.placeBlock, 10, 15, Blocks.titaniumConveyor),
		}, { true, false })
		-- With any of the new block's tiles.
		assert.equal({
			s.may(p[2], ActionType.placeBlock, 9, 14, Blocks.lancer),
			s.may(p[2], ActionType.placeBlock, 8, 14, Blocks.lancer),
		}, { false, true })
		s.begin(p[1], Blocks.duo, 12, 15)
		assert.equal({
			s.may(p[2], ActionType.placeBlock, 12, 15, Blocks.duo),
			s.may(p[2], ActionType.placeBlock, 12, 15, Blocks.hail),
		}, { true, false })
		-- Who replaces their own has the new one, and so does who builds where one stood.
		s.place(p[1], Blocks.titaniumConveyor, 10, 15)
		assert.equal(s.may(p[1], ActionType.breakBlock, 10, 15), true)
		Vars.world:tile(10, 15):remove()
		s.place(p[2], Blocks.duo, 10, 15)
		assert.equal(
			{ s.may(p[1], ActionType.breakBlock, 10, 15), s.may(p[2], ActionType.breakBlock, 10, 15) },
			{ false, true }
		)
	end,

	["anyone may place a bigger core over the core"] = function(logic)
		local s, p = scene(logic, { "Ann" })
		assert.equal({
			s.may(p[1], ActionType.placeBlock, 34, 5, Blocks.coreFoundation),
			s.may(p[1], ActionType.breakBlock, 34, 5),
		}, { true, false })
	end,

	["a block a drone rebuilds stays its builder's"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob" })
		s.place(p[1], Blocks.duo, 10, 15)
		Vars.world:build(10, 15):kill()
		assert.equal(Vars.world:build(10, 15), nil)
		s.place(nil, Blocks.duo, 10, 15)
		assert.equal(
			{ s.may(p[1], ActionType.breakBlock, 10, 15), s.may(p[2], ActionType.breakBlock, 10, 15) },
			{ true, false }
		)
	end,

	["who comes back still has what they built, until the next round"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob" })
		s.place(p[1], Blocks.duo, 10, 15)
		s.mode:leave(p[1])
		s.mode:join(p[1])
		assert.equal(s.may(p[1], ActionType.breakBlock, 10, 15), true)
		s.mode:start()
		s.place(nil, Blocks.duo, 10, 15)
		assert.equal(s.may(p[1], ActionType.breakBlock, 10, 15), false)
	end,

	["a player begins only so many blocks in a while"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob" }, { placeRate = { count = 3, ticks = 100 } })
		s.begin(p[1], Blocks.duo, 10, 15)
		frames(logic, 40)
		s.begin(p[1], Blocks.duo, 11, 15)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), true)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), true, "asking is free")
		s.begin(p[1], Blocks.duo, 12, 15)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), false)
		assert.equal(s.may(p[1], ActionType.placeBlock, 12, 15, Blocks.duo), true, "what has begun goes on")
		assert.equal(s.may(p[2], ActionType.placeBlock, 20, 15, Blocks.duo), true, "each has their own")
		assert.equal(s.may(p[1], ActionType.breakBlock, 11, 15), true, "and taking down is another count")
		-- The first of the three was 40 ticks before the rest.
		frames(logic, 59)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), false)
		frames(logic, 1)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), true)
		s.begin(p[1], Blocks.duo, 13, 15)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), false)
	end,

	["and takes down only so many"] = function(logic)
		local s, p = scene(logic, { "Ann" }, { breakRate = { count = 2, ticks = 100 } })
		for x = 10, 13 do
			s.place(p[1], Blocks.duo, x, 15)
		end
		s.takeDown(p[1], 10, 15)
		assert.equal(s.may(p[1], ActionType.breakBlock, 12, 15), true)
		s.takeDown(p[1], 11, 15)
		assert.equal(
			{ s.may(p[1], ActionType.breakBlock, 12, 15), s.may(p[1], ActionType.breakBlock, 11, 15) },
			{ false, true },
			"what is coming down goes on"
		)
		assert.equal(
			s.may(p[1], ActionType.breakBlock, 20, 20),
			false,
			"a tile without a building, such as a boulder's, counts too"
		)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), true)
		frames(logic, 100)
		assert.equal(s.may(p[1], ActionType.breakBlock, 12, 15), true)
	end,

	["at the limit, the rest of a unit's queue goes, but not what has begun"] = function(logic)
		local _, p = scene(logic, { "Ann" }, { placeRate = { count = 2, ticks = 600 } })
		local unit = UnitTypes.poly:spawn(team, 14 * 8, 14 * 8)
		unit.controller.updateUnit = function() end
		unit.getPlayer = function()
			return p[1]
		end
		unit.updateBuilding = true
		for x = 10, 17 do
			unit.plans:addLast(BuildPlan.new(x, 15, 0, Blocks.copperWall))
		end
		frames(logic, 400)
		local built = 0
		for x = 10, 17 do
			local build = Vars.world:build(x, 15)
			if build ~= nil then
				assert.equal(build.block, Blocks.copperWall, "and is finished")
				built += 1
			end
		end
		assert.equal(built, 2)
		assert.equal(unit.plans.size, 0)
	end,

	["over the limit is what may be done later, and nothing else"] = function(logic)
		local rate = { count = 1, ticks = 100 }
		local s, p = scene(logic, { "Ann", "Bob" }, { placeRate = rate, breakRate = rate })
		local guard = s.mode.guard
		local function waits(who: any, x: number, block: any): boolean
			local plan = if block == nil then BuildPlan.new(x, 15) else BuildPlan.new(x, 15, 0, block)
			return guard:waits(who:uuid(), Vars.world:tile(x, 15), plan)
		end
		s.place(p[1], Blocks.duo, 10, 15)
		s.place(p[1], Blocks.duo, 11, 15)
		s.place(p[2], Blocks.duo, 12, 15)
		assert.equal(waits(p[1], 20, Blocks.duo), true)
		assert.equal(waits(p[1], 12, Blocks.hail), false, "what is another's never becomes theirs")
		assert.equal(waits(p[1], 10), false, "taking down is another count")
		s.takeDown(p[1], 10, 15)
		assert.equal({ waits(p[1], 11), waits(p[1], 12) }, { true, false })
		frames(logic, 100)
		assert.equal({ waits(p[1], 20, Blocks.duo), waits(p[1], 11) }, { false, false })
	end,

	["a limit of one is over in time too, and takes the first in the queue"] = function(logic)
		local s, p = scene(logic, { "Ann" }, { placeRate = { count = 1, ticks = 100 } })
		local unit = UnitTypes.poly:spawn(team, 14 * 8, 14 * 8)
		unit.controller.updateUnit = function() end
		unit.getPlayer = function()
			return p[1]
		end
		unit.updateBuilding = false
		unit.plans:addLast(BuildPlan.new(20, 15, 0, Blocks.duo))
		unit.plans:addLast(BuildPlan.new(10, 15, 0, Blocks.duo))
		Build.beginPlace(unit, Blocks.duo, team, 10, 15, 0)
		frames(logic, 1)
		assert.equal({ unit.plans.size, unit.plans:first().x }, { 1, 10 })
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), false)
		frames(logic, 99)
		assert.equal(s.may(p[1], ActionType.placeBlock, 20, 15, Blocks.duo), true)
	end,

	["a vote opens another's block to everyone"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob", "Cat", "Dee" })
		local starts, ends = heard(ModeEvents.BreakVoteStartEvent), heard(ModeEvents.BreakVoteEndEvent)
		s.place(p[1], Blocks.lancer, 10, 15)
		s.place(p[1], Blocks.duo, 14, 15)
		local bob, cat, dee = p[2]:uuid(), p[3]:uuid(), p[4]:uuid()
		assert.equal(s.guard:callVote(bob, 11, 16), nil)
		assert.equal(
			{ starts[1].uuid, starts[1].x, starts[1].y, starts[1].needed },
			{ bob, 10, 15, 3 } :: { any },
			"more than half of four"
		)
		assert.equal(s.guard:callVote(cat, 14, 15), "voteRunning")
		assert.equal(s.guard:castVote(bob, true), true, "their own counts once")
		s.guard:castVote(cat, true)
		frames(logic, 5)
		assert.equal({ #ends, s.may(p[2], ActionType.breakBlock, 10, 15) }, { 0, false } :: { any })
		s.guard:castVote(dee, true)
		assert.equal({ #ends, ends[1].uuid, ends[1].x, ends[1].y, ends[1].passed }, { 1, bob, 10, 15, true } :: { any })
		frames(logic, 5)
		assert.equal({
			s.may(p[4], ActionType.breakBlock, 10, 15),
			s.may(p[4], ActionType.breakBlock, 14, 15),
			s.guard:castVote(cat, true),
		}, { true, false, false })
		-- It stays open as it comes down, and is not for what is built there next.
		s.takeDown(p[4], 10, 15)
		frames(logic, 5)
		assert.equal(s.may(p[3], ActionType.breakBlock, 10, 15), true)
		Vars.world:tile(10, 15):remove()
		s.place(p[1], Blocks.lancer, 10, 15)
		assert.equal(s.may(p[4], ActionType.breakBlock, 10, 15), false)
	end,

	["a vote fails once it can't pass, or in time, or with its block"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob", "Cat", "Dee" }, { voteTicks = 50 })
		local ends = heard(ModeEvents.BreakVoteEndEvent)
		s.place(p[1], Blocks.duo, 10, 15)
		local ann, bob, cat = p[1]:uuid(), p[2]:uuid(), p[3]:uuid()

		s.guard:callVote(bob, 10, 15)
		s.guard:castVote(ann, false)
		assert.equal(#ends, 0, "Cat and Dee could still pass it")
		s.guard:castVote(ann, true)
		s.guard:castVote(ann, false)
		s.guard:castVote(cat, false)
		assert.equal({ #ends, ends[1].passed }, { 1, false } :: { any })

		assert.equal(s.guard:callVote(bob, 10, 15), nil, "and can be called again")
		frames(logic, 49)
		assert.equal(#ends, 1)
		frames(logic, 1)
		assert.equal({ #ends, ends[2].passed }, { 2, false } :: { any })

		s.guard:callVote(bob, 10, 15)
		Vars.world:build(10, 15):kill()
		frames(logic, 1)
		assert.equal({ #ends, ends[3].passed }, { 3, false } :: { any })
		assert.equal(s.may(p[2], ActionType.breakBlock, 10, 15), true, "nothing is there")
	end,

	["who leaves takes their vote along"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob", "Cat", "Dee", "Eve" })
		local ends = heard(ModeEvents.BreakVoteEndEvent)
		s.place(p[1], Blocks.duo, 10, 15)
		s.guard:callVote(p[2]:uuid(), 10, 15)
		s.guard:castVote(p[3]:uuid(), true)
		s.mode:leave(p[3])
		assert.equal(#ends, 0, "one of four, and three needed")
		s.mode:leave(p[4])
		assert.equal(#ends, 0)
		s.mode:leave(p[5])
		assert.equal(#ends, 0, "one of two is not more than half")
		s.mode:leave(p[1])
		assert.equal({ #ends, ends[1].passed }, { 1, true } :: { any }, "Bob is alone")
	end,

	["alone, a player opens a block by asking"] = function(logic)
		local s, p = scene(logic, { "Ann" })
		s.place(nil, Blocks.duo, 10, 15)
		assert.equal(s.guard:callVote(p[1]:uuid(), 10, 15), nil)
		assert.equal(s.may(p[1], ActionType.breakBlock, 10, 15), true)
	end,

	["what can't be voted on"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob" })
		s.place(p[1], Blocks.duo, 10, 15)
		local starts = heard(ModeEvents.BreakVoteStartEvent)
		assert.equal(s.guard:callVote("nobody's id", 10, 15), "notPlaying")
		assert.equal(s.guard:callVote(p[2]:uuid(), 20, 20), "noBlock")
		assert.equal(s.guard:callVote(p[1]:uuid(), 10, 15), "allowed")
		assert.equal(s.guard:callVote(p[2]:uuid(), 34, 5), "unbreakable", "the core")
		assert.equal(#starts, 0)
		assert.equal(s.guard:castVote(p[2]:uuid(), true), false)
		s.guard:callVote(p[2]:uuid(), 10, 15)
		assert.equal(s.guard:castVote("nobody's id", true), false)
	end,

	["a new round has no vote and no counts"] = function(logic)
		local s, p = scene(logic, { "Ann", "Bob" }, {
			placeRate = { count = 1, ticks = 100000 },
			breakRate = { count = 1, ticks = 100000 },
		})
		local ends = heard(ModeEvents.BreakVoteEndEvent)
		s.place(p[1], Blocks.duo, 10, 15)
		s.guard:callVote(p[2]:uuid(), 10, 15)
		s.takeDown(p[1], 10, 15)
		s.mode:start()
		frames(logic, 2)
		assert.equal(#ends, 0)
		assert.equal(s.guard:castVote(p[1]:uuid(), true), false)
		assert.equal({
			s.may(p[1], ActionType.placeBlock, 10, 15, Blocks.duo),
			s.may(p[1], ActionType.breakBlock, 11, 15),
		}, { true, true })
	end,
})
