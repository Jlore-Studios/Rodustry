--!strict
-- Rodustry: original file (GPL-3.0).
-- What a second reading of src/core/io, core/ and async/ next to their Java found, against Java's own answers
-- (data/upstream/vectors/systems-reading.json, tools/extract/VectorsSystemsReading.java): a version's text, the content
-- found by ContentLoader's short methods, what writeObject says of what it can't write, a game whose events reset it,
-- and what each update times. Where Java's clock can't be moved, by what its code does.

local assert = require("../../assert")
local Color: any = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local DataOutputStream: any = require("../../../src/core/java/DataOutputStream")
local ByteArrayOutputStream: any = require("../../../src/core/java/ByteArrayOutputStream")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local GameState: any = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local JavaArray = require("../../../src/core/java/JavaArray")
local Logic = require("../../../src/core/core/Logic")
local MapPreviewLoader = require("../../../src/core/maps/MapPreviewLoader")
local Net: any = require("../../../src/core/net/Net")
local NetClient = require("../../../src/core/core/NetClient")
local Num = require("../../../src/core/java/Num")
local ObjectMap: any = require("../../../src/core/arc/struct/ObjectMap")
local PerfCounter: any = require("../../../src/core/core/PerfCounter")
local PhysicsProcess: any = require("../../../src/core/async/PhysicsProcess")
local Rect: any = require("../../../src/core/arc/math/geom/Rect")
local Rules: any = require("../../../src/core/game/Rules")
local SectorPresets: any = require("../../../src/core/content/SectorPresets")
local Settings: any = require("../../../src/core/arc/Settings")
local Time = require("../../../src/core/arc/util/Time")
local TypeIO: any = require("../../../src/core/io/TypeIO")
local Vars: any = require("../../../src/core/Vars")
local Version: any = require("../../../src/core/core/Version")
local Writes: any = require("../../../src/core/arc/util/io/Writes")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local latest = require("../../latest")

local java: any = json.decode(fs.readFile("data/upstream/vectors/systems-reading.json"))
local NULL = json.null

local function orNil(value: any): any
	return if value == NULL then nil else value
end

local content: any = nil

-- Runs the test in a headless game of its own, whose listeners go with it.
local function game(test: () -> ()): () -> ()
	return function()
		if not latest(content) then
			Vars.init()
			Vars.content:createBaseContent()
			Vars.content:init()
			content = Vars.content
		end
		Vars.content = content
		Vars.headless = true
		Core.settings = Settings.new()
		Time.setDeltaProvider(function()
			return 1
		end)
		local ok, err = true, nil :: any
		local drop = Events.collect(function()
			ok, err = pcall(function()
				Vars.initWorld()
				Vars.logic = Logic.new()
				test()
			end)
		end)
		Groups.clear()
		Time.clear()
		drop()
		if not ok then
			error(err, 0)
		end
	end
end

local function begin()
	Vars.logic:reset()
	Vars.world:resize(20, 20):fill()
end

local function said(): { [string]: any }
	local state = Vars.state
	return {
		state = state:getState().name,
		sector = state.rules.sector ~= nil,
		attackMode = state.rules.attackMode,
		waves = state.rules.waves,
		gameOver = state.gameOver,
		wave = state.wave,
		wavetime = Num.floatToIntBits(state.wavetime),
		enemies = state.enemies,
	}
end

-- A sector whose last wave is over, and that is to be attacked next.
local function lastWave()
	local rules = Vars.state.rules
	rules.sector, rules.waves, rules.winWave = SectorPresets.groundZero.sector, true, 5
	Vars.state.wave = 6
end

-- Runs the job with a listener that resets the game on the event, if it is to, and then does more.
local function hearing(event: any, resets: boolean, job: () -> (), more: (() -> ())?)
	local drop = Events.collect(function()
		Events.on(event, function()
			if resets then
				Vars.logic:reset()
			end
			if more ~= nil then
				more()
			end
		end)
	end)
	local ok, err = pcall(job)
	drop()
	if not ok then
		error(err, 0)
	end
