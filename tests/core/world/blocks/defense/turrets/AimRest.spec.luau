--!strict
-- Rodustry: original file (GPL-3.0).
-- A turret that has its target and waits for its next shot is passed over, and what it would have done is made up for
-- (AimRest.luau), by where the target has been (Marks.luau). Here units walk by turrets, and all that may end such a rest happens to
-- them: every turret, unit and bullet is what it would be if nothing rested, whoever looks at them and however rarely.
local Api = require("../../../../../../src/api")
local Groups: any = require("../../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../../src/core/logic/LAccess")
local Marks: any = require("../../../../../../src/core/entities/Marks")
local NetConnection: any = require("../../../../../../src/core/net/NetConnection")
local Num = require("../../../../../../src/core/java/Num")
local Squares: any = require("../../../../../../src/core/entities/Squares")
local Team: any = require("../../../../../../src/core/game/Team")
local Teams: any = require("../../../../../../src/core/game/Teams")
local Time = require("../../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../../src/core/Vars")
local assert = require("../../../../../assert")
local check = require("../../../../../../tools/bases/check")
local heap = require("../../../../../../tools/memory/heap")
local keep = require("../../../../../keep")

local function load(path: string): any
	return (require :: any)("../../../../../../" .. path)
end

type Placed = { string | number }
-- What stands in the world, in the order of their updates, with what it shoots.
local TURRETS: { Placed } = {
	{ "duo", 20, 20, "graphite" },
	{ "duo", 22, 20, "silicon" },
	{ "hail", 24, 20, "graphite" },
	{ "scatter", 27, 20, "scrap" },
	{ "lancer", 30, 20 },
	{ "arc", 33, 20 },
	{ "salvo", 36, 20, "graphite" },
	{ "mender", 38, 20 },
	{ "ripple", 40, 20, "graphite" },
	{ "cyclone", 44, 20, "metaglass" },
	{ "fuse", 30, 24, "copper" },
	{ "swarmer", 48, 20, "pyratite" },
}

local function at(x: number, y: number): any
	local build = Vars.world:build(x, y)
	assert.truthy(build, `nothing stands at {x}, {y}`)
	return build
end

local function arm(one: Placed)
	local turret, item = at(one[2] :: number, one[3] :: number), Vars.content:item(one[4])
	for _ = 1, 40 do
		if turret:acceptItem(turret, item) then
			turret:handleItem(turret, item)
		end
	end
end

local function open(turrets: { Placed }): any
	local blocks: { any } = { { block = "core-shard", x = 5, y = 50, team = "sharded" } }
	for _, one in turrets do
		table.insert(blocks, { block = one[1], x = one[2], y = one[3], team = "sharded" })
	end
	-- Idle asks one of those that rest in each tick, in turn (tidy): with few others no turret would rest for long.
	for i = 0, 59 do
		table.insert(blocks, { block = "mender", x = 15 + i, y = 55, team = "sharded" })
	end
	table.insert(blocks, { block = "power-source", x = 32, y = 16, team = "sharded" })
	local world =
		Api.createWorld({ map = { width = 80, height = 60, blocks = blocks } :: any, mode = "survival", seed = 3 })
	for _, one in turrets do
		local turret = at(one[2] :: number, one[3] :: number)
		-- nobody shoots them down
		turret.health = 1e6
		if one[1] == "mender" then
			continue
		elseif one[4] ~= nil then
			arm(one)
		else
			at(32, 16):configured(nil, turret:pos())
		end
	end
	return world
end

local function enemy(name: string, x: number, y: number, health: number): any
	local unit = Vars.content:unit(name):spawn(Team.crux, x * 8, y * 8)
	unit.health = health
	return unit
end

-- All that an update of a turret writes, and what others make of it.
local function state(build: any): string
	Idle.settled(build)
	local unit = build:unit()
	return `{build.block.name} {build.reloadCounter} {build.rotationField} {build.rotation} {build.shootWarmup} {build.warmupHold} `
		.. `{build.curRecoil} {build.heat} {build.recoilOffset.x} {build.recoilOffset.y} {build.targetPos.x} {build.targetPos.y} `
		.. `{build.wasShooting} {build.isShootingField} {build.totalAmmo} {build.totalShots} {build.queuedBullets} {build.charge} `
		.. `{unit.rotation} {unit.aimX} {unit.aimY} {build.target and build.target.id}`
