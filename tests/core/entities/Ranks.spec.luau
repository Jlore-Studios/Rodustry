--!strict
-- Rodustry: original file (GPL-3.0).
-- The one loop over all units (src/core/entities/Ranks) in place of each unit's own update, whose parts are held to Java's by UnitRuns
-- and ControllerVectors: the same games with it and without, field by field and to the bit. And what units keep of the ways they were
-- told is gone once a wall stands there.
local assert = require("../../assert")
local keep = require("../../keep")
local EntityGroup: any = require("../../../src/core/entities/EntityGroup")
local Groups: any = require("../../../src/core/gen/Groups")
local Pathfinder: any = require("../../../src/core/ai/Pathfinder")
local ControlPathfinder: any = require("../../../src/core/ai/ControlPathfinder")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Ranks: any = require("../../../src/core/entities/Ranks")
local StatusEffects: any = require("../../../src/core/content/StatusEffects")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local Vec2: any = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/api/World")

local WIDTH, HEIGHT = 64, 48

local FLOORS = {
	"deep-water",
	"shallow-water",
	"sand-water",
	"tar",
	"slag",
	"pooled-cryofluid",
	"ice",
	"deep-tainted-water",
	"mud",
	"space",
}
local BLOCKS = { "copper-wall", "stone-wall", "conveyor", "shock-mine", "duo", "mender", "door", "titanium-wall" }

