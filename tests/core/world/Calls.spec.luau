--!strict
-- Rodustry: original file (GPL-3.0).
-- What a game sends, against Java (world-calls.json, tools/extract/VectorsWorldCalls.java): blocks, the wave spawner,
-- objectives and logic's instructions, each in a game of its own, on a server and on a client. Then what logic's rules
-- ask of a client's screen, and the pictures an objective's marker takes from a display or a canvas.
local fs = require("@lune/fs")
local assert = require("../../assert")
local drawn = require("../../drawn")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Bullets = require("../../../src/core/content/Bullets") :: any
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local Building = require("../../../src/core/entities/Building")
local CommandAI = require("../../../src/core/ai/types/CommandAI")
local Content = require("../../../src/core/ctype/Content")
local Core = require("../../../src/core/arc/Core") :: any
local Damage = require("../../../src/core/entities/Damage")
local Effect = require("../../../src/core/entities/Effect") :: any
local Fx = require("../../../src/core/content/Fx") :: any
local GroundAI = require("../../../src/core/ai/types/GroundAI")
local Groups = require("../../../src/core/gen/Groups") :: any
local Items = require("../../../src/core/content/Items") :: any
local LAssembler = require("../../../src/core/logic/LAssembler") :: any
local LExecutor = require("../../../src/core/logic/LExecutor") :: any
local Logic = require("../../../src/core/core/Logic")
local MapObjectives = require("../../../src/core/game/MapObjectives") :: any
local Mathf = require("../../../src/core/arc/math/Mathf")
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local Net = require("../../../src/core/net/Net")
local NetServer = require("../../../src/core/core/NetServer")
local Obj = require("../../../src/core/java/Obj")
local Planets = require("../../../src/core/content/Planets") :: any
local Player = require("../../../src/core/entities/Player") :: any
local Remote = require("../../../src/core/gen/Remote") :: any
local Rules = require("../../../src/core/game/Rules")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local SpawnGroup = require("../../../src/core/game/SpawnGroup") :: any
local StatusEffects = require("../../../src/core/content/StatusEffects") :: any
local Team = require("../../../src/core/game/Team")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time") :: any
local UnitPayload = require("../../../src/core/world/blocks/payloads/UnitPayload") :: any
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local java = json.decode(fs.readFile("data/upstream/vectors/world-calls.json"))

local sent: { any } = {}

-- A net that says what it's told to be, and writes down what is sent.
local function told(role: string): any
	local net: any = Net.new()
	function net.client(_self: any): boolean
		return role == "client"
	end
	function net.server(_self: any): boolean
		return role == "server"
	end
	function net.active(_self: any): boolean
		return role ~= "alone"
	end
	return net
end

local function number(x: number): any
	return if x ~= x then "NaN" elseif math.abs(x) == math.huge then (if x > 0 then "Infinity" else "-Infinity") else x
end

local function value(field: string, x: any): any
	if x == nil then
		return "null"
	elseif field == "id" and type(x) == "number" and Groups.unit:getByID(x) ~= nil then
		return `id of {Groups.unit:getByID(x).type.name}`
	elseif type(x) == "number" then
		return number(x)
	elseif type(x) == "boolean" then
		return x
	elseif type(x) == "string" then
		return "'" .. x
	elseif type(x) == "buffer" then
		local hex = {}
		for i = 0, buffer.len(x) - 1 do
			hex[i + 1] = string.format("%02x", buffer.readu8(x, i))
		end
		return "bytes " .. table.concat(hex)
	elseif Obj.instanceOf(x, Tile) then
		return `tile {x.x} {x.y}`
	elseif Building.instanceOf(x, Building) then
		return `building {x.tile.x} {x.tile.y}`
	elseif Obj.instanceOf(x, Team) then
		return `team {x.id}`
	elseif Obj.instanceOf(x, BulletType) then
		return if x == Bullets.fireball then "bullet fireball" else "bullet other"
	elseif Obj.instanceOf(x, Content) then
		return `content {x.name}`
	elseif x.components == nil then
		return `whole {x.unit.type.name}`
	elseif x.components.PlayerComp then
		return "player"
	end
	return `unit {x.type.name}`