end

-- What happens to the units and the turrets, by the update before which it does. `units` are those that were spawned, in order.
local HAPPENS: { [number]: (units: any) -> () } = {
	[1] = function(units)
		table.insert(units, enemy("dagger", 28, 32, 1e6))
		table.insert(units, enemy("mace", 40, 34, 1e6))
		table.insert(units, enemy("flare", 34, 30, 1e6))
	end,
	-- elsewhere at once, by a processor and by nobody who tells
	[90] = function(units)
		units[1]:setProp(LAccess.x, 34)
	end,
	[120] = function(units)
		units[1]:set(26 * 8, 33 * 8)
	end,
	-- thrown, and slowed again
	[150] = function(units)
		units[2]:impulse(4000, 2500)
	end,
	-- cooled
	[180] = function()
		at(22, 20).liquids:add(Vars.content:liquid("water"), 8)
		at(40, 20).liquids:add(Vars.content:liquid("cryofluid"), 12)
	end,
	-- other ammo
	[200] = function()
		for _, x in { 20, 24 } do
			at(x, 20):handleItem(at(x, 20), Vars.content:item("silicon"))
		end
	end,
	-- without power, and with it again
	[230] = function()
		at(32, 16):configured(nil, at(30, 20):pos())
	end,
	[260] = function()
		at(32, 16):configured(nil, at(30, 20):pos())
	end,
	[280] = function()
		at(36, 20):applyBoost(1.5, 40)
		at(27, 20):applySlowdown(0.5, 30)
	end,
	-- changes sides: a target no more
	[310] = function(units)
		units[2]:setTeam(Team.sharded)
	end,
	[315] = function(units)
		units[2]:setProp(LAccess.team, 0)
		units[2]:setPropObject(LAccess.team, Team.crux)
	end,
	-- controlled by a processor
	[340] = function()
		at(22, 20):control(LAccess.shoot, 60 * 8, 40 * 8, 1, 0)
	end,
	[360] = function()
		at(40, 20):control(LAccess.enabled, 0, 0, 0, 0)
	end,
	[390] = function()
		at(40, 20):control(LAccess.enabled, 1, 0, 0, 0)
	end,
	[410] = function(units)
		table.insert(units, enemy("horizon", 36, 36, 1e6))
	end,
	-- those that the turrets kill, one after the other
	[430] = function(units)
		for x = 26, 40, 2 do
			table.insert(units, enemy("dagger", x, 33, 60))
		end
	end,
	-- one turret less, and one that is torn down in the world's update
	[470] = function()
		at(24, 20).tile:remove()
	end,
	[480] = function()
		at(44, 20):kill()
	end,
	-- far away
	[520] = function(units)
		units[2]:set(75 * 8, 55 * 8)
	end,
	[540] = function(units)
		units[2]:set(35 * 8, 30 * 8)
	end,
}
-- And in the midst of an update, by a building that comes after some of the turrets and before others, as a processor or a shot does it.
local DURING: { [number]: (units: any) -> () } = {
	[100] = function(units)
		units[1]:setProp(LAccess.x, 27)
	end,
	[105] = function(units)
		units[2]:setProp(LAccess.y, 31)
	end,
	[160] = function(units)
		units[2]:setPropObject(LAccess.team, Team.sharded)
	end,
	[161] = function(units)
		units[2]:setPropObject(LAccess.team, Team.crux)
	end,
	[400] = function(units)
		units[3]:remove()
	end,
	[425] = function(units)
		units[1]:kill()
	end,
	[500] = function()
		at(36, 20).tile:remove()
	end,
}
-- Those in the air fall for a while once they are dead, and the others are gone at once.
for i = 0, 4 do
	local when, air = 550 + i * 30, i % 2 == 0
	HAPPENS[when] = function(units)
		for _, one in TURRETS do
			if one[4] ~= nil and Vars.world:build(one[2], one[3]) ~= nil then
				arm(one)
			end
		end
		local unit = enemy(if air then "horizon" else "mace", 38, 25, 1e6)
		unit:apply(Vars.content:statusEffect("unmoving"), 1e9)
		units.near = unit
	end
	DURING[when + 27] = function(units)
		if air then
			units.near:kill()
		else
			units.near:remove()
		end
	end
end
local UPDATES = 700

