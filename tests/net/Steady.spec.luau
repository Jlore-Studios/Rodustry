--!strict
-- Rodustry: original file (GPL-3.0).
-- Units that a server passes over (src/net/Steady): how far a client that hears of them less often may be from one that hears of all, that it is
-- as told again right after whatever a player can see of a unit changed, and that all is as ever with few units.
local Api = require("../../src/api")
local CommandAI: any = require("../../src/core/ai/types/CommandAI")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local CrowdUnits: any = require("../../src/view/CrowdUnits")
local LateTree: any = require("../../src/core/entities/LateTree")
local EntityIO: any = require("../../src/core/entities/EntityIO")
local FarUnits: any = require("../../src/view/FarUnits")
local Groups: any = require("../../src/core/gen/Groups")
local Items: any = require("../../src/core/content/Items")
local NetClient: any = require("../../src/core/core/NetClient")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Steady = require("../../src/net/Steady")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local UnitSteps: any = require("../../src/view/UnitSteps")
local Vars: any = require("../../src/core/Vars")
local Vec2: any = require("../../src/core/arc/math/geom/Vec2")
local assert = require("../assert")
local gameclient = require("../gameclient")
local keep = require("../keep")

-- The milliseconds between two snapshots.
local SPACING = 200
local FOREVER = math.huge

type Seen = { [number]: { [string]: any } }
-- What the server sent in a tick, and in a tick with a snapshot the units as they were.
type Tick = { sent: { any }, units: Seen?, at: number }

local function seen(): Seen
	local out: Seen = {}
	for _, unit in Groups.unit do
		out[unit.id] = {
			x = unit.x,
			y = unit.y,
			rotation = unit.rotation,
			health = unit.health,
			most = unit.maxHealth,
			shooting = unit.isShooting,
			statuses = unit.statuses.size,
		}
	end
	return out
end

local function open(): any
	local world = Api.createWorld({
		map = {
			width = 200,
			height = 60,
			blocks = {
				{ block = "core-shard", x = 190, y = 30 },
				{ block = "core-shard", x = 10, y = 30, team = "crux" },
			},
		},
		mode = "sandbox",
		seed = 4,
	} :: any)
	Vars.state.rules.canGameOver = false
	return world
end

local function away(a: number, b: number): number
	local by = math.abs(a - b) % 360
	return if by > 180 then 360 - by else by
end

