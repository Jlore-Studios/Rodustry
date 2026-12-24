--!strict
-- Rodustry: original file (GPL-3.0).
-- Hex PvP (src/core/modes/), on real worlds: the grid, the map, joining and leaving, captures, the round's end and its
-- places.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local modegames = require("../../modegames")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Build = require("../../../src/core/world/Build") :: any
local BuildPlan = require("../../../src/core/entities/units/BuildPlan") :: any
local HexConfig = require("../../../src/core/modes/HexConfig")
local HexGrid = require("../../../src/core/modes/HexGrid")
local HexPvp = require("../../../src/core/modes/HexPvp")
local Items = require("../../../src/core/content/Items") :: any
local ModeEvents = require("../../../src/core/modes/ModeEvents")
local Team = require("../../../src/core/game/Team") :: any
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any

local player, heard = modegames.player, modegames.heard

-- Seven hexes: enough for a round, and quick to make.
local small = HexConfig.with({ rings = 1 })

local function started(logic: any, names: { string }, changes: { [string]: any }?): (HexPvp.HexPvp, { any })
	local config = small
	if changes ~= nil then
		local all: { [string]: any } = table.clone(changes)
		all.rings = 1
		config = HexConfig.with(all)
	end
	local mode = HexPvp.new(logic, config)
	mode:start(7)
	local players = {}
	for i, name in names do
		players[i] = player(name)
		mode:join(players[i])
	end
	return mode, players
end

local function frames(logic: any, count: number)
	for _ = 1, count do
		logic:update()
	end
end

-- The hexes a team holds.
local function held(mode: HexPvp.HexPvp, team: any): { number }
	local out = {}
	for hex = 0, mode.grid.count - 1 do
		if mode:owner(hex) == team then
			table.insert(out, hex)
		end
	end
	return out
end

local function coreIn(mode: HexPvp.HexPvp, hex: number): any
	return Vars.world:build(mode.grid:middle(hex))
end

-- Destroys a hex's core, as `by`.
local function destroy(mode: HexPvp.HexPvp, hex: number, by: any)
	local core = coreIn(mode, hex)
	core.iframes = 0
	core:damageTeam(by, core.health + 1)
end

local function names(result: any): { any }
	local out = {}
	for i, row in result.placements do
		out[i] = { row.place, row.name, row.hexes } :: any
	end
	return out
end