-- A map with ponds of everything, walls, belts, mines and turrets of both sides.
local function map(rand: any): any
	local ground, blocks =
		{}, {
			{ block = "core-foundation", x = 6, y = 24 },
			{ block = "core-foundation", x = 57, y = 24, team = "crux" },
		} :: { any }
	for i = 1, 18 do
		local x, y = rand:randomInt(10, WIDTH - 14), rand:randomInt(0, HEIGHT - 6)
		table.insert(ground, {
			x = x,
			y = y,
			x2 = x + rand:randomInt(1, 5),
			y2 = y + rand:randomInt(1, 5),
			floor = FLOORS[i % #FLOORS + 1],
		})
	end
	local taken = {}
	for _ = 1, 110 do
		local x, y = rand:randomInt(11, WIDTH - 12), rand:randomInt(1, HEIGHT - 2)
		local block = BLOCKS[rand:randomInt(1, #BLOCKS)]
		if not taken[x + y * WIDTH] then
			taken[x + y * WIDTH] = true
			table.insert(blocks, {
				block = block,
				x = x,
				y = y,
				team = if block == "stone-wall"
					then "derelict"
					elseif rand:randomInt(0, 1) == 1 then "crux"
					else "sharded",
			})
		end
	end
	return { width = WIDTH, height = HEIGHT, floor = "stone", ground = ground, blocks = blocks }
end

local function note(into: { [string]: any }, prefix: string, from: any)
	for key, value in from do
		if type(key) == "string" and (type(value) == "number" or type(value) == "boolean") then
			into[prefix .. key] = value
		end
	end
end

local function row(unit: any): { [string]: any }
	local out: { [string]: any } = {}
	note(out, "", unit)
	note(out, "vel.", unit.vel)
	out.type, out.team = unit.type.name, unit.team.id
	for i, mount in unit.mounts do
		note(out, `mount{i}.`, mount)
		out[`mount{i}.bullet`] = mount.bullet ~= nil
		-- what Ranks' header says it leaves out
		if not mount.weapon.rotate then
			out[`mount{i}.targetRotation`] = nil
		end
	end
	for i, ability in unit.abilities do
		note(out, `ability{i}.`, ability)
	end
	for i, entry in unit.statuses do
		note(out, `status{i}.`, entry)
		out[`status{i}.effect`] = entry.effect.name
	end
	for i, half in unit.applied.bits do
		out[`applied{i}`] = half
	end
	for i, leg in unit.legs or {} do
		note(out, `leg{i}.`, leg)
		note(out, `leg{i}.joint.`, leg.joint)
		note(out, `leg{i}.base.`, leg.base)
	end
	return out
end

type Game = { rows: { { any } }, hashes: { string }, kinds: { [string]: boolean }, lost: number }

-- Sixty or so units of all kinds, by this seed, fight for so many ticks. What each is after every one.
local function play(seed: number, ticks: number, rules: { [string]: any }): Game
	EntityGroup.lastId = 100000
	local rand = Rand.new(seed)
	local world = World.create({ map = map(rand), rules = rules, seed = seed })
	Vars.collisions.r1.width = 0
	local out: Game = { rows = {}, hashes = {}, kinds = {}, lost = 0 }
	local ok, why = pcall(function()
		local kinds = {}
		for _, kind in Vars.content:units() do
			if not kind.internal and not kind:isHidden() then
				table.insert(kinds, kind)
			end
		end
		local effects = { "burning", "freezing", "wet", "overdrive", "disarmed", "slow", "boss" }
		local function spawn()
			local kind = kinds[rand:randomInt(1, #kinds)]
			local side = rand:randomInt(0, 1)
			-- some beyond the edge
			local x = if side == 1 then rand:randomInt(230, 530) else rand:randomInt(-10, 280)
			local unit = kind:spawn(if side == 1 then Team.crux else Team.sharded, x, rand:randomInt(-10, 390))
			unit.rotation = rand:randomInt(0, 359)
			unit.health = math.max(1, unit.health // rand:randomInt(1, 12))
			if rand:randomInt(0, 4) == 0 then
				unit:apply((StatusEffects :: any)[effects[rand:randomInt(1, #effects)]], rand:randomInt(5, 90))
			end
			if unit.elevation == 0 and kind.canBoost then
				unit.elevation = rand:randomInt(0, 1)
			end
			out.kinds[kind.name] = true
		end
		for _ = 1, 56 do
			spawn()
		end
		for tick = 1, ticks do
			if tick % 9 == 0 then
				spawn()
			end
			local before = Groups.unit:size()
			world:step(1, if tick % 7 == 0 then 2 else 1)
			out.lost += math.max(0, before - Groups.unit:size())
			-- what EntityCollisions.overlapsTile goes by
			local rows: { any } = { { type = "the last box", id = 0, width = Vars.collisions.r1.width } }
			for _, unit in Groups.unit do
				table.insert(rows, row(unit))
			end
			out.rows[tick] = rows
			if tick % 10 == 0 then
				table.insert(out.hashes, world:hash())
			end
		end
	end)
	world:close()
	if not ok then
		error(why, 0)
	end
	return out
end

-- With each unit's own update.
local function without(run: () -> Game): Game
	local fly = Groups.unit.fly
	assert.truthy(fly == Ranks.update)
	Groups.unit.fly = nil
	local ok, result = pcall(run)
	Groups.unit.fly = fly
	return if ok then result else error(result, 0)
end

local function same(now: Game, java: Game, where: string)
	for tick, rows in java.rows do
		assert.equal(#now.rows[tick], #rows, `{where}, tick {tick}: how many`)
		for i, want in rows do
			local got = now.rows[tick][i]
			for key, value in want do
				-- -0 is another float than 0, and NaN is itself
				local other = got[key]
				if other ~= value and (value == value or other == other) or value == 0 and 1 / value ~= 1 / other then
					error(`{where}, tick {tick}, {want.type} {want.id}: {key} is {other}, not {value}`)
				end
			end
		end
	end
	assert.equal(now.hashes, java.hashes, `{where}: the worlds`)
end

local RULES: { { [string]: any } } = {
	{ waveTimer = false, canGameOver = false },
	{ waveTimer = false, canGameOver = false, waves = true, attackMode = true, dragMultiplier = 0.5 },
	{
		waveTimer = false,
		canGameOver = false,
		limitMapArea = true,
		limitX = 8,
		limitY = 6,
		limitWidth = 44,
		limitHeight = 34,
	},
}

local tests: { [string]: () -> () } = {}

for i, rules in RULES do
	tests[`units of every kind are after each tick as one by one, {i}`] = function()
		local kinds, count, lost = {}, 0, 0
		for seed = i * 10, i * 10 + 1 do
			local java = without(function()
				return play(seed, 60, rules)
			end)
			same(play(seed, 60, rules), java, `seed {seed}`)
			lost += java.lost
			for kind in java.kinds do
				if not kinds[kind] then
					kinds[kind] = true
					count += 1
				end
			end
		end
		assert.truthy(count > 30, `only {count} kinds`)
		assert.truthy(lost > 5, `only {lost} died`)
	end
end

tests["the next tile that a field keeps is the one it would find, also once walls are built and torn down"] = function()
	local rand = Rand.new(5)
	local world = World.create({ map = map(rand), rules = { waveTimer = false, canGameOver = false }, seed = 5 })
	local ok, why = pcall(function()
		local finder = Vars.pathfinder
		local fields = {
			finder:getField(Team.crux, Pathfinder.costGround, Pathfinder.fieldCore),
			finder:getField(Team.crux, Pathfinder.costLegs, Pathfinder.fieldCore),
		}
		world:step(30)
		local doors: { any } = {}
		for _ = 1, 150 do
			local tile = Vars.world:tile(rand:randomInt(10, WIDTH - 12), rand:randomInt(0, HEIGHT - 1))
			if tile.build == nil and tile:block() == Vars.content:block("air") then
				tile:setNet(Vars.content:block("door"), Team.derelict, 0)
				local door = tile.build
				if door ~= nil then
					-- not on a floor that is solid itself
					door.open = true
					if not tile:solid() then
						table.insert(doors, door)
					end
					door.open = false
				end
			end
		end
		world:step(30)
		-- the same are asked for each time: some next to a door, some anywhere
		local places = {}
		for i = 1, 120 do
			local door = doors[i]
			places[i] = if door ~= nil
				then Vars.world:tile(door.tile.x + rand:randomInt(-1, 1), door.tile.y + rand:randomInt(-1, 1))
				else Vars.world:tile(rand:randomInt(0, WIDTH - 1), rand:randomInt(0, HEIGHT - 1))
		end
		local kept, moved = 0, 0
		local was: { [string]: any } = {}
		for round = 1, 40 do
			for f, field in fields do
				for _, tile in places do
					local first = finder:getTargetTile(tile, field)
					local again = finder:getTargetTile(tile, field)
					kept += if field.hasComplete then 1 else 0
					-- as if it had never been asked
					local nexts = field.nexts
					field.nexts, field.nextsCompleted = {}, -1
					local fresh = finder:getTargetTile(tile, field)
					field.nexts, field.nextsCompleted = nexts, field.completed
					assert.truthy(
						first == fresh and again == fresh,
						`round {round}, field {f}, tile {tile.x}, {tile.y}`
					)
					local key = `{f} {tile:pos()}`
					moved += if was[key] ~= nil and was[key] ~= fresh then 1 else 0
					was[key] = fresh
				end
			end
			if round % 3 == 0 then
				-- the fields hear of what was built
				world:step(8)
			elseif round % 3 == 1 then
				-- a door that opens or closes makes its own tile passable or not
				for _, door in doors do
					door.open = not door.open
					finder:updateTile(door.tile)
				end
			else
				for _ = 1, 6 do
					local tile = Vars.world:tile(rand:randomInt(10, WIDTH - 12), rand:randomInt(0, HEIGHT - 1))
					if tile.build == nil and tile:block() == Vars.content:block("air") then
						tile:setNet(Vars.content:block("thorium-wall"), Team.derelict, 0)
					elseif tile.build ~= nil and tile:block() ~= Vars.content:block("door") then
						tile:setNet(Vars.content:block("air"))
					end
				end
			end
		end
		assert.truthy(kept > 5000 and moved > 50, `{kept} kept, {moved} moved`)
	end)
	world:close()
	if not ok then
		error(why, 0)
	end
end

tests["a unit that saw a free way sees the wall that is built there"] = function()
	local world = World.create({
		map = {
			width = WIDTH,
			height = HEIGHT,
			floor = "stone",
			blocks = { { block = "core-shard", x = 4, y = 4 } },
		},
		rules = { waveTimer = false, canGameOver = false },
		seed = 1,
	} :: any)
	local ok, why = pcall(function()
		local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 160, 160)
		local goal = Vec2.new(400, 160)
		local paths = Vars.controlPath
		local function free(): boolean
			local found = paths:getPathPosition(unit, goal)
			local is = found.move and found.dest.x == 400 and found.dest.y == 160
			-- as if it had never been asked
			table.clear(paths.rays)
			paths.unitRequests:clear()
			found = paths:getPathPosition(unit, goal)
			assert.equal(is, found.move and found.dest.x == 400 and found.dest.y == 160)
			return is
		end
		assert.truthy(free() and free(), "nothing in its way")
		assert.truthy(next(paths.rays) ~= nil, "which it keeps")
		local wall = Vars.world:tile(35, 20)
		wall:setNet(Vars.content:block("thorium-wall"), Team.crux, 0)
		assert.truthy(not free(), "a wall")
		wall:setNet(Vars.content:block("air"))
		unit:set(160, 240)
		assert.truthy(free(), "from elsewhere")
		Vars.world:tile(30, 25):setNet(Vars.content:block("thorium-wall"), Team.sharded, 0)
		free()
		unit.team = Team.crux
		free()
	end)
	world:close()
	if not ok then
		error(why, 0)
	end
end

tests["a unit goes where one goes that keeps nothing of its ways, among walls and near where it ends"] = function()
	local rand = Rand.new(5)
	local blocks: { any } = { { block = "core-shard", x = 4, y = 4 } }
	local ground = {}
	for _ = 1, 60 do
		-- a hole, which alone stops one with legs, and beside which a tile costs it nothing
		local x, y = rand:randomInt(12, 50), rand:randomInt(6, 42)
		table.insert(ground, { x = x, y = y, x2 = x, y2 = y, floor = "space" })
	end
	for x = 12, 50, 3 do
		for y = 6, 42, 3 do
			if rand:randomInt(3) > 0 then
				table.insert(blocks, { block = "stone-wall", x = x + rand:randomInt(1), y = y + rand:randomInt(1) })
			end
		end
	end
	local world = World.create({
		map = { width = WIDTH, height = HEIGHT, floor = "stone", ground = ground, blocks = blocks },
		rules = { waveTimer = false, canGameOver = false },
		seed = 1,
	} :: any)
	-- Upstream's costs all make a tile beside a wall dear, so who sees a free way there sees one near its goal, too. A cost that somebody adds
	-- needn't: near its goal a unit sees what is beside its way, and then asks for a way.
	local costs, arkyid = ControlPathfinder.costTypes, Vars.content:unit("arkyid")
	local costId, pathCost = arkyid.pathCostId, ControlPathfinder.costLegs
	costs:add(function(team: number, tile: number): number
		return if pathCost(team, tile) < 0 then -1 else 1
	end)
	arkyid.pathCostId = costs.size - 1
	local ok, why = pcall(function()
		local units = {}
		for _, name in { "dagger", "atrax", "arkyid" } do
			table.insert(units, Vars.content:unit(name):spawn(Team.sharded, 160, 160))
		end
		local paths = Vars.controlPath
		local keptOnes, asked, wrong = 0, 0, {}
		local function ask(unit: any, goal: any): string
			local found = paths:getPathPosition(unit, goal)
			return `{found.move} {found.unreachable} {found.dest.x} {found.dest.y} {found.next}`
		end
		for round = 1, 500 do
			local unit = units[rand:randomInt(1, #units)]
			local x, y = rand:randomInt(12, 50), rand:randomInt(6, 42)
			if Vars.world:tile(x, y):solid() then
				continue
			end
			local goal = Vec2.new((x + rand:randomInt(-12, 12)) * 8, (y + rand:randomInt(-12, 12)) * 8)
			if round % 3 > 0 then
				-- as far as what counts as near
				goal:trns(rand:random(360), 20):add(x * 8, y * 8)
			end
			paths.unitRequests:clear()
			table.clear(paths.rays)
			for step = 1, 8 do
				-- about its tile, so that it comes near its goal and goes again
				unit:set(x * 8 + rand:range(3.9), y * 8 + rand:range(3.9))
				local before = paths.rays[unit]
				local got = ask(unit, goal)
				local kept = paths.rays[unit]
				paths.rays[unit] = nil
				local want = ask(unit, goal)
				paths.rays[unit] = kept
				asked += 1
				keptOnes += if before ~= nil then 1 else 0
				if got ~= want then
					table.insert(wrong, `round {round}, step {step}: {got}, not {want}`)
				end
			end
		end
		assert.none(wrong, "what differs")
		assert.truthy(keptOnes > 200 and asked - keptOnes > 200, `{keptOnes} of {asked}`)
	end)
	arkyid.pathCostId = costId
	costs:pop()
	world:close()
	if not ok then
		error(why, 0)
	end
end

return keep({ Vars, Vars.state, Groups.unit, Pathfinder, ControlPathfinder }, tests)