-- A crowd walks from one side to the other. What a server sends one player with deltas in so many ticks. lost says of an event whether it is.
local function serve(
	ticks: number,
	each: ((tick: number, world: any) -> ())?,
	lost: ((n: number) -> boolean)?
): { Tick }
	local world = open()
	local out: { Tick } = {}
	local ok, why = pcall(function()
		-- One world's provider is the next one's too.
		local steady = Vars.net.provider.steady
		steady.passed, steady.written = 0, 0
		world:join({ id = "a", name = "a", client = true, deltas = true })
		table.insert(out, { sent = world:packets("a"), at = Time.globalTime })
		world:apply("a", { type = "connectConfirm" })
		for i = 1, 130 do
			local kind = if i % 5 == 0 then "nova" elseif i % 7 == 0 then "flare" else "dagger"
			Vars.content:unit(kind):spawn(Team.crux, 160 + i % 13 * 34, 50 + i // 13 * 36)
		end
		local reader = Api.packetReader()
		local n = 0
		for tick = 1, ticks do
			if each ~= nil then
				each(tick, world)
			end
			local before = Vars.netServer.snapshotSyncTime
			world:step(1)
			local came = {}
			for _, one in world:packets("a") do
				n += 1
				if one.reliable or lost == nil or not lost(n) then
					table.insert(came, one)
					reader:read(one.data)
				end
			end
			local intent = reader:received()
			if intent ~= nil then
				world:apply("a", intent)
			end
			local synced = Vars.netServer.snapshotSyncTime ~= before
			table.insert(out, { sent = came, units = if synced then seen() else nil, at = Time.globalTime })
		end
		out[1].units = { [0] = { passed = steady.passed, written = steady.written } }
	end)
	world:close()
	if not ok then
		error(why, 0)
	end
	return out
end

-- Plays them to a client, and asks look of each of its units just before a snapshot comes, with what the server had of it at the one before.
-- Each unit goes to where it is in every tick, now by its own way and now by UnitSteps'.
local function show(ticks: { Tick }, look: (n: number, unit: any, had: any) -> ())
	local reader: any = nil
	local moments: { any } = {}
	local last: Seen? = nil
	local n = 0
	for i, tick in ticks do
		local due = i > 1 and tick.units ~= nil
		if i > 1 then
			table.insert(moments, {
				sent = {},
				look = function()
					Time.globalTime = tick.at
					for _, unit in Groups.unit do
						local x, y, rotation, base = unit.x, unit.y, unit.rotation, unit.baseRotation
						unit:interpolate()
						local x1, y1, rotation1, base1 = unit.x, unit.y, unit.rotation, unit.baseRotation
						unit.x, unit.y, unit.rotation, unit.baseRotation = x, y, rotation, base
						UnitSteps.begin()
						UnitSteps.glide(unit, { mech = unit.baseRotation_TARGET_ ~= nil })
						assert.equal({ unit.x, unit.y, unit.baseRotation } :: any, { x1, y1, base1 } :: any)
						assert.truthy(away(unit.rotation, rotation1) < 1e-3, `{unit.rotation} {rotation1}`)
					end
					if due and last ~= nil then
						n += 1
						for _, unit in Groups.unit do
							local had = last[unit.id]
							if had ~= nil then
								look(n, unit, had)
							end
						end
					end
					if due then
						last = tick.units
					end
				end,
			})
		end
		table.insert(moments, { sent = tick.sent })
	end
	gameclient.play(moments, function() end, function(data: buffer): any
		reader = reader or Api.packetReader()
		local packet = reader:read(data)
		-- As roblox/client/host/HostNet.
		EntityIO.leastSpacing = SPACING
		EntityIO.spacing = if packet ~= nil then packet.spacing else nil
		return packet or { call = "", handled = function() end }
	end)
end

local function nowhere(): number
	return -1e6
end

-- Plays them to a client whose units go as roblox/client has them go (src/view/FarUnits): those of a crowd from so many in view on
-- (src/view/CrowdUnits), or else they stroll, and every other frame draws. Each is held to EntityIO.interpolate in every frame. Returns how many were, how far off the worst
-- was in a frame that draws and in one that doesn't, and how many of them went roughly, went on by themselves, and stood since they heard nothing for too long.
-- catches: the clock has whole milliseconds, and one that catches up, or a stroller that is carried by its speed from one of them, may be as far off as it goes in
-- one: that isn't counted.
local function roughly(ticks: { Tick }, from: number?, catches: boolean?, first: number?): { [string]: number }
	local reader: any = nil
	local moments: { any } = {}
	local out = { over = -FOREVER, held = 0, drawn = 0, between = 0, turned = 0, rough = 0, goes = 0, stands = 0 }
	CrowdUnits.FROM, NetClient.hears = from, FarUnits.catch
	local frames, last = first or 0, ticks[1].at
	-- By unit, when it was first gone through, and the time that its steps had since.
	local came, had = {}, {}
	local step = UnitSteps.step
	UnitSteps.step = function(unit: any, ...)
		had[unit] = (had[unit] or 0) + Time.delta
		return step(unit, ...)
	end
	for i, tick in ticks do
		-- Some frames are two ticks long and some three, so that a way ends in the midst of any kind of frame.
		if i > 1 and i % 5 ~= 0 and i % 7 > 1 then
			table.insert(moments, {
				sent = {},
				look = function()
					Time.globalTime, Time.delta = tick.at, tick.at - last
					for _, unit in Groups.unit do
						came[unit] = came[unit] or last
					end
					last = tick.at
					frames += 1
					if Core.camera == nil then
						Core.camera = Camera.new()
						Core.camera.position:set(400, 240)
						Core.camera:resize(4000, 2000)
						-- Nobody points at a unit.
						Core.input = { mouseWorldX = nowhere, mouseWorldY = nowhere }
					end
					local draws = frames % 2 == 1
					FarUnits.update(draws)
					for _, unit in Groups.unit do
						local x, y, rotation, base = unit.x, unit.y, unit.rotation, unit.baseRotation
						unit:interpolate()
						local off = math.max(math.abs(unit.x - x), math.abs(unit.y - y))
						if catches then
							local wayX, wayY = unit.x_TARGET_ - unit.x_LAST_, unit.y_TARGET_ - unit.y_LAST_
							off -= math.max(math.abs(wayX), math.abs(wayY)) / unit.updateSpacing
						end
						out.over = math.max(out.over, (had[unit] or 0) - (tick.at - came[unit]))
						out.held += 1
						if draws then
							out.drawn = math.max(out.drawn, off)
							out.turned = math.max(out.turned, away(unit.rotation, rotation))
						else
							out.between = math.max(out.between, off)
						end
						out.rough += if CrowdUnits.roughs[unit] ~= nil then 1 else 0
						local since = (EntityIO.millis() - unit.lastUpdated) / unit.updateSpacing
						if unit.goesOn and since > 1.1 then
							out.goes += 1
							out.stands += if since > EntityIO.GOES then 1 else 0
						end
						unit.x, unit.y, unit.rotation, unit.baseRotation = x, y, rotation, base
					end
				end,
			})
		end
		table.insert(moments, { sent = tick.sent })
	end
	gameclient.play(moments, function() end, function(data: buffer): any
		reader = reader or Api.packetReader()
		local packet = reader:read(data)
		EntityIO.leastSpacing = SPACING
		EntityIO.spacing = if packet ~= nil then packet.spacing else nil
		return packet or { call = "", handled = function() end }
	end)
	return out
end

-- How much the clients were sent of the units.
local function bytes(ticks: { Tick }): number
	local all = 0
	for i = 2, #ticks do
		for _, one in ticks[i].sent do
			all += buffer.len(one.data)
		end
	end
	return all
end

local MODULES = { LateTree, Vars, EntityIO, Steady, Time, Core, CrowdUnits, FarUnits, NetClient, UnitSteps }

-- A unit alone, for what makes it go at once.
local function alone(kind: string, run: (unit: any, passes: () -> boolean, tick: (x: number?) -> ()) -> ())
	Steady.FROM, Steady.FULL = 1, 100
	local world = open()
	local ok, why = pcall(function()
		local unit = Vars.content:unit(kind):spawn(Team.crux, 100, 100)
		local steady = Steady.new()
		local count, now = 0, 1000
		run(unit, function(): boolean
			count += 1
			now += SPACING
			steady:begin(count, now, 100, true)
			return steady:passes(unit)
		end, function() end)
	end)
	world:close()
	if not ok then
		error(why, 0)
	end
end

return keep(MODULES, {
	["with few units, or without a host that asks for it, each is in every snapshot"] = function()
		assert.equal(Steady.FROM, FOREVER)
		local plain = serve(120)
		assert.equal((plain[1].units :: any)[0], { passed = 0, written = 0 })
		Steady.FROM = 1000
		local few = serve(120)
		assert.equal((few[1].units :: any)[0], { passed = 0, written = 0 })
		-- The units' ids go on from one world to the next, and aren't as long.
		assert.near(bytes(few), bytes(plain), 50)
	end,

	["a client that hears of a crowd less often has each unit within the bound at each snapshot"] = function()
		Steady.FROM, Steady.FULL = 20, 100
		local ticks = serve(480)
		local counts = (ticks[1].units :: any)[0]
		local share = counts.passed / (counts.passed + counts.written)
		assert.truthy(share > 0.55, `{share} passed over`)
		local held, worst = 0, 0
		-- Within the bound on each axis, a step of what is rounded, and what the speed's own rounding comes to.
		local most = Steady.MOST_AWAY + 1 / 16 + 0.1
		show(ticks, function(n, unit, had)
			-- New units are where they were first told to be.
			if n > 3 then
				held += 1
				local by = math.max(math.abs(unit.x - had.x), math.abs(unit.y - had.y))
				worst = math.max(worst, by)
				assert.truthy(by <= most, `snapshot {n}: {unit.type.name} is {by} away`)
				assert.truthy(away(unit.rotation, had.rotation) <= Steady.TURN_WAITS + 1, `snapshot {n}: turned`)
				assert.truthy(math.abs(unit.health - had.health) <= had.most * Steady.HEALTH + 1, "health")
				assert.equal(unit.isShooting, had.shooting)
			end
		end)
		assert.truthy(held > 3000, `{held}`)
		-- It isn't there for nothing.
		assert.truthy(worst > 0.1, `{worst}`)
	end,

	["with a switch while it runs all is exact again from the next snapshot on"] = function()
		Steady.FROM, Steady.FULL = 20, 100
		local ticks = serve(480, function(tick)
			if tick == 240 then
				Steady.FROM = FOREVER
			end
		end)
		local held = 0
		show(ticks, function(n, unit, had)
			-- From the 21st look on, just before the second snapshot after it: what the first one says is shown by then, however long ago a unit was last written.
			if n > 20 then
				held += 1
				-- A client's milliseconds are whole ones.
				assert.near(unit.x, had.x, 1 / 4)
				assert.near(unit.y, had.y, 1 / 4)
				assert.near(unit.health, had.health, 1e-3)
			end
		end)
		assert.truthy(held > 1000, `{held}`)
	end,

	["a client's crowd and its strollers go on as EntityIO has them, also after a loss, and as the switch turns"] = function()
		Steady.FROM, Steady.FULL = 20, 100
		local from: number? = nil
		local function losing(first: number, last: number): { Tick }
			return serve(300, function(tick)
				from = if tick >= first and tick < last then tick else nil
			end, function(): boolean
				return from ~= nil
			end)
		end
		local cases: { [string]: { Tick } } = {
			["nothing lost"] = serve(300),
			["a snapshot lost"] = losing(144, 157),
			-- Longer than any goes on by itself.
			["two seconds lost"] = losing(120, 240),
			["the switch turned"] = serve(300, function(tick)
				Steady.FROM = if tick >= 100 and tick < 200 then FOREVER else 20
			end),
		}
		for name, ticks in cases do
			-- A crowd, and strollers that are carried in every other frame, now in the one kind and now in the other.
			for _, case in { { 1, 0 }, { FOREVER, 0 }, { FOREVER, 1 } } do
				local crowd = case[1]
				local got = roughly(ticks, crowd, name == "two seconds lost" or crowd == FOREVER, case[2])
				local where = `{name}, a crowd from {crowd} on`
				assert.truthy(got.held > 15000, `{where}: {got.held} held`)
				assert.truthy(got.goes > 1500, `{where}: {got.goes} went on by themselves`)
				assert.truthy(
					(got.rough > got.held / 2) == (crowd == 1),
					`{where}: {got.rough} of {got.held} went roughly`
				)
				assert.truthy(got.drawn <= 0.1, `{where}: {got.drawn} off`)
				assert.truthy(got.between <= 0.1, `{where}: {got.between} off in a frame that draws nothing`)
				assert.truthy(got.turned <= 0.5, `{where}: turned {got.turned} off`)
				assert.truthy(got.over < 1e-3, `{where}: a unit had steps for {got.over} ticks more than went by`)
				assert.truthy(got.stands > 0 or name ~= "two seconds lost", where)
			end
		end
	end,

	["what is lost is made good within a second"] = function()
		Steady.FROM, Steady.FULL = 20, 100
		-- All of one second's unreliable events from the 12th snapshot on.
		local from: number? = nil
		local ticks = serve(480, function(tick)
			from = if tick >= 144 and tick < 204 then tick else nil
		end, function(): boolean
			return from ~= nil
		end)
		local held = 0
		show(ticks, function(n, unit, had)
			if n > 24 then
				held += 1
				local by = math.max(math.abs(unit.x - had.x), math.abs(unit.y - had.y))
				assert.truthy(by <= Steady.MOST_AWAY + 0.2, `snapshot {n}: {by} away`)
			end
		end)
		assert.truthy(held > 1000, `{held}`)
	end,

	["whoever comes later has all units with the first two snapshots"] = function()
		Steady.FROM, Steady.FULL = 20, 100
		local world = open()
		local ok, why = pcall(function()
			world:join({ id = "a", name = "a", client = true, deltas = true })
			world:apply("a", { type = "connectConfirm" })
			for i = 1, 130 do
				Vars.content:unit("dagger"):spawn(Team.crux, 160 + i % 13 * 34, 50 + i // 13 * 36)
			end
			world:step(200)
			local steady = Vars.net.provider.steady
			local function snapshot(): (number, number)
				local passed, written = steady.passed, steady.written
				local before = Vars.netServer.snapshotSyncTime
				repeat
					world:step(1)
				until Vars.netServer.snapshotSyncTime ~= before
				return steady.passed - passed, steady.written - written
			end
			local function look(x: number)
				world:apply("a", { type = "clientSnapshot", viewX = x, viewY = 200, viewWidth = 300, viewHeight = 200 })
			end
			look(200)
			snapshot()
			snapshot()
			assert.truthy(snapshot() > 40)
			world:join({ id = "b", name = "b", client = true, deltas = true })
			world:apply("b", { type = "connectConfirm" })
			world:apply("b", { type = "clientSnapshot", viewX = 200, viewY = 200, viewWidth = 300, viewHeight = 200 })
			assert.equal((snapshot()), 0)
			assert.equal((snapshot()), 0)
			assert.truthy(snapshot() > 40)
			-- A view that goes on slowly changes nothing, and one that jumps has all once.
			look(260)
			assert.truthy(snapshot() > 40)
			look(1200)
			assert.equal((snapshot()), 0)
			assert.truthy(snapshot() > 40)
			-- Upstream's clients can't tell, so with one of them all go.
			world:join({ id = "c", name = "c", client = true })
			world:apply("c", { type = "connectConfirm" })
			assert.equal({ snapshot() }, { 0, 0 })
		end)
		world:close()
		if not ok then
			error(why, 0)
		end
	end,

	["a unit goes twice when it is new, then at every fifth, and at once when anything of it changes"] = function()
		alone("dagger", function(unit, passes)
			-- What it does at the snapshots, from a time when it was just passed over.
			local function rested()
				local tries = 0
				-- To just after its turn.
				repeat
					tries += 1
				until not passes() or tries > 5
				repeat
					tries += 1
				until passes() or tries > 20
				assert.truthy(tries <= 20, "it is never passed over")
			end
			local function none() end
			assert.equal({ passes(), passes() }, { false, false })
			local all = 0
			for _ = 1, 40 do
				all += if passes() then 0 else 1
			end
			assert.equal(all, 8)

			-- stylua: ignore
			local changes: { { any } } = {
				{ "nothing", none, true },
				{ "a hair's breadth", function() unit.x += 0.2 end, true },
				{ "a step", function() unit.x += Steady.MOST_AWAY + 1 end },
				{ "a step", function() unit.y -= Steady.MOST_AWAY + 1 end },
				{ "a small turn", function() unit.rotation += Steady.MOST_TURN / 2 end, true },
				{ "a turn", function() unit.rotation += Steady.MOST_TURN + 1 end, "waits" },
				{ "a large turn", function() unit.rotation += Steady.TURN_WAITS + 1 end },
				{ "its legs", function() unit.baseRotation += Steady.MOST_LEGS + 1 end, "waits" },
				{ "a scratch", function() unit.health -= unit.maxHealth * Steady.HEALTH / 2 end, true },
				{ "a wound", function() unit.health -= unit.maxHealth * Steady.HEALTH * 1.5 end },
				{ "a shield", function() unit.shield = 0.5 end },
				{ "no shield", function() unit.shield = 0 end },
				{ "shooting", function() unit.isShooting = true end },
				{ "a turn as it shoots", function() unit.rotation += Steady.MOST_TURN / 2 + 1 end },
				{ "aiming", function() unit.aimX += Steady.MOST_AIM + 1 end },
				{ "a status", function() unit:apply(StatusEffects.burning, 300) end },
				{ "no status", function() unit.statuses:clear() end },
				{ "a mount", function() unit.mounts[1].shoot = true end },
				{ "a mount's aim", function() unit.mounts[1].aimY += Steady.MOST_AIM + 1 end },
				{ "a mount that rests", function() unit.mounts[1].shoot, unit.isShooting = false, false end },
				{ "one that only looks", function() unit.mounts[1].rotate = true end },
				{ "and elsewhere", function() unit.mounts[1].aimY += Steady.MOST_AIM + 1 end, "waits" },
				{ "an item", function() unit.stack:set(Items.copper, 3) end },
				{ "another item", function() unit.stack:set(Items.lead, 3) end },
				{ "a team", function() unit.team = Team.sharded end },
				{ "a flag", function() unit.flag = 3 end },
				{ "orders", function() unit:setController(CommandAI.new()) end },
				{ "a place to go to", function() unit.controller.targetPos = Vec2.new(50, 50) end },
				{ "another place", function() unit.controller.targetPos:set(60, 50) end },
				{ "a stance", function() unit.controller.stances:set(1) end },
				{ "whom to attack", function() unit.controller.attackTarget = unit end },
				{ "a boost", function() unit.elevation = 0.5 end },
				{ "building", function() unit.updateBuilding = not unit.updateBuilding end },
			}
			for _, one in changes do
				local change: any = one[2]
				rested()
				change()
				if one[3] == "waits" then
					-- It went one snapshot before this one was looked at.
					assert.equal(passes(), true, one[1] :: any)
					assert.equal(passes(), false, one[1] :: any)
				else
					assert.equal(passes(), one[3] == true, one[1] :: any)
				end
			end
		end)
	end,

	["one with an ability that counts, and one that a player has, are in each"] = function()
		alone("dagger", function(unit, passes)
			table.insert(unit.abilities, { data = 1 })
			for _ = 1, 12 do
				assert.equal(passes(), false)
			end
			table.clear(unit.abilities)
			unit.controller = setmetatable({ removed = function() end }, {})
			for _ = 1, 12 do
				assert.equal(passes(), false)
			end
		end)
	end,

	["one that has more to say, a payload, is in each, with the vel that it has and not the speed of whoever went before it"] = function()
		alone("dagger", function(dagger)
			local steady = Steady.new()
			local mega = Vars.content:unit("mega"):create(Team.sharded)
			mega.controller, mega.id = dagger.controller, dagger.id + 1
			for count = 1, 12 do
				dagger.x += 5
				steady:begin(count, count * SPACING, Steady.FULL, true)
				steady:passes(dagger)
				if count > 1 and count < 3 then
					assert.near(steady.speedX :: number, 5 / (SPACING * 60 / 1000), 1 / 256)
				end
				assert.equal(steady:passes(mega), false)
				assert.equal(steady.speedX, nil)
			end
		end)
	end,

	["one that goes on as it went is passed over, and its speed is what it really covers"] = function()
		alone("dagger", function(unit, passes)
			unit.vel:set(3, 0)
			local all = 0
			for i = 1, 40 do
				unit.x += 5
				all += if passes() then 0 else 1
				-- It turns back, and goes on.
				if i == 20 then
					unit.x -= 15
				end
			end
			assert.truthy(all >= 9 and all <= 13, `{all}`)
		end)
	end,

	["a server that closes forgets all"] = function()
		local steady = Steady.new()
		steady.had[1] = {}
		steady.on, steady.all = true, 3
		steady:clear()
		assert.equal({ next(steady.had), steady.on, steady.all } :: any, { nil, false, 0 } :: any)

		Steady.FROM, Steady.FULL = 20, 100
		local left: any = nil
		serve(60, function()
			left = Vars.net.provider.steady
		end)
		assert.truthy(left.written > 0)
		assert.equal({ next(left.had), left.on } :: any, { nil, false } :: any)
	end,
})
