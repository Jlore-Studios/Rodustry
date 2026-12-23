--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server does with what a client says of itself (NetServer.clientSnapshot), held to Java's: random runs of
-- tools/extract/VectorsClient.java, in which a player's units walk, fly, sail, mine and build where the client says, are
-- put back when it says they went too far, and have the plans the server doesn't allow taken from them.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Administration = require("../../../src/core/net/Administration")
local Blocks = require("../../../src/core/content/Blocks") :: any
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local CallData = require("../../../src/core/gen/CallData") :: any
local Core = require("../../../src/core/arc/Core") :: any
local EntityIO = require("../../../src/core/entities/EntityIO") :: any
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local Events = require("../../../src/core/arc/Events")
local GameState = require("../../../src/core/core/GameState")
local Groups = require("../../../src/core/gen/Groups") :: any
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics")
local MockSettings = require("../../../src/core/arc/mock/MockSettings")
local Net = require("../../../src/core/net/Net")
local NetConnection = require("../../../src/core/net/NetConnection")
local NetServer = require("../../../src/core/core/NetServer") :: any
local Num = require("../../../src/core/java/Num")
local Player = require("../../../src/core/entities/Player") :: any
local Queue = require("../../../src/core/arc/struct/Queue")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any

local null = json.null
local SIZE = 24
local Config = Administration.Config

local happened: { any } = {}
local mover: any
local moved: any
local units = 0
local now = 1766000000000

local function find(name: any): any
	return if name == null then nil else Vars.content:block(name)
end

-- A float of the vectors, or what isn't one.
local function float(v: any): number
	return if v == "NaN"
		then 0 / 0
		elseif v == "Infinity" then math.huge
		elseif v == "-Infinity" then -math.huge
		else Num.f32(v)
end

local function send(_: any, packet: any, reliable: boolean)
	local out = {}
	for _, overload in CallData[packet.call] do
		for _, param in overload.params do
			local name = string.match(param, "(%S+)$") :: string
			if packet[name] ~= nil then
				table.insert(out, { name, packet[name] } :: { any })
			end
		end
	end
	local name = string.upper(string.sub(packet.call, 1, 1)) .. string.sub(packet.call, 2)
	table.insert(happened, { name, reliable, out } :: { any })
end

local ops: { [string]: (any) -> () } = {}

function ops.unit(a)
	local old = mover.unit
	mover:clearUnit()
	if old ~= nil then
		old:remove()
	end
	moved = Vars.content:unit(a[1]):create(Team.sharded)
	moved.id = 5000 + units
	units += 1
	moved:set(a[2], a[3])
	moved.elevation = if a[4] or moved.type.flying then 1 else 0
	moved:add()
	mover:setUnit(moved)
end

function ops.noUnit()
	mover:clearUnit()
	if moved ~= nil then
		moved:remove()
	end
	moved = nil
end

function ops.strict(a)
	Config.strict:set(a[1])
end

function ops.arrive()
	if moved ~= nil then
		moved:set(moved.x_TARGET_, moved.y_TARGET_)
	end
end

function ops.elevation(a)
	if moved ~= nil then
		moved.elevation = a[1]
	end
end

function ops.block(a)
	Vars.world:tile(a[1], a[2]):setBlock(find(a[3]), Team.get(a[5]), a[4])
end

function ops.snapshot(a)
	local plans = nil
	if a[20] ~= null then
		plans = Queue.new()
		for _, p in a[20] do
			local plan = BuildPlan.new(p[1], p[2], p[3], find(p[4]))
			plan.breaking = p[5]
			plans:addLast(plan)
		end
	end
	local con = mover.con
	if con.lastReceivedClientTime ~= 0 then
		con.lastReceivedClientTime = now - a[1]
	end
	if moved ~= nil and moved.lastUpdated ~= 0 then
		moved.lastUpdated = now - a[1]
	end
	NetServer.clientSnapshot(
		mover,
		a[2],
		(if moved == nil then -1 else moved.id) + a[3],
		a[4],
		float(a[5]),
		float(a[6]),
		float(a[7]),
		float(a[8]),
		float(a[9]),
		float(a[10]),
		float(a[11]),
		float(a[12]),
		if a[13] == null then nil else Vars.world:tile(a[13][1], a[13][2]),
		a[14],
		a[15],
		a[16],
		a[17],
		find(a[18]),
		a[19],
		plans,
		a[21],
		a[22],
		a[23],
		a[24]
	)
end

-- The player, its connection and its unit now, as the extractor's stateOfServer() has them.
local function state(): any
	local p = mover
	local con = p.con
	local selected = if p.selectedBlock == nil then null else p.selectedBlock.name
	local player = { p.x, p.y, p.mouseX, p.mouseY, p.typing, p.shooting, p.boosting, selected, p.selectedRotation }
	local connection = {
		con.lastReceivedClientSnapshot,
		con.rejectedRequests.size,
		con.viewX,
		con.viewY,
		con.viewWidth,
		con.viewHeight,
	}
	local u = p.unit
	if u == nil then
		return { player, connection, null } :: { any }
	end
	local synced, mounts, plans = {}, {}, {}
	for _, name in
		if EntityProcess.is(u, "MechComp") then { "baseRotation", "rotation", "x", "y" } else { "rotation", "x", "y" }
	do
		table.insert(synced, u[name .. "_LAST_"])
		table.insert(synced, u[name .. "_TARGET_"])
	end
	for _, m in u.mounts do
		table.insert(mounts, { m.shoot, m.rotate, m.aimX, m.aimY } :: { any })
	end
	for _, b in u.plans do
		table.insert(
			plans,
			{ b.x, b.y, b.rotation, if b.block == nil then null else b.block.name, b.breaking } :: { any }
		)
	end
	return {
		player,
		connection,
		{
			u.type.name,
			u.x,
			u.y,
			u.rotation,
			u.vel.x,
			u.vel.y,
			u.aimX,
			u.aimY,
			u.isShooting,
			u.updateBuilding,
			if u.mineTile == nil then null else { u.mineTile.x, u.mineTile.y },
			u.updateSpacing,
			synced,
			mounts,
			plans,
		} :: { any },
	} :: { any }