return modegames.games({
	["the grid is rings of hexes as far apart as they should be"] = function()
		for rings, count in { [1] = 7, [2] = 19, [3] = 37 } do
			local config = HexConfig.with({ rings = rings })
			local grid = HexGrid.new(config)
			assert.equal(grid.count, count)
			for hex = 0, count - 1 do
				local x, y = grid:middle(hex)
				assert.equal(grid:hexAt(x, y), hex)
				local nearest = math.huge
				for other = 0, count - 1 do
					if other ~= hex then
						local ox, oy = grid:middle(other)
						nearest = math.min(nearest, math.sqrt((x - ox) ^ 2 + (y - oy) ^ 2))
					end
				end
				assert.truthy(math.abs(nearest - config.spacing) < 1, `hex {hex}: {nearest}`)
			end
			assert.equal(grid:hexAt(0, 0), -1)
			assert.equal(grid:hexAt(grid.size - 1, grid.size - 1), -1)
		end
	end,

	["the nearest middles are those of all of them, and a hex has no tile beyond its reach"] = function()
		for _, changes in { { rings = 1 }, { rings = 2, spacing = 31, border = 9 }, { rings = 3 } } :: { any } do
			local grid = HexGrid.new(HexConfig.with(changes))
			local furthest = 0
			-- A few tiles past the map's edges too.
			for y = -3, grid.size + 40, if grid.size > 200 then 3 else 1 do
				for x = -3, grid.size + 2 do
					local first, second, firstDst, secondDst = 0, 0, math.huge, math.huge
					for i, cx in grid.xs do
						local dst = (x - cx) ^ 2 + (y - grid.ys[i]) ^ 2
						if dst < firstDst then
							second, secondDst = first, firstDst
							first, firstDst = i, dst
						elseif dst < secondDst then
							second, secondDst = i, dst
						end
					end
					local a, b, c, d = grid:nearest(x, y)
					if a ~= first or b ~= second or c ~= firstDst or d ~= secondDst then
						error(`{x}, {y}: {a} and {b}, not {first} and {second}`)
					end
					if first <= grid.count then
						local away = math.max(math.abs(x - grid.xs[first]), math.abs(y - grid.ys[first]))
						furthest = math.max(furthest, away)
					end
				end
			end
			assert.truthy(furthest <= grid.reach, `{furthest} tiles, and a reach of {grid.reach}`)
			assert.truthy(furthest > grid.reach - 4, `{furthest} tiles, and a reach of {grid.reach}`)
		end
	end,

	["seven hexes' middles, and the wall around them"] = function()
		local grid = HexGrid.new(small)
		-- 44 across and 38 up to the next row, from 4 of border, the ring's 44 and the 26 to a hex's corner.
		assert.equal(grid.size, 149)
		local middles = {}
		for hex = 0, 6 do
			local x, y = grid:middle(hex)
			middles[hex + 1] = { x - 74, y - 74 }
		end
		assert.equal(middles, { { 0, 0 }, { -22, -38 }, { 22, -38 }, { 44, 0 }, { 22, 38 }, { -22, 38 }, { -44, 0 } })
		assert.equal(#grid.xs, 19, "and one more ring, for the edge")
		-- Halfway between two, the first is nearer.
		assert.equal({ grid:hexAt(74 + 22, 74), grid:hexAt(74 + 23, 74) }, { 0, 3 })
		assert.equal({ grid:nearest(74 + 22, 74) }, { 1, 4, 484, 484 })
	end,

	["the map of a small round, from its seed"] = function(logic)
		local config = HexConfig.with({
			rings = 1,
			spacing = 26,
			gapWidth = 6,
			patchNear = 7,
			patchFar = 8,
			border = 2,
			floorScale = 8,
			patches = {
				{ kind = "ore", block = "ore-copper", count = 2, radius = 2 },
				{ kind = "floor", block = "sand-floor", count = 1, radius = 3 },
				{ kind = "wall", block = "stone-wall", count = 1, radius = 1 },
				{ kind = "floor", block = "shallow-water", count = 1, radius = 2 },
			},
		})
		local mode = HexPvp.new(logic, config)
		mode:start(11)
		local rows, floors = {}, {}
		for y = mode.grid.size - 1, 0, -1 do
			local row = {}
			for x = 0, mode.grid.size - 1 do
				local tile = Vars.world:tile(x, y)
				local drop, name = tile:drop(), tile:floor().name
				floors[name] = (floors[name] or 0) + 1
				table.insert(
					row,
					if tile.build ~= nil
						then "@"
						elseif tile:block():isStatic() then "#"
						elseif drop ~= nil then string.sub(drop.name, 1, 1)
						elseif tile:floor().isLiquid then "~"
						else "."
				)
			end
			table.insert(rows, table.concat(row))
		end
		local want = json.decode(fs.readFile("tests/core/modes/hex-map.json"))
		assert.equal(rows, want.rows)
		assert.equal(floors, want.floors)
	end,

	["every hex has a core, the same ground, and a way to every other"] = function(logic)
		local mode = started(logic, {})
		local grid, world = mode.grid, Vars.world
		assert.equal({ world:width(), world:height() }, { grid.size, grid.size })
		local found: { { [string]: number } } = {}
		for hex = 0, grid.count - 1 do
			local core = coreIn(mode, hex)
			assert.equal(core.block, Blocks.coreShard)
			assert.equal(core.team, mode:neutral())
			found[hex + 1] = {}
		end
		for _, tile in world.tiles do
			local hex = grid:hexAt(tile.x, tile.y)
			if hex == -1 then
				assert.equal(tile:block(), Blocks.stoneWall, "outside the hexes")
			else
				local drop = tile:drop()
				local kind = if drop ~= nil then drop.name elseif tile:floor().isLiquid then "water" else "none"
				found[hex + 1][kind] = (found[hex + 1][kind] or 0) + 1
			end
		end
		for hex, kinds in found do
			for _, kind in { "copper", "lead", "sand", "coal", "titanium", "scrap", "thorium", "water" } do
				local here, middle = kinds[kind] or 0, found[1][kind] or 0
				assert.truthy(here >= 9, `hex {hex - 1} has {here} of {kind}`)
				assert.truthy(math.abs(here - middle) <= middle * 0.25, `hex {hex - 1}: {here} {kind}, not {middle}`)
			end
		end

		-- On foot from the middle core.
		local seen: { [number]: boolean } = {}
		local queue = { { grid:middle(0) } }
		local reached = {}
		while #queue > 0 do
			local at = table.remove(queue) :: { number }
			for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local x, y = at[1] + step[1], at[2] + step[2]
				local tile = world:tile(x, y)
				if tile ~= nil and not seen[tile:pos()] and not tile:block():isStatic() then
					seen[tile:pos()] = true
					table.insert(queue, { x, y })
					if tile.build ~= nil then
						reached[grid:hexAt(x, y)] = true
					end
				end
			end
		end
		for hex = 0, grid.count - 1 do
			assert.truthy(reached[hex], `hex {hex} can't be walked to`)
		end
	end,

	["a seed makes the same round, and another one doesn't"] = function(logic)
		local function round(seed: number): { any }
			local mode = HexPvp.new(logic, small)
			mode:start(seed)
			local out: { any } = {}
			for _, name in { "a", "b" } do
				local it = player(name)
				mode:join(it)
				table.insert(out, { it.team.id, held(mode, it.team)[1] })
			end
			for _, tile in Vars.world.tiles do
				table.insert(out, tile:floor().id * 1000000 + tile:overlay().id * 1000 + tile:block().id)
			end
			mode:stop()
			return out
		end
		local first = round(3)
		assert.equal(round(3), first)
		local other = round(4)
		local same = 0
		for i, value in other do
			same += if value == first[i] then 1 else 0
		end
		assert.truthy(same < #first)
		assert.truthy(first[1][1] ~= first[2][1] and first[1][2] ~= first[2][2])
	end,

	["who joins gets a team, a free hex and its core's items, until none is free"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c", "d", "e", "f", "g", "late" })
		local teams = {}
		for i = 1, 7 do
			local team = players[i].team
			assert.truthy(team.id >= small.firstTeam)
			assert.equal(teams[team.id], nil, "a team of their own")
			teams[team.id] = true
			local hexes = held(mode, team)
			assert.equal(#hexes, 1)
			local core = coreIn(mode, hexes[1])
			assert.equal(core.team, team)
			assert.equal(core.items:get(Items.copper), 2000)
			assert.equal(core.items:get(Items.silicon), 400)
		end
		assert.equal(players[8].team, Team.derelict)
		assert.equal(mode:entryOf(players[8]:uuid()), nil)
		assert.errors(function()
			mode:join(players[1])
		end, "already here")
	end,

	["a player builds in their own hexes only, and only the planet's content"] = function(logic)
		local mode, players = started(logic, { "a" })
		local team = players[1].team
		local mine = held(mode, team)[1]
		for hex = 0, mode.grid.count - 1 do
			local x, y = mode.grid:middle(hex)
			assert.equal(Build.validPlace(Blocks.copperWall, team, x + 4, y, 0), hex == mine, `hex {hex}`)
		end
		local x, y = mode.grid:middle(mine)
		assert.equal(Build.validPlace(Blocks.berylliumWall, team, x + 4, y, 0), false)
		local rules = Vars.state.rules
		assert.truthy(rules.pvp and rules.hideBannedBlocks and rules.polygonCoreProtection)
		assert.equal({
			rules.waves,
			rules.waveTimer,
			rules.canGameOver,
			rules.cleanupDeadTeams,
			rules.coreDestroyClear,
			rules.coreCapture,
			rules.pvpAutoPause,
		}, { false, false, false, false, false, false, false })
		assert.equal(rules.planet, Vars.content:planet("serpulo"))
		assert.equal(rules.loadout.size, 4)
		assert.truthy(rules:isBannedUnitType(UnitTypes.stell))
		assert.equal(rules:isBannedUnitType(UnitTypes.dagger), false)
		assert.equal(rules:isBanned(Blocks.copperWall), false)
	end,

	["whoever destroys a hex's core has the hex, and what stood there is derelict"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local a, b = players[1].team, players[2].team
		local captures = heard(ModeEvents.HexCaptureEvent)
		local hex, home = held(mode, b)[1], held(mode, a)[1]
		local x, y = mode.grid:middle(hex)
		Vars.world:tile(x + 5, y):setBlock(Blocks.copperWall, b)
		-- b holds another one, so stays in.
		local free = held(mode, mode:neutral())[1]
		destroy(mode, free, b)
		frames(logic, 1)
		assert.equal(mode:hexes(b), 2)
		local before = coreIn(mode, home).items:get(Items.copper)
		-- a damages it too, but the last to is c.
		coreIn(mode, hex):damageTeam(a, 100)
		destroy(mode, hex, players[3].team)
		assert.equal(coreIn(mode, hex), nil)
		frames(logic, 1)
		assert.equal(mode:owner(hex), players[3].team)
		local core = coreIn(mode, hex)
		assert.equal(core.team, players[3].team)
		assert.truthy(core.iframes > 0, "it can't be taken back at once")
		assert.equal(Vars.world:build(x + 5, y).team, Team.derelict)
		assert.equal(mode:hexes(b), 1)
		assert.equal(coreIn(mode, home).items:get(Items.copper), before)
		assert.equal(#captures, 2)
		assert.equal({ captures[2].hex, captures[2].from.id, captures[2].to.id }, { hex, b.id, players[3].team.id })
		assert.truthy(mode.running)
	end,

	["who loses their last hex is out, and spectates"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local out = heard(ModeEvents.PlayerEliminatedEvent)
		local a, b = players[1].team, players[2].team
		local unit = UnitTypes.dagger:create(b)
		unit:set(100, 100)
		unit:add()
		local cleared = players[2].cleared
		destroy(mode, held(mode, b)[1], a)
		frames(logic, 1)
		assert.equal(mode:hexes(a), 2)
		assert.equal(#out, 1)
		assert.equal({ out[1].player.name, out[1].team.id, out[1].hexes }, { "b", b.id, 0 } :: { any })
		assert.equal(players[2].team, Team.derelict)
		assert.equal(players[2].cleared, cleared + 1)
		assert.truthy(mode.running, "two are left")
		frames(logic, 60 * 5 + 1)
		assert.truthy(unit.dead or not unit:isAdded(), "the team's units die")
		-- Out for the round, even after coming back.
		mode:leave(players[2])
		mode:join(players[2])
		assert.equal(players[2].team, Team.derelict)
	end,

	["a team is used once a round, and without one left a player spectates"] = function(logic)
		local _, players = started(logic, { "a", "b", "c", "d" }, { firstTeam = 253 })
		local ids = {}
		for i = 1, 3 do
			ids[i] = players[i].team.id
		end
		table.sort(ids)
		assert.equal(ids, { 253, 254, 255 })
		assert.equal(players[4].team, Team.derelict)
	end,

	["a bigger core goes whole when its player leaves"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local hex = held(mode, players[1].team)[1]
		local x, y = mode.grid:middle(hex)
		Vars.world:tile(x, y):setBlock(Blocks.coreFoundation, players[1].team)
		mode:leave(players[1])
		local tiles = 0
		for dx = -4, 4 do
			for dy = -4, 4 do
				local build = Vars.world:build(x + dx, y + dy)
				if build ~= nil then
					assert.equal({ build.block.name, build.team.id }, { "core-shard", mode:neutral().id } :: { any })
					tiles += 1
				end
			end
		end
		assert.equal(tiles, 9)
	end,

	["a hex whose core has just fallen isn't free to join"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c", "d", "e", "f" })
		local last = held(mode, mode:neutral())[1]
		destroy(mode, last, players[1].team)
		local late = player("late")
		assert.equal(mode:join(late), Team.derelict)
		-- a leaves before the frame is over: nobody gets it.
		mode:leave(players[1])
		frames(logic, 1)
		assert.equal(mode:owner(last), mode:neutral())
		assert.equal(coreIn(mode, last).team, mode:neutral())
	end,

	["leaving as a core falls doesn't keep it from who destroyed it"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local hex = held(mode, players[1].team)[1]
		destroy(mode, hex, players[2].team)
		mode:leave(players[1])
		frames(logic, 1)
		assert.equal(mode:owner(hex), players[2].team)
		assert.equal(coreIn(mode, hex).team, players[2].team)
	end,

	["only the lost hex's buildings turn derelict"] = function(logic)
		local mode, players = started(logic, { "a", "b" })
		local a, b = players[1].team, players[2].team
		local free = held(mode, mode:neutral())[1]
		destroy(mode, free, b)
		frames(logic, 1)
		local x, y = mode.grid:middle(free)
		Vars.world:tile(x + 5, y):setBlock(Blocks.copperWall, b)
		for _, hex in held(mode, b) do
			if hex ~= free then
				destroy(mode, hex, a)
			end
		end
		frames(logic, 1)
		assert.equal(Vars.world:build(x + 5, y).team, b)
	end,

	["what stays with who loses a hex is what no other's core is nearer to, by each core as it is then"] = function(
		logic
	)
		local mode, players = started(logic, { "a", "b", "c" })
		local a, b = players[1].team, players[2].team
		for i, hex in held(mode, mode:neutral()) do
			destroy(mode, hex, if i % 2 == 0 then a else b)
		end
		frames(logic, 1)
		-- Upstream's distance, from every core there is.
		local function stands(build: any): boolean
			local own, other = math.huge, math.huge
			for _, data in Vars.state.teams.active do
				for _, core in data.cores do
					local dst = core:dst2(build)
					if data.team == build.team then
						own = math.min(own, dst)
					else
						other = math.min(other, dst)
					end
				end
			end
			return own <= other
		end
		local built = {}
		local function check(): (number, number)
			local yes, no = 0, 0
			for _, build in built do
				assert.equal(mode:mayStand(build), stands(build), `{build.tile.x}, {build.tile.y}`)
				if mode:mayStand(build) then
					yes += 1
				else
					no += 1
				end
			end
			return yes, no
		end
		for y = 10, mode.grid.size - 10, 6 do
			for x = 10 + y % 5, mode.grid.size - 10, 7 do
				local tile = Vars.world:tile(x, y)
				if tile.build == nil then
					local block = if (x + y) % 2 == 0 then Blocks.copperWall else Blocks.copperWallLarge
					tile:setBlock(block, a)
					if tile.build ~= nil and tile.build.tile == tile then
						table.insert(built, tile.build)
					end
				end
			end
		end
		local yes, no = check()
		assert.truthy(yes > 50 and no > 50, `{yes} and {no}`)
		-- A core less, and what stood by it.
		local lost = held(mode, a)[1]
		local before = {}
		for i, build in built do
			before[i] = mode:mayStand(build)
		end
		destroy(mode, lost, b)
		frames(logic, 1)
		local changed = 0
		for i, build in built do
			if build:isAdded() and build.team == a then
				assert.truthy(stands(build), "what is left stands by the team's own cores")
			elseif before[i] then
				changed += 1
			end
		end
		assert.truthy(changed > 5, `{changed} went with the hex`)
	end,

	["what was being built in a lost hex is gone, and nobody can finish it there"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local a, b = players[1].team, players[2].team
		local free = held(mode, mode:neutral())[1]
		destroy(mode, free, b)
		frames(logic, 1)
		local x, y = mode.grid:middle(free)
		-- One in five of what turns derelict falls by itself soon after, by chance.
		local spots = { { x + 5, y }, { x - 5, y }, { x, y + 5 }, { x, y - 5 } }
		for _, at in spots do
			local unit = UnitTypes.poly:spawn(b, at[1] * 8, at[2] * 8)
			unit.controller.updateUnit = function() end
			unit.updateBuilding = true
			unit.plans:addLast(BuildPlan.new(at[1], at[2], 0, Blocks.ripple))
		end
		b:core().items:set(Items.titanium, 1000)
		b:core().items:set(Items.graphite, 1000)
		local function there(): { string }
			local out = {}
			for i, at in spots do
				local build = Vars.world:build(at[1], at[2])
				out[i] = if build == nil
					then "nothing"
					else `{build.block.name} of {if build.team == b then "b" else build.team.name}`
			end
			return out
		end
		frames(logic, 30)
		assert.equal(there(), { "build3 of b", "build3 of b", "build3 of b", "build3 of b" })
		destroy(mode, free, a)
		frames(logic, 1200)
		assert.equal(mode:owner(free), a)
		assert.equal(there(), { "nothing", "nothing", "nothing", "nothing" })
	end,

	["nobody makes a building of their own out of what stands derelict in another's hex"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local a, b = players[1].team, players[2].team
		local x, y = mode.grid:middle(held(mode, a)[1])
		Vars.world:tile(x + 5, y):setBlock(Blocks.hail, Team.derelict)
		local unit = UnitTypes.poly:spawn(b, (x + 5) * 8, y * 8)
		unit.controller.updateUnit = function() end
		unit.updateBuilding = true
		unit.plans:addLast(BuildPlan.new(x + 5, y))
		frames(logic, 5)
		unit.plans:clear()
		assert.equal(Vars.world:build(x + 5, y).current, Blocks.hail, "it is being taken down")
		unit.plans:addLast(BuildPlan.new(x + 5, y, 0, Blocks.hail))
		frames(logic, 300)
		assert.equal(unit.plans.size, 0)
		assert.truthy(Vars.world:build(x + 5, y) == nil, "it stands in the hex of another")
	end,

	["a unit that came as its player was out falls too"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c", "d" })
		local a, b = players[1].team, players[2].team
		frames(logic, 2)
		-- As a factory lets them out, after the teams have counted their units.
		local x, y = mode.grid:middle(held(mode, a)[1])
		local left = { UnitTypes.dagger:spawn(a, (x + 5) * 8, y * 8), UnitTypes.dagger:spawn(b, (x - 5) * 8, y * 8) }
		mode:leave(players[1])
		destroy(mode, held(mode, b)[1], players[3].team)
		mode:update()
		assert.equal({ mode:playing(a), mode:playing(b) }, { false, false })
		frames(logic, 60 * 6)
		assert.equal({ left[1]:isAdded(), left[2]:isAdded() }, { false, false })
	end,

	["of two players, the one left wins"] = function(logic)
		local mode, players = started(logic, { "a", "b" })
		local ends = heard(ModeEvents.RoundEndEvent)
		destroy(mode, held(mode, players[1].team)[1], players[2].team)
		frames(logic, 1)
		assert.equal(ends[1].reason, "lastPlayer")
		assert.equal(names(ends[1]), { { 1, "b", 2 }, { 2, "a", 0 } })
	end,

	["a core no player destroyed is free again"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local b = players[2].team
		local hex = held(mode, b)[1]
		destroy(mode, hex, Team.derelict)
		frames(logic, 1)
		assert.equal(mode:owner(hex), mode:neutral())
		assert.equal(coreIn(mode, hex).team, mode:neutral())
	end,

	["two who destroy each other's last cores at once both play on"] = function(logic)
		local mode, players = started(logic, { "a", "b" })
		local a, b = players[1].team, players[2].team
		local ha, hb = held(mode, a)[1], held(mode, b)[1]
		destroy(mode, ha, b)
		destroy(mode, hb, a)
		frames(logic, 1)
		assert.equal(held(mode, a), { hb })
		assert.equal(held(mode, b), { ha })
		assert.truthy(mode.running)
	end,

	["leaving frees every hex, and the next to come starts on clear ground"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local out = heard(ModeEvents.PlayerEliminatedEvent)
		local a = players[1].team
		for _, hex in held(mode, mode:neutral()) do
			destroy(mode, hex, a)
		end
		frames(logic, 1)
		assert.equal(mode:hexes(a), 5)
		local first = held(mode, a)[1]
		local x, y = mode.grid:middle(first)
		for _, hex in held(mode, a) do
			local hx, hy = mode.grid:middle(hex)
			Vars.world:tile(hx + 5, hy):setBlock(Blocks.copperWall, a)
		end
		mode:leave(players[1])
		assert.equal(out[1].hexes, 5)
		assert.equal(mode:hexes(a), 0)
		assert.equal(mode:hexes(mode:neutral()), 5)
		assert.equal(Vars.world:build(x + 5, y).team, Team.derelict)
		mode:leave(players[1]) -- again does nothing
		assert.equal(#out, 1)

		local newcomer = player("d")
		mode:join(newcomer)
		assert.truthy(newcomer.team ~= a, "a team is used once")
		local hex = held(mode, newcomer.team)[1]
		local hx, hy = mode.grid:middle(hex)
		assert.equal(Vars.world:build(hx + 5, hy), nil)
		local cleared = 0
		for _, other in held(mode, mode:neutral()) do
			local ox, oy = mode.grid:middle(other)
			cleared += if Vars.world:build(ox + 5, oy) == nil then 1 else 0
		end
		assert.equal(cleared, 0, "the others keep their ruins")
	end,

	["the round ends when one player is left, with everyone's place"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c", "d" })
		local ends = heard(ModeEvents.RoundEndEvent)
		frames(logic, 10)
		mode:leave(players[3])
		frames(logic, 10)
		destroy(mode, held(mode, players[1].team)[1], players[2].team)
		destroy(mode, held(mode, players[4].team)[1], players[2].team)
		assert.equal(#ends, 0)
		frames(logic, 1)
		assert.equal(#ends, 1)
		assert.equal({ ends[1].mode, ends[1].reason }, { "hexPvp", "lastPlayer" })
		assert.equal(names(ends[1]), { { 1, "b", 3 }, { 2, "a", 0 }, { 2, "d", 0 }, { 4, "c", 0 } })
		assert.equal(ends[1].placements[4].fell, 10)
		assert.equal(ends[1].placements[1].fell, nil)
		assert.truthy(table.isfrozen(ends[1].placements) and table.isfrozen(ends[1].placements[1]))
		assert.equal(mode.running, false)
		frames(logic, 5)
		assert.equal(#ends, 1)
	end,

	["the round ends on its timer, which starts with the first player"] = function(logic)
		local mode = started(logic, {}, { roundTicks = 30 })
		local ends = heard(ModeEvents.RoundEndEvent)
		frames(logic, 40)
		assert.equal(mode.elapsed, 0)
		local a, b, c = player("a"), player("b"), player("c")
		mode:join(a)
		mode:join(b)
		mode:join(c)
		destroy(mode, held(mode, mode:neutral())[1], b.team)
		frames(logic, 29)
		assert.equal(#ends, 0)
		frames(logic, 1)
		assert.equal(#ends, 1)
		assert.equal({ ends[1].reason, ends[1].elapsed }, { "timer", 30 } :: { any })
		assert.equal(names(ends[1]), { { 1, "b", 2 }, { 2, "a", 1 }, { 2, "c", 1 } })
	end,

	["one player alone plays on, and the round ends when they leave"] = function(logic)
		local mode, players = started(logic, { "a" })
		local ends = heard(ModeEvents.RoundEndEvent)
		frames(logic, 3)
		assert.equal(#ends, 0)
		assert.equal(mode.elapsed, 3)
		mode:leave(players[1])
		assert.equal(ends[1].reason, "empty")
		assert.equal(names(ends[1]), { { 1, "a", 0 } })
	end,

	["the next round has everyone who is still here, and nothing of the last"] = function(logic)
		local mode, players = started(logic, { "a", "b", "c" })
		local starts = heard(ModeEvents.RoundStartEvent)
		mode:leave(players[3])
		destroy(mode, held(mode, players[1].team)[1], players[2].team)
		frames(logic, 1)
		assert.equal(mode.running, false)
		local late = player("late")
		mode:join(late)
		assert.equal(late.team, Team.derelict, "between rounds")
		mode:start(8)
		assert.equal({ #starts, starts[1].seed }, { 1, 8 })
		assert.equal(#mode.entries, 3)
		for _, it in { players[1], players[2], late } do
			assert.equal(mode:hexes(it.team), 1, it.name)
		end
		assert.equal(mode:entryOf(players[3]:uuid()), nil, "who left")
		assert.equal(mode:hexes(mode:neutral()), 4)
		assert.equal(mode.elapsed, 0)
	end,

	["a player's team, while they are in"] = function(logic)
		local mode, p = started(logic, { "Ann", "Bob", "Cat" })
		assert.equal(mode:teamOf(p[1]), p[1].team)
		assert.equal(mode:teamOf(player("Dee")), Team.derelict, "never here")
		local bobs = p[2].team
		destroy(mode, held(mode, bobs)[1], p[1].team)
		frames(logic, 1)
		assert.equal(mode:teamOf(p[2]), Team.derelict, "out")
		-- One who comes back is someone new, also after the round.
		mode.running = false
		mode:leave(p[1])
		assert.equal(mode:teamOf(player("Ann")), Team.derelict)
	end,

	["a stopped mode leaves the game alone"] = function(logic)
		local mode, players = started(logic, { "a", "b" })
		mode:stop()
		local hex = held(mode, players[1].team)[1]
		destroy(mode, hex, players[2].team)
		frames(logic, 2)
		assert.equal(coreIn(mode, hex), nil)
	end,

	["a config takes only fields it has"] = function()
		assert.errors(function()
			HexConfig.with({ ring = 1 })
		end, 'no field "ring"')
		assert.truthy(table.isfrozen(HexConfig.with()))
	end,
})