end

-- How many times each counter was given a time, by what ran three times.
local function times(job: () -> ()): { [string]: number }
	local before = {}
	for _, counter in PerfCounter.all do
		before[counter.name] = counter.mean:getCount()
	end
	for _ = 1, 3 do
		job()
	end
	local out = {}
	for _, counter in PerfCounter.all do
		out[counter.name] = counter.mean:getCount() - before[counter.name]
	end
	return out
end

local function update()
	Vars.logic:update()
end

local tests: { [string]: () -> () } = {}

tests["a version's text is Java's, for a build below -1 too"] = function()
	Version.modifier = "release"
	for _, case in java.versions do
		Version.type, Version.build, Version.revision, Version.commitHash = case[1], case[2], case[3], case[4]
		local at = `{case[1]} {case[2]}.{case[3]} {case[4]}`
		assert.equal({ Version.combined(), Version.buildString() }, { case[5], case[6] }, at)
	end
end

tests["bullets are found by id and weather by name"] = game(function()
	assert.equal(Vars.content:bullets().size, java.content.size)
	for _, case in java.content.bullets do
		local bullet = Vars.content:bullet(case[1])
		assert.equal(
			{ bullet ~= nil, bullet and bullet.id, bullet and Num.floatToIntBits(bullet.damage) } :: { any },
			{ case[2] ~= NULL, orNil(case[2]), orNil(case[3]) } :: { any },
			`bullet {case[1]}`
		)
	end
	for _, case in java.content.weathers do
		local weather = Vars.content:weather(case[1])
		assert.equal(weather and weather.id, orNil(case[2]), case[1])
	end
end)

tests["what can't be written is named as Java names its class"] = game(function()
	local objects: { [string]: any } = {
		String = JavaArray.of("String", { "a", "b" }),
		Rect = Rect.new(),
		Color = Color.new(),
		ObjectMap = ObjectMap.new(),
		Rules = Rules.new(),
	}
	for _, kind in { "short", "long", "float", "double", "char" } do
		objects[kind] = JavaArray.of(kind, { 1, 2 })
	end
	for _, case in java.unknowns do
		local ok, err =
			pcall(TypeIO.writeObject, Writes.new(DataOutputStream.new(ByteArrayOutputStream.new())), objects[case[1]])
		assert.equal(if ok then nil else err, orNil(case[2]), case[1])
	end
end)

tests["a game whose events reset it goes on with the new one"] = game(function()
	Vars.net = Net.new(nil)
	Vars.netClient = NetClient.new()
	for _, resets in { false, true } do
		-- Its last core falls with the last wave.
		begin()
		local preset = SectorPresets.groundZero
		local was = preset.attackAfterWaves
		preset.attackAfterWaves = true
		lastWave()
		Vars.spawner:getSpawns():add(Vars.world:tile(3, 3))
		Vars.state:set(GameState.State.paused)
		local ok, err = pcall(hearing, EventType.GameOverEvent, resets, update)
		local over = said()
		local next_: any = java.resets["over next"]
		if ok and resets then
			-- What hears of it starts the next game, which is as far.
			begin()
			lastWave()
			Vars.state:set(GameState.State.paused)
			ok, err = pcall(hearing, EventType.GameOverEvent, true, update, lastWave)
			next_ = said()
		end
		preset.attackAfterWaves = was
		Vars.spawner:getSpawns():clear()
		assert.equal(ok, true, tostring(err))
		assert.equal(over, java.resets[`over {resets}`], `over {resets}`)
		assert.equal(next_, java.resets["over next"], "over next")

		begin()
		Vars.state:set(GameState.State.playing)
		hearing(EventType.WaveEvent, resets, function()
			local none = buffer.create(1)
			NetClient.stateSnapshot(120, 7, 3, true, true, 0, 60, { 0, 1 }, { 0, 2 }, none)
		end)
		assert.equal(said(), java.resets[`snapshot {resets}`], `snapshot {resets}`)

		begin()
		Vars.state.wave = 4
		local spawner = Vars.spawner
		Vars.spawner = {
			spawnEnemies = function()
				if resets then
					Vars.logic:reset()
				end
			end,
		}
		Vars.logic:runWave()
		Vars.spawner = spawner
		assert.equal(said(), java.resets[`wave {resets}`], `wave {resets}`)
	end
end)