end

local function setup()
	Core.graphics = MockGraphics.new()
	Core.settings = MockSettings.new()
	Core.app = MockApplication.new()
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.initWorld()
	Events.clear()
	table.clear(happened)
	units = 0
	moved = nil
	Vars.state = GameState.new()
	Vars.state.rules.unitCap = 100
	Vars.world:resize(SIZE, SIZE):fill()
	for _, tile in Vars.world.tiles do
		tile:setFloor(if tile.x > 16 and tile.y > 14 then Blocks.deepwater else Blocks.stone)
	end
	for i = 0, SIZE - 1 do
		if i % 5 ~= 0 then
			Vars.world:tile(i, 6):setBlock(Blocks.stoneWall)
		end
	end
	Vars.net = Net.new(setmetatable({}, Net.NetProvider) :: any)
	Vars.net.serverField, Vars.net.activeField = true, true
	Vars.netServer = NetServer.new()
	Vars.netServer.admins.actionFilters:clear()
	Vars.netServer.admins:addActionFilter(function(action: any): boolean
		local block = if action.block == nil then null else action.block.name
		local tile = action.tile
		table.insert(happened, { "asks", action.type.name, tile.x, tile.y, block, action.rotation } :: { any })
		return (tile.x + tile.y) % 3 ~= 0
	end)
	Config.strict:set(true)
	Time.setMillis(now)
	mover = Player.create()
	mover.name = "mover"
	mover:setTeam(Team.sharded)
	mover.con = setmetatable({ send = send }, NetConnection)
	mover.con:construct("10.0.0.9")
	mover.con.player = mover
end

local runs: { any }? = nil

local function vectors(): { any }
	local all = runs or json.decode(fs.readFile("data/upstream/vectors/net-client-snapshots.json")).runs
	runs = all
	return all
end

local tests: { [string]: () -> () } = {}

-- A test on a server that has just begun, with a unit's own clock the same as the server's, as it is in Java.
local function test(run: () -> ()): () -> ()
	return function()
		local millis = EntityIO.millis
		-- the date, as what the game's own time is short of it
		local date = Time.millis() - millis()
		EntityIO.millis = Time.millis
		local ok, err = pcall(function()
			setup()
			run()
		end)
		-- while there is still content for units to leave their teams' counts of
		Groups.clear()
		Time.clear()
		EntityIO.millis = millis
		Time.setMillis(date + millis())
		if not ok then
			error(err, 0)
		end
	end
end

for r = 1, 8 do
	tests[`run {r} of a client's snapshots does as Java's`] = test(function()
		for i, step in vectors()[r] do
			local at = `step {i}, {step[1]}`
			table.clear(happened)
			ops[step[1]](step[2])
			assert.equal(happened, step[3], at)
			assert.equal(state(), step[4], at)
		end
	end)
end

-- What the runs can't show, since the extractor sets the time of the last snapshot before each.
tests["a first snapshot counts as 16 ms, and each is timed from the last"] = test(function()
	ops.unit({ "poly", 0, 0, false })
	local con = mover.con
	local limit = moved:speed() * 60 * 1.1
	local function says(x: number, plans: any)
		-- nothing but where it is, 1000 away
		NetServer.clientSnapshot(
			mover,
			0,
			moved.id,
			false,
			x,
			0,
			5,
			6,
			0,
			0,
			0,
			0,
			nil,
			false,
			false,
			false,
			false,
			nil,
			0,
			plans,
			0,
			0,
			0,
			0
		)
	end
	says(1000)
	assert.near(moved.x, limit * 0.016, 0.0001)
	assert.equal(con.lastReceivedClientTime, now)
	local before = moved.x
	Time.setMillis(now + 100)
	says(1000)
	assert.near(moved.x - before, limit * 0.1, 0.0001)
	assert.equal(con.lastReceivedClientTime, now + 100)
end)

tests["a client's aim lets go of a target, and a plan is asked about with its config"] = test(function()
	ops.unit({ "poly", 0, 0, false })
	local configs: { any } = {}
	Vars.netServer.admins:addActionFilter(function(action: any): boolean
		table.insert(configs, action.config)
		return true
	end)
	moved.mounts[1].target = moved
	local plan = BuildPlan.new(9, 10, 0, Blocks.router, "a config")
	local plans = Queue.new()
	plans:addLast(plan)
	NetServer.clientSnapshot(
		mover,
		0,
		moved.id,
		false,
		0,
		0,
		5,
		6,
		0,
		0,
		0,
		0,
		nil,
		false,
		false,
		false,
		true,
		nil,
		0,
		plans,
		0,
		0,
		0,
		0
	)
	assert.equal(moved.mounts[1].target, nil)
	assert.equal(configs, { "a config" })
	assert.truthy(moved.plans:first() == plan)
end)

return keep({ Core, Vars }, tests)