end

local function send(_self: any, packet: any, reliable: boolean)
	local with = {}
	for name, x in packet do
		if name ~= "call" and name ~= "overload" then
			with[name] = value(name, x)
		end
	end
	table.insert(sent, { packet.call, reliable, with } :: { any })
end

-- made once, as it takes seconds
local built: any = nil

-- Runs fn with the game's content, a server's modules and a client's that keeps no list of what is gone.
local function within(fn: () -> ())
	Vars.headless = true
	Core.settings = Settings.new()
	Core.app = MockApplication.new()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	end
	Vars.content = built
	Vars.initWorld()
	Vars.logicVars:init()
	Vars.net = told("alone")
	Vars.logic = Logic.new()
	Vars.netServer = NetServer.new()
	Vars.netClient = {
		addRemovedEntity = function() end,
		clearRemovedEntity = function() end,
	}
	fn()
end

-- A 40x40 map of stone, played, without power needs.
local function game(role: string)
	Vars.net = told("alone")
	Groups.clear()
	Time.clear()
	Vars.logic:reset()
	Vars.world:loadGenerator(40, 40, function(tiles: any)
		for x = 0, 39 do
			for y = 0, 39 do
				tiles:set(x, y, Tile.new(x, y, Blocks.stone, Blocks.air, Blocks.air))
			end
		end
	end)
	local state = Vars.state
	state.rules = Rules.new()
	state.rules.waves = false
	state.rules.unitCap = 100
	state.rules.allowLogicData = true
	state:set((require("../../../src/core/core/GameState") :: any).State.playing)
	Time.time = 1000
	Time.delta = 1
	Mathf.rand:setSeed(17)
	Vars.net = told(role)
	Vars.net.send = send
	sent = {}
end

local function put(block: any, x: number, y: number, team: any, rotation: number): any
	Vars.world:tile(x, y):setBlock(block, team, rotation)
	local build = Vars.world:build(x, y)
	build:updateProximity()
	build.efficiency, build.optionalEfficiency, build.potentialEfficiency = 1, 1, 1
	return build
end

local function unit(type: any, team: any, x: number, y: number): any
	local made = type:create(team)
	made:set(x, y)
	made:add()
	return made
end

-- Each says what became of its world: how many values, then the values.
local blocks: { [string]: () -> (number, ...any) } = {}

function blocks.spawnEffect()
	local made = unit(UnitTypes.dagger, Team.crux, 80, 96)
	made.rotation = 37
	Vars.spawner:spawnEffect(made)
	return 2, made:hasEffect(StatusEffects.unmoving), made:hasEffect(StatusEffects.invincible)
end

function blocks.landing()
	Vars.state.rules.sector = Planets.serpulo.sectors:get(3)
	local pad = put(Blocks.landingPad, 12, 12, Team.crux, 0)
	pad.configField = Items.titanium
	pad:updateTile()
	local fake = pad:isFake()
	Vars.state.rules.sector = nil
	return 3, fake, pad.cooldown, pad.arriving
end

function blocks.door()
	local door = put(Blocks.blastDoor, 12, 12, Team.sharded, 0)
	local made = unit(UnitTypes.dagger, Team.sharded, door.x, door.y)
	Groups.update()
	Vars.state.teams:updateTeamStats()
	Time.time = 2000
	door:updateTile()
	local first = door.open
	made:remove()
	Vars.state.teams:updateTeamStats()
	Time.time = 3000
	door:updateTile()
	return 2, first, door.open
end

function blocks.dummy()
	local dummy = put(Blocks.targetDummy, 12, 12, Team.sharded, 0)
	dummy:updateTile()
	return 1, dummy.unit
end

function blocks.core()
	local core = put(Blocks.coreShard, 12, 12, Team.sharded, 0)
	local player = Player.create()
	player.team = Team.sharded
	core:requestSpawn(player)
	return 3, if player:dead() then nil else player.unit, player.x, player.y