type Way = {
	resting: boolean,
	-- every so many updates all of it is read
	every: number,
	-- how many ticks each update has
	length: (update: number) -> number,
	watch: boolean?,
	-- none for the units' own fight above
	scene: Scene?,
}
type Happens = { [number]: (units: any) -> () }
type Scene = { turrets: { Placed }, happens: Happens, during: Happens, updates: number }
local FIGHT: Scene = { turrets = TURRETS, happens = HAPPENS, during = DURING, updates = UPDATES }

local function play(way: Way): ({ string }, { [string]: number }, any)
	Idle.on = way.resting
	local scene = way.scene or FIGHT
	local world = open(scene.turrets)
	local lines, updates = {}, {}
	local checked = if way.watch then check(load) else nil
	local ok, err = pcall(function()
		for _, build in Groups.build do
			local name, update = build.block.name, build.updateTile
			build.updateTile = function(self: any)
				updates[name] = (updates[name] or 0) + 1
				update(self)
			end
		end
		local units, now = {}, 0
		local mender = at(38, 20)
		mender.idleFor = function()
			return 0
		end
		mender.updateTile = function()
			local happens = scene.during[now]
			-- once, though a building less before it has it updated again
			now = 0
			if happens ~= nil then
				happens(units)
			end
		end
		for tick = 1, scene.updates do
			now = tick
			local happens = scene.happens[tick]
			if happens ~= nil then
				happens(units)
			end
			local length = way.length(tick)
			world:step(length, length)
			if tick % way.every == 0 then
				local line = {}
				for _, build in Groups.build do
					if build.reloadCounter ~= nil then
						table.insert(line, state(build))
					end
				end
				table.insert(line, world:hash())
				lines[tick] = table.concat(line, "\n")
			end
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return lines, updates, checked
end

local LENGTHS: { [string]: (update: number) -> number } = {
	["of one length"] = function()
		return 1
	end,
	["of any length"] = function(update: number)
		return if update % 37 == 0 then 4 elseif update % 101 < 50 then 1 else 1 + update * 7 % 3
	end,
}

local tests: { [string]: () -> () } = {}
for name, length in LENGTHS do
	tests[`a fight is the same whether turrets rest while they aim or not, with updates {name}`] = function()
		local plain, all = play({ resting = false, every = 1, length = length })
		for _, every in { 1, 23 } do
			local rested, some = play({ resting = true, every = every, length = length })
			for tick = every, UPDATES, every do
				assert.equal(rested[tick], plain[tick], `after {tick} updates, read every {every}`)
			end
			for _, block in { "ripple", "cyclone", "hail" } do
				assert.truthy(some[block] < all[block] * 0.6, `{block}: {some[block]} updates of {all[block]}`)
			end
		end
	end
	tests[`a rest is what the updates would have been, with updates {name}`] = function()
		local _, _, checked = play({ resting = true, every = 50, length = length, watch = true })
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		assert.truthy((checked.checked.ripple or 0) > 50, `ripple was checked {checked.checked.ripple or 0} times`)
	end
end

-- Enemy buildings that stand in reach, small and large, a wall that has no updates and a belt that has: one of them is the target of each
-- turret in turn, and all that ends that happens to them.
local function wall(block: string, x: number, y: number, team: any?)
	Vars.world:tile(x, y):setBlock(Vars.content:block(block), team or Team.crux, 0)
	at(x, y).health = 1e6
end
local SIEGE: Scene = {
	turrets = {
		{ "duo", 20, 20, "graphite" },
		{ "hail", 24, 20, "graphite" },
		{ "lancer", 30, 20 },
		{ "arc", 33, 20 },
		{ "mender", 38, 20 },
		{ "salvo", 36, 20, "graphite" },
		{ "ripple", 40, 20, "graphite" },
		{ "duo", 34, 23, "silicon" },
		{ "hail", 31, 23, "graphite" },
	},
	updates = 400,
	happens = {
		[1] = function()
			wall("thorium-wall-large", 33, 28)
			wall("copper-wall", 24, 27)
		end,
		-- gone, before all of them and while they rest
		[70] = function()
			at(33, 28).tile:remove()
		end,
		[75] = function()
			wall("titanium-wall-large", 33, 28)
		end,
		-- changes sides, and back
		[110] = function()
			at(33, 28):changeTeam(Team.sharded)
		end,
		[118] = function()
			at(33, 28):changeTeam(Team.crux)
		end,
		-- another in its place
		[150] = function()
			wall("copper-wall-large", 33, 28)
		end,
		-- a unit comes, which goes first
		[185] = function(units)
			table.insert(units, enemy("dagger", 32, 30, 1e6))
		end,
		[215] = function(units)
			units[1]:remove()
		end,
		[240] = function()
			at(32, 16):configured(nil, at(30, 20):pos())
			at(36, 20):applyBoost(1.5, 40)
			at(40, 20):applySlowdown(0.5, 30)
		end,
		[262] = function()
			at(32, 16):configured(nil, at(30, 20):pos())
		end,
		-- they shoot it down themselves
		[300] = function()
			at(33, 28).health = 60
			at(24, 27).health = 20
		end,
		-- what isn't a wall goes first
		[340] = function()
			wall("router", 32, 27)
			wall("conveyor", 28, 28)
		end,
	},
	-- in the midst of an update, after some of the turrets and before others
	during = {
		[95] = function()
			at(33, 28):kill()
			wall("titanium-wall-large", 33, 28)
		end,
		[173] = function()
			wall("titanium-wall-large", 33, 28)
		end,
		[280] = function()
			at(33, 28):kill()
		end,
		[284] = function()
			wall("copper-wall-large", 33, 28)
		end,
		[380] = function()
			at(32, 27).tile:remove()
		end,
	},
}
-- It changes sides for one update, again and again: whoever comes after sees it at once, wherever they are in their rests.
for _, when in { 28, 44, 61, 126, 133, 141, 164, 312, 327 } do
	local before = SIEGE.during[when]
	SIEGE.during[when] = function(units)
		at(33, 28):changeTeam(Team.sharded)
		if before ~= nil then
			before(units)
		end
	end
	SIEGE.during[when + 1] = function()
		at(33, 28):changeTeam(Team.crux)
	end
end
for name, length in LENGTHS do
	tests[`turrets that shoot at buildings are the same whether they rest or not, with updates {name}`] = function()
		local plain, all = play({ resting = false, every = 1, length = length, scene = SIEGE })
		for _, every in { 1, 23 } do
			local rested, some = play({ resting = true, every = every, length = length, scene = SIEGE })
			for tick = every, SIEGE.updates, every do
				assert.equal(rested[tick], plain[tick], `after {tick} updates, read every {every}`)
			end
			for _, block in { "ripple", "arc", "hail" } do
				assert.truthy(some[block] < all[block] * 0.65, `{block}: {some[block]} updates of {all[block]}`)
			end
		end
		local _, _, checked = play({ resting = true, every = 50, length = length, watch = true, scene = SIEGE })
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		assert.truthy((checked.checked.arc or 0) > 50, `arc was checked {checked.checked.arc or 0} times`)
	end
end

tests["a turret that rests goes by how large a building was that is torn down at the edge of its range"] = function()
	local function shoots(resting: boolean): (string, boolean, boolean)
		Idle.on = resting
		local world = open({ { "salvo", 36, 20, "copper" } })
		local line, rested, shooting = "", false, false
		local ok, err = pcall(function()
			-- 194.65 away: the salvo reaches 190, and a 1.9th of the wall's 16
			wall("thorium-wall-large", 40, 44)
			local salvo = at(36, 20)
			assert.equal(salvo:range(), 190)
			for _ = 1, 200 do
				world:step(1)
				if salvo.totalShots >= 8 and salvo.queuedBullets == 0 then
					break
				end
			end
			world:step(4)
			rested = Idle.rests(salvo)
			at(40, 44).tile:remove()
			line, shooting = state(salvo), salvo.wasShooting
		end)
		world:close()
		Idle.on = true
		assert.truthy(ok, err)
		return line, rested, shooting
	end
	local plain, _, shooting = shoots(false)
	local line, rested = shoots(true)
	assert.equal(line, plain)
	assert.truthy(rested and shooting, "it rests, and has its aim on the wall")
end

-- With many teams a server notes where units are (src/core/entities/Squares), and turrets look there. A rest moves nobody, so it has nothing to tell.
tests["a fight is the same with rests and units found by squares as with neither"] = function()
	local many = Teams.MANY
	local ok, err = pcall(function()
		Teams.MANY = math.huge
		local plain = play({ resting = false, every = 23, length = LENGTHS["of any length"] })
		Teams.MANY = 0
		local noted = 0
		local rested, some = play({
			resting = true,
			every = 23,
			length = function(update)
				noted += if Squares.owned() == Vars.state.teams.number then 1 else 0
				return LENGTHS["of any length"](update)
			end,
		})
		assert.truthy(noted > UPDATES * 0.9, `units were noted in {noted} updates`)
		assert.truthy(some.ripple > 0, "turrets were updated")
		for tick = 23, UPDATES, 23 do
			assert.equal(rested[tick], plain[tick], `after {tick} updates`)
		end
	end)
	Teams.MANY = many
	assert.truthy(ok, err)
end

-- How a unit is led around a turret: by how many radians in each tick, where the turret can turn by `turn`. With `turns` it can only by so
-- many degrees.
type Course = { distance: number, turns: number?, by: (tick: number, turn: number) -> number }
local COURSES: { [string]: Course } = {
	["now faster and now slower than it can"] = {
		distance = 45,
		by = function(tick, turn)
			return turn * (if tick % 90 < 30 then 1.2 + tick // 300 * 0.7 else 0.1 + tick // 300 * 0.1)
		end,
	},
	["and gets faster little by little"] = {
		distance = 45,
		turns = 1,
		by = function(tick, turn)
			return turn * (0.8 + 0.7 * math.sin(tick / 60))
		end,
	},
	["and jumps"] = {
		distance = 80,
		by = function(tick)
			-- twice between two looks at it, once in a while
			return if tick % 37 == 0 or tick % 14 == 1 or tick % 14 == 6 then 0.3 else 0.001
		end,
	},
}

local function circle(resting: boolean, one: Placed, course: Course): ({ string }, number)
	Idle.on = resting
	local world = open({ one })
	local block = Vars.content:block(one[1])
	local lines, was, rests = {}, block.rotateSpeed, 0
	local ok, err = pcall(function()
		local turret = at(one[2] :: number, one[3] :: number)
		block.rotateSpeed = course.turns or was
		local unit = enemy("dagger", 40, 34, 1e6)
		local angle = 90
		for tick = 1, 500 do
			angle += course.by(tick, math.rad(block.rotateSpeed))
			unit:set(turret.x + course.distance * math.cos(angle), turret.y + course.distance * math.sin(angle))
			world:step(1)
			rests += if turret.follows and Idle.rests(turret) then 1 else 0
			if tick % 7 == 0 then
				table.insert(lines, `{tick}: {state(turret)}`)
			end
		end
	end)
	block.rotateSpeed = was
	world:close()
	assert.truthy(ok, err)
	return lines, rests
end

local CIRCLES: { { any } } = {
	{ { "hail", 31, 20, "graphite" }, "now faster and now slower than it can" },
	{ { "hail", 31, 20, "graphite" }, "and gets faster little by little" },
	{ { "hail", 31, 20, "graphite" }, "and jumps" },
	-- it allows for the time that it charges
	{ { "lancer", 31, 20 }, "now faster and now slower than it can" },
	-- it aims at where the target is
	{ { "arc", 31, 20 }, "and jumps" },
}
for _, circles in CIRCLES do
	local one: Placed, name: string = circles[1], circles[2]
	tests[`one of {one[1]} turns after what goes around it {name} as if it never rested`] = function()
		local rested, rests = circle(true, one, COURSES[name])
		for i, line in circle(false, one, COURSES[name]) do
			assert.equal(rested[i], line)
		end
		assert.truthy(rests > 100, `it rested in {rests} ticks`)
	end
end

-- What is left of a world like that once it is closed, and an empty one has run in its place.
local function leftOf(resting: boolean): string
	Idle.on = resting
	local probe: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
	local function run(turrets: { Placed }): any
		local world = open(turrets)
		if #turrets > 0 then
			local unit, other = enemy("dagger", 28, 32, 1e6), enemy("dagger", 40, 32, 1e6)
			probe[unit], probe[other] = "unit", "other"
			for _, one in turrets do
				probe[at(one[2] :: number, one[3] :: number)] = one[1] :: string
			end
			world:step(60)
			local followed = 0
			for _, one in { unit, other } do
				followed += if one.mark then #one.mark.by else 0
			end
			assert.equal(followed > 0, resting, "somebody follows them")
			unit:remove()
			at(40, 20).tile:remove()
			world:step(2)
			assert.truthy(not unit.mark, "nobody follows one that is gone")
		end
		return world
	end
	run(TURRETS):close()
	local empty = run({})
	empty:step(120)
	heap.collect()
	local names = {}
	for _, name in probe do
		table.insert(names, name)
	end
	empty:close()
	table.sort(names)
	return table.concat(names, " ")
end

tests["a processor reads how a turret is turned, where it aims and how far it has reloaded, while it rests"] = function()
	local SENSORS = { "rotation", "shootX", "shootY", "progress", "shooting", "ammo" }
	local function reads(resting: boolean, sensor: string): { number }
		Idle.on = resting
		local world = open({ { "ripple", 40, 20, "graphite" } })
		local out, rested = {}, 0
		local ok, err = pcall(function()
			enemy("dagger", 40, 40, 1e6)
			for _ = 1, 90 do
				world:step(1)
				rested += if Idle.rests(at(40, 20)) then 1 else 0
				table.insert(out, at(40, 20):sense(LAccess[sensor]))
			end
		end)
		world:close()
		Idle.on = true
		assert.truthy(ok, err)
		assert.truthy(not resting or rested > 20, `it rested in {rested}`)
		return out
	end
	for _, sensor in SENSORS do
		local plain, rested = reads(false, sensor), reads(true, sensor)
		for i, value in plain do
			assert.equal(rested[i], value, `@{sensor} after update {i}`)
		end
	end
end

-- A shield projector pushes enemies out in its own update, among those of the turrets.
tests["a turret aims at a unit where a shield has pushed it, as if it never rested"] = function()
	local function aims(resting: boolean): { string }
		Idle.on = resting
		local world =
			open({ { "ripple", 27, 20, "graphite" }, { "shield-projector", 34, 20 }, { "ripple", 41, 20, "graphite" } })
		local out, rested = {}, 0
		local ok, err = pcall(function()
			local shield = at(34, 20)
			world:step(120)
			assert.truthy(shield:radius() > 60, "the shield is up")
			local unit = enemy("dagger", 34, 20 + shield:radius() / 8 + 1, 1e6)
			for i = 1, 90 do
				-- it walks on into it
				unit.vel:set(0, -0.8)
				world:step(1)
				rested += if Idle.rests(at(27, 20)) and Idle.rests(at(41, 20)) then 1 else 0
				-- what looks settles them, so it is seldom
				table.insert(out, if i % 5 == 0 then `{state(at(27, 20))} {state(at(41, 20))}` else "")
			end
		end)
		world:close()
		Idle.on = true
		assert.truthy(ok, err)
		assert.truthy(not resting or rested > 10, `they rested in {rested}`)
		return out
	end
	local plain, rested = aims(false), aims(true)
	for i, held in plain do
		assert.equal(rested[i], held, `after update {i}`)
	end
end

-- A tractor beam moves a player's unit itself, in its own update (impulseNet). Before the next one it goes back to where the player's game
-- last had it, so only who is updated after the beam sees the pull.
tests["a turret aims at a player's unit where a tractor beam has pulled it, as if it never rested"] = function()
	local function aims(resting: boolean): { string }
		Idle.on = resting
		local world = open({ { "salvo", 27, 20, "graphite" }, { "parallax", 34, 20 }, { "salvo", 41, 20, "graphite" } })
		local out, rested, pulled = {}, 0, 0
		local ok, err = pcall(function()
			assert.truthy(world:join({ id = "a", name = "a", team = "crux" }))
			local player = Groups.player:first()
			local con = setmetatable({ send = function() end, close = function() end }, NetConnection)
			NetConnection.construct(con, "nobody")
			player.con = con
			local unit = enemy("alpha", 34, 34, 1e6)
			player:setUnit(unit)
			-- the beam has power from the 60th on: nobody rests who aims at what it pulls
			at(32, 16):configured(nil, at(34, 20):pos())
			for i = 1, 90 do
				if i == 60 then
					at(32, 16):configured(nil, at(34, 20):pos())
				end
				world:step(1)
				pulled += if unit.y < 34 * 8 then 1 else 0
				rested += if Idle.rests(at(27, 20)) and Idle.rests(at(41, 20)) then 1 else 0
				-- what looks settles them, so it is seldom
				table.insert(out, if i % 5 == 0 then `{state(at(27, 20))} {state(at(41, 20))}` else "")
			end
			assert.equal(unit:isRemote(), true)
		end)
		world:close()
		Idle.on = true
		assert.truthy(ok, err)
		assert.truthy(pulled > 20, `it was pulled in {pulled}`)
		assert.truthy(not resting or rested > 10, `they rested in {rested}`)
		return out
	end
	local plain, rested = aims(false), aims(true)
	for i, held in plain do
		assert.equal(rested[i], held, `after update {i}`)
	end
end

-- What a target dummy is set to reaches its unit in its own update, among those of the turrets.
tests["a turret lets go of a target dummy that changes its team, as if it never rested"] = function()
	local function aims(resting: boolean): { string }
		Idle.on = resting
		local world = open({ { "salvo", 27, 20, "graphite" } })
		local out, rested = {}, false
		local ok, err = pcall(function()
			Vars.world:tile(34, 30):setBlock(Vars.content:block("target-dummy"), Team.sharded, 0)
			Vars.world:tile(41, 20):setBlock(Vars.content:block("salvo"), Team.sharded, 0)
			at(41, 20).health = 1e6
			arm({ "salvo", 41, 20, "graphite" })
			local dummy = at(34, 30)
			for i = 1, 90 do
				-- the enemy's, its own again, and so on
				if i % 23 == 1 then
					rested = rested or Idle.rests(at(41, 20))
					dummy:configured(nil, { 1 - i // 23 % 2, 0, 0, 120, Num.floatToIntBits(8) })
				end
				world:step(1)
				table.insert(out, if i % 23 == 1 then `{state(at(27, 20))} {state(at(41, 20))}` else "")
			end
		end)
		world:close()
		Idle.on = true
		assert.truthy(ok, err)
		assert.equal(rested, resting, "it rests as its target changes")
		return out
	end
	local plain, rested = aims(false), aims(true)
	for i, held in plain do
		assert.equal(rested[i], held, `after update {i}`)
	end
end

-- A shot of a diffuse takes 3. If less is left of the kind it shoots, the next update puts another in its place (Turret.hasAmmo). What the
-- sources beside it fill in before that goes by the order that the shot left.
tests["what a turret shoots next goes by the ammo it had left, as if it never rested"] = function()
	local function shoots(resting: boolean): { string }
		Idle.on = resting
		local sources: { Placed } = {
			{ "item-source", 38, 20, "graphite" },
			{ "item-source", 42, 20, "oxide" },
			{ "item-source", 40, 22, "silicon" },
		}
		local world = open({ { "diffuse", 40, 20 }, table.unpack(sources) })
		local out = {}
		local ok, err = pcall(function()
			for _, one in sources do
				at(one[2] :: number, one[3] :: number):configured(nil, Vars.content:item(one[4]))
			end
			local unit = enemy("dagger", 40, 30, 1e6)
			for _ = 1, 120 do
				unit:set(40 * 8, 30 * 8)
				world:step(1)
				local held = {}
				for _, entry in at(40, 20).ammo do
					table.insert(held, `{entry.item.name} {entry.amount}`)
				end
				table.insert(out, table.concat(held, ", "))
			end
		end)
		world:close()
		Idle.on = true
		assert.truthy(ok, err)
		return out
	end
	local plain, rested = shoots(false), shoots(true)
	for i, held in plain do
		assert.equal(rested[i], held, `after update {i}`)
	end
end

tests["a rest holds nothing of a unit, a turret or a world that is gone"] = function()
	-- what Damage and Units found last stays with them until they look again, as upstream
	assert.equal(leftOf(true), leftOf(false))
end

tests["one that has rested wakes for ticks so short that a rest would take more of them than are kept"] = function()
	Idle.on = true
	local world = open({ { "ripple", 40, 20, "graphite" } })
	local ok, err = pcall(function()
		enemy("dagger", 40, 34, 1e6)
		world:step(40)
		local idle, ripple = Groups.build.idle, at(40, 20)
		assert.equal(#idle.marked, 1)
		assert.truthy(Idle.rests(ripple), "it rests")
		Marks.look(idle.marked, Marks.SHORTEST)
		assert.truthy(Idle.rests(ripple), "it still does")
		Marks.look(idle.marked, Marks.SHORTEST - 0.1)
		assert.truthy(not Idle.rests(ripple), "it is awake")
		assert.equal(#idle.marked, 0)
	end)
	world:close()
	assert.truthy(ok, err)
end

return keep({ Idle, Marks, Time, Vars }, tests)