tests["an update times what Java's does"] = game(function()
	begin()
	update()
	assert.equal(times(update), java.counters.menu, "menu")
	Vars.state.rules.canGameOver = false
	Vars.state:set(GameState.State.playing)
	assert.equal(times(update), java.counters.playing, "playing")
	Vars.state.rules.editor = true
	assert.equal(times(update), java.counters.editor, "editor")
	Vars.state.rules.editor = false
	Vars.state:set(GameState.State.paused)
	assert.equal(times(update), java.counters.paused, "paused")
	local physics = PhysicsProcess.new()
	local function run()
		physics:begin()
	end
	assert.equal(times(run), java.counters["no physics"], "no physics")
	physics:init()
	assert.equal(times(run), java.counters.physics, "physics")
end)

tests["the state's time is without its entities', and the physics' is its slowest layer's"] = game(function()
	-- Each look at the clock takes a nanosecond, and more while something says so.
	local now, slow = 0, 0
	PerfCounter.nanos = function(): number
		now += 1
		return now
	end
	begin()
	Vars.state.rules.canGameOver = false
	Vars.state:set(GameState.State.playing)
	Events.run(EventType.Trigger.beforeGameUpdate, function()
		now += 1000
	end)
	local units = Groups.unit
	local own = units.update
	units.update = function(...)
		now += 50000
		return own(...)
	end
	local ok, err = pcall(update)
	units.update = nil
	assert.equal(ok, true, tostring(err))
	assert.equal(units.update, own)
	-- Each of the five parts begins and ends within the entities' own time, so 11 looks go by there, and 13 in all.
	assert.equal(PerfCounter.unitUpdate:latestValueNs(), 50001)
	assert.equal(PerfCounter.entityMisc:latestValueNs(), 1)
	local entities = PerfCounter.entityUpdate:latestValueNs()
	assert.equal(entities, 50011)
	assert.equal(PerfCounter.stateUpdate:latestValueNs(), 1002)

	local physics = PhysicsProcess.new()
	physics:init()
	local takes = { 10, 700, 30, 40 }
	for layer in takes do
		local world = physics.physics[layer]
		local tree = world.tree
		world.tree = {
			fill = function(_: any, bodies: any)
				slow += 1
				now += takes[layer]
				tree:fill(bodies)
			end,
		}
	end
	-- Each step is given the time of the one before it.
	physics:begin()
	assert.equal(slow, 4)
	takes[2] = 20
	physics:begin()
	assert.equal(PerfCounter.unitPhysicsAsync:latestValueNs(), 701)
	physics:begin()
	assert.equal(PerfCounter.unitPhysicsAsync:latestValueNs(), 41)
end)

tests["a client that loses its server's fog as an update begins has it back"] = game(function()
	begin()
	local client = false
	Vars.net = setmetatable({
		client = function(): boolean
			return client
		end,
	}, { __index = Net.new(nil) })
	MapPreviewLoader.setupLoaders()
	client = true
	Vars.state.rules.fog = true
	Events.fire(EventType.WorldLoadEvent.new())
	Vars.state:set(GameState.State.playing)
	Events.run(EventType.Trigger.beforeGameUpdate, function()
		Vars.state.rules.fog = false
	end)
	update()
	local fog = Vars.state.rules.fog
	-- What setupLoaders holds on to is let go of, as at any reset.
	Vars.logic:reset()
	assert.equal(fog, java.guard)
end)

return keep({ Core, Vars, Version, PerfCounter }, tests)