end

function blocks.drone()
	local assembler = put(Blocks.tankAssembler, 12, 12, Team.sharded, 0)
	assembler.droneProgress = 1
	assembler:updateTile()
	return 2, assembler.droneProgress, assembler.units.size
end

function blocks.assembled()
	local assembler = put(Blocks.tankAssembler, 12, 12, Team.sharded, 0)
	assembler.progressField = 1
	assembler:updateTile()
	return 1, assembler.progressField
end

function blocks.factory()
	local factory = put(Blocks.groundFactory, 12, 12, Team.sharded, 0)
	local made = UnitTypes.dagger:create(Team.sharded)
	made:set(200, 200)
	factory.payload = UnitPayload.new(made)
	factory.progressField = 5
	factory:dumpPayload()
	return 2, factory.progressField, factory.payload == nil
end

function blocks.cargo()
	local loader = put(Blocks.unitCargoLoader, 12, 12, Team.sharded, 0)
	loader.buildProgress = 1
	loader:updateTile()
	return 2, loader.unit, loader.buildProgress
end

function blocks.conveyor()
	local conveyor = put(Blocks.payloadConveyor, 12, 12, Team.sharded, 0)
	local made = UnitTypes.flare:create(Team.sharded)
	made:set(200, 200)
	conveyor.item = UnitPayload.new(made)
	conveyor.step = 1
	conveyor:updateTile()
	return 2, conveyor.item == nil, conveyor.step
end

function blocks.fire()
	Damage.dynamicExplosion(160, 160, 21, 0, 0, 8, true)
	Time.delta = 2
	for _ = 1, 4 do
		Time.update()
	end
	return 0
end

function blocks.node()
	put(Blocks.battery, 12, 12, Team.sharded, 0)
	put(Blocks.battery, 12, 16, Team.sharded, 0)
	local node = put(Blocks.powerNode, 14, 14, Team.sharded, 0)
	node:placed()
	local linked = node.power.links.size
	node:placed()
	return 2, linked, node.power.links.size
end

function blocks.objective()
	local FlagObjective = MapObjectives.FlagObjective
	local waits, met = FlagObjective.new("nothing", "waits"), FlagObjective.new("told", "met")
	local rules = Vars.state.rules
	rules.objectives:add({ waits, met })
	rules.objectiveFlags:add("told")
	rules.objectives:update()
	return 2, waits:isCompleted(), met:isCompleted()
end

local function executor(lines: { string }, made: any): any
	local exec = LExecutor.new()
	exec.privileged = true
	exec.team = Team.sharded
	exec.build = put(Blocks.worldProcessor, 3, 3, Team.sharded, 0)
	local code = string.gsub(table.concat(lines, "\n"), "spawnedBefore\n", "")
	exec:load(LAssembler.assemble(code .. "\nend\nset u 0\n", true))
	exec:optionalVar("u"):setobj(made)
	return exec
end

local function after(made: any): { any }
	local r = Vars.state.rules
	local out: { any } = {
		r.limitMapArea,
		r.limitX,
		r.limitY,
		r.limitWidth,
		r.limitHeight,
		r.objectiveFlags:contains("a"),
		r.bannedBlocks:contains(Blocks.router),
		r.bannedUnits:contains(UnitTypes.dagger),
		Groups.unit:size(),
		Groups.weather:size(),
		Vars.state.wave,
	}
	local tile = Vars.world:tile(5, 5)
	local rotation = if tile.build == nil then 0 else tile.build.rotation
	table.insert(out, `{tile:block().name} {tile:floor().name} {tile:overlay().name} {tile:team().id} {rotation}`)
	if made ~= nil then
		table.insert(out, made.stack.amount)
		table.insert(out, made:getDuration(StatusEffects.burning))
		table.insert(out, made:getDuration(StatusEffects.wet))
	end
	return out
end

local function each(cases: { any }, run: (case: any) -> ())
	local wrong = {}
	for _, case in cases do
		local label = `{case.name}, {case.role}`
		local ok, err = pcall(run, case)
		if not ok then
			table.insert(wrong, `{label}: {err}`)
		end
	end
	if #wrong > 0 then
		error("\n" .. table.concat(wrong, "\n"), 0)
	end
end

return keep({ Core, Vars, Time }, {
	["blocks, spawners and objectives do and send what Java's do, alone, as a server and as a client"] = function()
		within(function()
			local ran = 0
			each(java.blocks, function(case)
				game(case.role)
				local values = table.pack(blocks[case.name]())
				local got: { any } = {}
				for i = 2, values[1] + 1 do
					table.insert(got, value("", values[i]))
				end
				table.insert(got, Groups.unit:size())
				table.insert(got, Groups.bullet:size())
				table.insert(got, Mathf.rand:nextInt())
				assert.equal(got, case.after)
				assert.equal(sent, case.sent, "sent")
				ran += 1
			end)
			assert.equal(ran, 3 * 13)
		end)
	end,

	["a client that hears of a spawned unit shows it, and its shockwave half a second on, as WaveSpawner.java does"] = function()
		within(function()
			game("client")
			local shown: { any } = {}
			local listener = Effect.listener
			Effect.listener = {
				create = function(effect: any, x: number, y: number, rotation: number, _color: any, data: any)
					table.insert(shown, { effect == Fx.unitSpawn, effect == Fx.spawn, x, y, rotation, data } :: { any })
				end,
			}
			local ok, err = pcall(function()
				Remote.handleClient({ call = "spawnEffect", x = 80, y = 96, rotation = 37, u = UnitTypes.dagger })
				assert.equal(#shown, 1)
				assert.equal(table.move(shown[1], 1, 5, 1, {}), { true, false, 80, 96, 37 })
				assert.truthy(shown[1][6] == UnitTypes.dagger, "it shows the unit's type")
				for _ = 1, 29 do
					Time.update()
				end
				assert.equal(#shown, 1)
				Time.update()
				assert.equal(#shown, 2)
				assert.equal(table.move(shown[2], 1, 4, 1, {}), { false, true, 80, 96 })
			end)
			Effect.listener = listener
			if not ok then
				error(err, 0)
			end
		end)
	end,

	["logic's instructions do and send what Java's do, alone, as a server and as a client"] = function()
		within(function()
			each(java.logic, function(case)
				game(case.role)
				local made: any = nil
				if case.lines[1] == "spawnedBefore" then
					made = unit(UnitTypes.mono, Team.sharded, 100, 100)
					made:addItem(Items.copper, 5)
					made:apply(StatusEffects.burning, 50)
					Vars.state.teams:updateTeamStats()
				end
				local group = SpawnGroup.new(UnitTypes.dagger)
				group.end_, group.unitAmount, group.max = 10, 2, 5
				Vars.state.rules.spawns = Seq.with(group)
				local exec = executor(case.lines, made)
				for i, step in case.steps do
					sent = {}
					exec:runOnce()
					assert.equal(sent, step.sent, `step {i}: sent`)
					assert.equal(after(made), step.after, `step {i}`)
				end
			end)
		end)
	end,

	["the map's area darkens a client anew, and a ban makes its build menu anew"] = function()
		within(function()
			local lines = {}
			for _, case in java.logic do
				lines[case.name] = case.lines
			end
			for _, case in java.screen do
				game("alone")
				local exec = executor(lines[case.name], nil)
				local darkened, rebuilt = 0, 0
				Vars.renderer = {
					updateAllDarkness = function(_self: any)
						darkened += 1
					end,
				}
				Vars.ui = {
					hudfrag = {
						blockfrag = {
							rebuild = function(_self: any)
								rebuilt += 1
							end,
						},
					},
				}
				Vars.headless = case.headless
				for i, step in case.steps do
					exec:runOnce()
					assert.equal({ darkened, rebuilt }, step, `{case.name}, headless {case.headless}, step {i}`)
				end
				Vars.headless, Vars.renderer, Vars.ui = true, nil, nil
			end
		end)
	end,

	["the command objective waits for a client's unit that has a command"] = function()
		within(function()
			game("alone")
			local got = {}
			local objective = MapObjectives.CommandModeObjective.new()
			table.insert(got, objective:update())
			Vars.headless = false
			local selected = Seq.new()
			Vars.control = { input = { selectedUnits = selected } }
			table.insert(got, objective:update())
			local idle, wave, ordered =
				UnitTypes.dagger:create(Team.sharded),
				UnitTypes.dagger:create(Team.sharded),
				UnitTypes.dagger:create(Team.sharded)
			idle:setController(CommandAI.new())
			wave:setController(GroundAI.new())
			local ai = CommandAI.new()
			ordered:setController(ai)
			for _, one in { wave, idle, ordered } do
				selected:add(one)
			end
			table.insert(got, objective:update())
			ai:commandPosition(Vec2.new(50, 60))
			table.insert(got, objective:update())
			assert.equal(got, java.command)
		end)
	end,

	["a marker takes its picture from a display or a canvas that is on the map"] = function()
		within(function()
			game("alone")
			Vars.headless = false
			drawn.setup()
			local CanvasBuild = (require("../../../src/core/world/blocks/logic/CanvasBlock") :: any).CanvasBuild
			local DisplayBuild = (require("../../../src/core/world/blocks/logic/LogicDisplay") :: any).LogicDisplayBuild
			local asked: { any } = {}
			local function asks(name: string): (...any) -> ()
				return function()
					table.insert(asked, name)
				end
			end
			local function paper(size: number): any
				return Texture.new("paper", size, size)
			end
			local errorRegion = TextureRegion.newInt(paper(16), 0, 0, 16, 16)
			Core.atlas = {
				find = function(_self: any, name: string): any
					assert.equal(name, "error")
					return errorRegion
				end,
			}
			for _, case in java.pictures do
				asked = {}
				local page = paper(32)
				local gone = case.has == "a disposed one"
				page.isDisposed = function()
					return gone
				end
				local build: any
				if case.kind == "canvas" then
					build = setmetatable({}, CanvasBuild)
					build.updateTexture = function(self: any)
						table.insert(asked, "updateTexture")
						if case.has ~= "nothing" then
							self.texture = page
						end
					end
					build.texture = if case.has == "nothing" then nil else page
				elseif case.kind == "building" then
					build = Blocks.router:newBuilding()
				else
					build = setmetatable({}, DisplayBuild)
					local root = if case.kind == "part" then setmetatable({}, DisplayBuild) :: any else build
					root.ensureBuffer, root.processCommands = asks("ensureBuffer"), asks("processCommands")
					root.getBufferRegion = function(_self: any, out: any)
						table.insert(asked, "getBufferRegion")
						out:set(TextureRegion.newInt(page, 4, 6, 8, 10))
					end
					build.rootDisplay = root
					-- a frame buffer never says that it is disposed
					root.buffer = if case.has == "nothing"
						then nil
						else require("../../../src/core/arc/graphics/gl/FrameBuffer").new(8, 8)
				end
				if case.kind ~= "building" then
					build.isAdded = function()
						return case.here
					end
				end
				local marker = MapObjectives.TextureMarker.new()
				-- a canvas without a picture leaves the region as it was
				marker.fetchedRegion = TextureRegion.newInt(paper(7), 1, 1, 1, 1)
				marker:setTexture(build)
				local region = marker.fetchedRegion
				local shown =
					{ region.texture.width, region:getX(), region:getY(), region.width, region.height } :: { any }
				table.insert(asked, shown)
				marker.setTexture = function(_self: any, texture: any)
					table.insert(asked, `set {texture}`)
				end
				marker:draw(1)
				assert.equal(asked, case.asked, `{case.kind}, on the map {case.here}, with {case.has}`)
			end
		end)
	end,
})
