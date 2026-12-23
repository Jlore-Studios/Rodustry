--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays a scenario that a Java harness ran in a small headless world (tools/extract/VectorsPayloads.java's Scenario
-- writes the log): the same operations, in the same order, in the port. Every sample must match to the bit: the bytes
-- each building saves, the watched fields it doesn't, and where the game's random numbers end. The first difference is
-- an error that names the scenario, the tick, the building and the field.

local Blocks = require("../src/core/content/Blocks")
local BlockIndexer = require("../src/core/ai/BlockIndexer")
local BuildPayload = require("../src/core/world/blocks/payloads/BuildPayload")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local ControlPathfinder = require("../src/core/ai/ControlPathfinder")
local Core = require("../src/core/arc/Core")
local CommandAI = require("../src/core/ai/types/CommandAI")
local ContentType = require("../src/core/ctype/ContentType")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local Events = require("../src/core/arc/Events")
local EventType = require("../src/core/game/EventType")
local EntityGroup = require("../src/core/entities/EntityGroup")
local EntityProcess = require("../src/core/entities/EntityProcess")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local LAccess = require("../src/core/logic/LAccess")
local Logic = require("../src/core/core/Logic")
local Mathf = require("../src/core/arc/math/Mathf")
local Pathfinder = require("../src/core/ai/Pathfinder")
local Pools = require("../src/core/arc/util/pooling/Pools")
local Pending = require("../src/core/ai/Pending")
local Planets = require("../src/core/content/Planets")
local Point2 = require("../src/core/arc/math/geom/Point2")
local PayloadSeq = require("../src/core/type/PayloadSeq")
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local QuadTree = require("../src/core/arc/math/geom/QuadTree")
local Reads = require("../src/core/arc/util/io/Reads")
local Rect = require("../src/core/arc/math/geom/Rect")
local SectorInfo = require("../src/core/game/SectorInfo")
local Senseable = require("../src/core/logic/Senseable")
local Seq = require("../src/core/arc/struct/Seq")
local Settings = require("../src/core/arc/Settings")
local Team = require("../src/core/game/Team")
local Time = require("../src/core/arc/util/Time")
local UnitPayload = require("../src/core/world/blocks/payloads/UnitPayload")
local Vars = require("../src/core/Vars")
local Vec2 = require("../src/core/arc/math/geom/Vec2")
local World = require("../src/core/core/World")
local Writes = require("../src/core/arc/util/io/Writes")
local listeners = require("../tools/listeners")
local longhex = require("./longhex")

local replay = {}

export type Op = { [string]: any }
export type Scenario = { name: string, w: number, h: number, id: number, ops: { Op }, rand: { string } }

-- Java fields the port gives another name, for each a method takes theirs (CLAUDE.md, rule 3).
local RENAMED: { [string]: string } = {
	progress = "progressField",
	warmup = "warmupField",
	totalProgress = "totalProgressField",
	recipe = "recipeField",
	constructing = "constructingField",
	config = "configField",
}

-- Watched fields that are ints in Java: the log holds a float as its bits, and an int as itself.
local INTS: { [string]: boolean } = {
	rotation = true,
	step = true,
	stepAccepted = true,
	recDir = true,
	currentPlan = true,
	currentTier = true,
	config = true,
	lastTier = true,
	lastChange = true,
	readUnitId = true,
	priority = true,
}

local scratch = buffer.create(4)

local function toFloat(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local function toBits(value: number): number
	buffer.writef32(scratch, 0, value)
	return buffer.readu32(scratch, 0)
end

local logic: any = nil
local launched: { content: any, world: any } = { content = nil, world = nil }

-- InputHandler's calls for a cargo drone, line by line, until the ui lane's port of it lands. Upstream's also send items
-- flying, an effect, which a headless game doesn't make.
local inputHandler = {}

function inputHandler.takeItems(build: any, item: any, amount: number, to: any)
	if to == nil or build == nil then
		return
	end
	local removed = build:removeStack(item, math.min(to:maxAccepted(item), amount))
	if removed == 0 then
		return
	end
	to:addItem(item, removed)
end

function inputHandler.transferItemTo(unit: any, item: any, amount: number, _x: number, _y: number, build: any)
	if build == nil or build.items == nil or item == nil then
		return
	end
	if unit ~= nil and unit:item() == item then
		unit.stack.amount = math.max(unit.stack.amount - amount, 0)
	end
	if amount > 0 then
		build:handleStack(item, amount, unit)
	end
end

-- The launch: the content and one Logic, as the Java harness's setup makes them. Once for a spec's scenarios, and again
-- where a spec before this one in its process made Vars anew.
local function launch()
	Vars.headless = true
	if logic == nil or Vars.content ~= launched.content then
		Vars.init()
		Vars.world = World.new()
		Vars.content:createBaseContent()
		logic = Logic.new()
		Vars.content:init()
		launched.content, launched.world = Vars.content, Vars.world
	end
	Vars.world = launched.world
end

-- The UnitCreateEvents fired since the log last asked.
local created: { any } = {}

-- Runs a test in the launched game and leaves none of it to the next spec in its process but the content.
local function launchedFor<T...>(test: () -> T...): T...
	local headless, world, settings, indexer = Vars.headless, Vars.world, Core.settings, Vars.indexer
	local pathfinder, controlPath = Vars.pathfinder, Vars.controlPath
	Pending.provide("Call", inputHandler)
	-- Java's static, which a placed node raises.
	local maxRange = PowerNode.maxRange
	launch()
	Core.settings = Settings.new()
	-- These listen for good, as nothing in Java makes a second one: what they add here is taken away after.
	local _, listening = listeners.capture(function()
		Vars.indexer = BlockIndexer.new()
		Vars.pathfinder = Pathfinder.new()
		Vars.controlPath = ControlPathfinder.new()
		Events.on(EventType.UnitCreateEvent, function(event: any)
			table.insert(created, event)
		end)
	end)
	listeners.add(listening)
	local results = table.pack(pcall(test :: any))
	listeners.remove(listening)
	ControlPathfinder.initialized = false
	Vars.headless, Vars.world, Core.settings, Vars.indexer = headless, world, settings, indexer
	Vars.pathfinder, Vars.controlPath = pathfinder, controlPath
	Pending.provide("Call", nil)
	PowerNode.maxRange = maxRange
	Groups.clear()
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n) :: any
end

local function block(name: string): any
	local found = Vars.content:block(name)
	if found == nil or found.name ~= name then
		error(`no block {name}`, 0)
	end
	return found
end

local function named(kind: any, name: string): any
	return assert(Vars.content:getByName(kind, name), `no {kind.name} {name}`)
end

local function bytesFrom(of: any, method: string): string
	local stream = ByteArrayOutputStream.new()
	of[method](of, Writes.new(DataOutputStream.new(stream)))
	return longhex.bytesToHex(stream:toByteArray())
end

-- A building's save bytes, with what an assembler was given sorted, as the log has it: Java writes it in the order of a
-- map whose keys have Object's hash code (VectorsPayloads' bytes).
local function hexOf(build: any): string
	local hex = bytesFrom(build, "writeAll")
	if PayloadSeq.instanceOf(build.blocks) then
		local blocks = bytesFrom(build.blocks, "write")
		local entries = {}
		for i = 5, #blocks, 14 do
			table.insert(entries, string.sub(blocks, i, i + 13))
		end
		table.sort(entries)
		-- The last place they are at, as Java's lastIndexOf finds it.
		local at = #hex - #blocks + 1
		while string.sub(hex, at, at + #blocks - 1) ~= blocks do
			at -= 1
		end
		hex = string.sub(hex, 1, at - 1)
			.. string.sub(blocks, 1, 4)
			.. table.concat(entries)
			.. string.sub(hex, at + #blocks)
	end
	return hex
end

-- A building's bytes, or nil, which the clock counts, when it holds a unit: EntityIO can't write one yet.
local function bytesOf(build: any, clock: { unwritten: number }): string?
	local ok, hex = pcall(hexOf, build)
	if ok then
		return hex
	elseif string.find(tostring(hex), "EntityIO: not yet ported (TypeIO)", 1, true) == nil then
		error(hex, 0)
	end
	clock.unwritten += 1
	return nil
end

-- Long.toHexString of a long's halves.
local function hexLong(hi: number, lo: number): string
	return if hi == 0 then string.format("%x", lo) else string.format("%x%08x", hi, lo)
end

-- A value as text that says what it is, the same from the log and from the port.
local function show(value: any): string
	if type(value) == "table" then
		local parts = {}
		for _, item in value do
			table.insert(parts, show(item))
		end
		return `[{table.concat(parts, ", ")}]`
	end
	return if type(value) == "string" then `"{value}"` else tostring(value)
end

-- A port's value in the log's form (Scenario.value).
local function logged(name: string, value: any): any
	if value == nil or type(value) == "boolean" or type(value) == "string" then
		return if value == nil then "null" else value
	elseif type(value) == "number" then
		return if INTS[name] then value else toBits(value)
	elseif EntityProcess.is(value, "UnitComp") then
		return value.id
	elseif value.tile ~= nil and value.block ~= nil then
		return { value.tile.x, value.tile.y }
	elseif type(value.content) == "function" then
		return value:content().name
	elseif value.name ~= nil then
		return value.name
	elseif type(value.removeFirst) == "function" or Seq.instanceOf(value) then
		local out = {}
		for i = 0, value.size - 1 do
			table.insert(out, logged(name, value:get(i)))
		end
		return out
	elseif value.trns ~= nil then
		return { toBits(value.x), toBits(value.y) }
	end
	local out = {}
	for _, item in value do
		table.insert(out, toBits(item))
	end
	return out
end

local function configValue(value: any): any
	if type(value) ~= "table" then
		return nil
	elseif value.block then
		return block(value.block)
	elseif value.unit then
		return named(ContentType.unit, value.unit)
	elseif value.item then
		return named(ContentType.item, value.item)
	elseif value.command then
		return Vars.content:getBy(ContentType.unitCommand):find(function(command: any): boolean
			return command.name == value.command
		end)
	elseif value.point then
		return Point2.new(value.point[1], value.point[2])
	end
	return value.int
end

local function buildAt(x: number, y: number): any
	return assert(Vars.world:build(x, y), `no building at {x}, {y}`)
end

local function counter(stats: any, item: any): any
	local stat = stats:get(item)
	return if stat == nil then "null" else toBits(stat.counter)
end

-- Teams.updateTeamStats, line by line, until the game lane's port of it lands.
local function updateTeamStats()
	local teams, rules = Vars.state.teams, Vars.state.rules
	teams.present:clear()
	teams.bosses:clear()

	-- The teams' data by Teams.get: Team.data and TeamData.active look the game up for each of 256 teams.
	for _, team in Team.all do
		local data = teams:get(team)
		data.presentFlag = data.buildings.size > 0
		data.unitCount = 0
		data.units:clear()
		data.players:clear()
		if data.cores.size > 0 then
			data.lastCore = data.cores:first()
		end
		if data.unitTree ~= nil then
			data.unitTree:clear()
		end
		if data.typeCounts ~= nil then
			for i = 1, #data.typeCounts do
				data.typeCounts[i] = 0
			end
		end
		if data.unitsByType ~= nil then
			for _, units in data.unitsByType do
				units:clear()
			end
		end
	end

	local function count(unit: any)
		unit.team:data():updateCount(unit.type, 1)
		if EntityProcess.is(unit, "PayloadComp") then
			for _, payload in unit.payloads do
				if UnitPayload.instanceOf(payload) then
					count(payload.unit)
				end
			end
		end
	end

	for _, unit in Groups.unit do
		if unit.type ~= nil then
			local data = unit.team:data()
			if data.unitTree == nil then
				data.unitTree = QuadTree.new(Vars.world:getQuadBounds(Rect.new()))
			end
			data.unitTree:insert(unit)
			data.units:add(unit)
			data.presentFlag = true
			if unit.team == Vars.state.rules.waveTeam and unit:isBoss() then
				teams.bosses:add(unit)
			end
			if data.unitsByType == nil then
				-- As long as the unit types are, as Java's array is.
				data.unitsByType = {}
				for i = 1, Vars.content:getBy(ContentType.unit).size do
					data.unitsByType[i] = Seq.new()
				end
			end
			data.unitsByType[unit.type.id + 1]:add(unit)
			count(unit)
		end
	end

	for _, team in Team.all do
		local data = teams:get(team)
		if data.presentFlag or (rules.waves and team == rules.waveTeam) or data.cores.size > 0 then
			teams.present:add(data)
		end
	end
end

-- One operation. watch holds each block's watched fields, and tick the scenario's count.
local function perform(op: Op, watch: { [string]: { string } }, clock: { tick: number, units: boolean })
	local function same(what: string, actual: any, expected: any)
		local a, b = show(actual), show(expected)
		if a ~= b then
			error(`{what}: {a}, not {b}`, 0)
		end
	end

	local kind = op.op
	if kind == "watch" then
		watch[op.block] = op.fields
	elseif kind == "watchUnits" then
		clock.units = true
	elseif kind == "rule" then
		Vars.state.rules[op.name] = if type(op.value) == "table" then toFloat(op.value.f) else op.value
	elseif kind == "cheat" then
		Vars.state.rules.teams:get(Team.get(op.team)).cheat = true
	elseif kind == "place" then
		Vars.world:tile(op.x, op.y):setBlock(block(op.block), Team.get(op.team), op.rot)
	elseif kind == "remove" then
		Vars.world:tile(op.x, op.y):remove()
	elseif kind == "config" then
		buildAt(op.x, op.y):configured(nil, configValue(op.value))
	elseif kind == "enabled" then
		buildAt(op.x, op.y).enabled = op.value
	elseif kind == "control" then
		buildAt(op.x, op.y):control((LAccess :: any)[op.type], op.p1, 0, 0, 0)
	elseif kind == "items" then
		buildAt(op.x, op.y).items:add(named(ContentType.item, op.item), op.amount)
	elseif kind == "liquid" then
		buildAt(op.x, op.y).liquids:add(named(ContentType.liquid, op.liquid), toFloat(op.amount))
	elseif kind == "accepts" then
		local b = buildAt(op.x, op.y)
		local result
		if op.kind == "item" then
			result = b:acceptItem(b, named(ContentType.item, op.name))
		elseif op.kind == "liquid" then
			result = b:acceptLiquid(b, named(ContentType.liquid, op.name))
		else
			result = b:acceptPayload(b, BuildPayload.new(block(op.name), b.team))
		end
		same(`accepts {op.name}`, result, op.out)
	elseif kind == "payload" then
		local to, from = buildAt(op.x, op.y), buildAt(op.sx, op.sy)
		local pay = BuildPayload.new(block(op.block), to.team)
		for _, fill in op.fill do
			if fill.power then
				pay.build.power.status = toFloat(fill.power)
			elseif fill.liquid then
				pay.build.liquids:add(named(ContentType.liquid, fill.liquid), toFloat(fill.amount))
			else
				pay.build.items:add(named(ContentType.item, fill.item), fill.amount)
			end
		end
		local accepted = to:acceptPayload(from, pay)
		if accepted then
			to:handlePayload(from, pay)
		end
		same(`takes {op.block}`, accepted, op.out)
	elseif kind == "unit" then
		local u = named(ContentType.unit, op.type):create(Team.get(op.team))
		u:set(toFloat(op.x), toFloat(op.y))
		u.rotation = toFloat(op.rot)
		u.health = toFloat(op.health)
		u:add()
	elseif kind == "removeUnits" then
		while Groups.unit:size() > 0 do
			Groups.unit:index(0):remove()
		end
	elseif kind == "unitPayload" then
		local to, from = buildAt(op.x, op.y), buildAt(op.sx, op.sy)
		local pay = UnitPayload.new(named(ContentType.unit, op.type):create(to.team))
		local accepted = to:acceptPayload(from, pay)
		if accepted then
			to:handlePayload(from, pay)
		end
		same(`takes {op.type}`, accepted, op.out)
	elseif kind == "command" then
		buildAt(op.x, op.y):onCommand(Vec2.new(toFloat(op.tx), toFloat(op.ty)))
	elseif kind == "sense" then
		local out = buffer.create(8)
		buffer.writef64(out, 0, buildAt(op.x, op.y):sense((LAccess :: any)[op.type]))
		same(`senses {op.type}`, hexLong(buffer.readu32(out, 4), buffer.readu32(out, 0)), op.out)
	elseif kind == "campaign" then
		local sectors = Planets.serpulo.sectors
		local current = sectors:get(op.sector)
		current.info = SectorInfo.new()
		current.info.destination = sectors:get(op.destination)
		current.info.destination.info = SectorInfo.new()
		current.info.importRateCache = table.create(Vars.content:items().size, 0)
		current.info.importRateCache[named(ContentType.item, op.item).id + 1] = toFloat(op.rate)
		Vars.state.rules.sector = current
	elseif kind == "sectorInfo" then
		local info, item = Vars.state.rules.sector.info, named(ContentType.item, op.item)
		same(`{op.item}'s timer`, toBits(info.importCooldownTimers:get(item, -1)), op.timer)
		same(`{op.item} exported`, counter(info.export, item), op.exported)
		same(`{op.item} imported`, counter(info.imports, item), op.imported)
	elseif kind == "step" then
		local delta = toFloat(op.delta)
		Time.setDeltaProvider(function()
			return delta
		end)
		local nextSample = 1
		for i = 1, op.n do
			clock.tick += 1
			Vars.state.tick += delta
			Vars.state.updateId += 1
			updateTeamStats()
			Time.update()
			logic:updateEntities()
			if i % op.every == 0 or i == op.n then
				local expected = op.samples[nextSample]
				nextSample += 1
				same("tick", clock.tick, expected.tick)
				local index = 0
				for _, b in Groups.build :: any do
					index += 1
					local java = expected.builds[index]
					local at = `tick {clock.tick}, {b.block.name} at {b.tile.x}, {b.tile.y}`
					same(`{at}: order`, { b.tile.x, b.tile.y, b.block.name }, java and { java[1], java[2], java[3] })
					local fields = watch[b.block.name] or {}
					for f, name in fields do
						-- A repair point's own float rotation hides the building's in Java, and is rotationField here.
						if name == "rotation" and b.rotationField ~= nil then
							same(`{at}: {name}`, toBits(b.rotationField), java[5][f])
						else
							same(`{at}: {name}`, logged(name, b[RENAMED[name] or name]), java[5][f])
						end
					end
					local hex = bytesOf(b, clock)
					if hex ~= nil then
						same(`{at}: bytes`, hex, java[4])
					end
				end
				same(`tick {clock.tick}: buildings`, index, #expected.builds)
				if clock.units then
					local units = {}
					for _, u in Groups.unit :: any do
						local floats = { toBits(u.x), toBits(u.y), toBits(u.rotation), toBits(u.health) }
						table.insert(
							units,
							{ u.id, u.type.name, floats[1], floats[2], floats[3], floats[4], u.team.id }
						)
					end
					same(`tick {clock.tick}: units`, units, expected.units)
				end
			end
		end
	elseif kind == "ask" then
		local b = buildAt(op.x, op.y)
		-- A field that shares a method's name leaves the method a "get" (CLAUDE.md, rule 3).
		local method = b[op.method]
		if type(method) ~= "function" then
			method = b[`get{string.upper(string.sub(op.method, 1, 1))}{string.sub(op.method, 2)}`]
		end
		same(`{op.method}()`, logged(op.method, method(b)), op.out)
	elseif kind == "senseObject" then
		local sensed = buildAt(op.x, op.y):senseObject((LAccess :: any)[op.type])
		same(`senses {op.type}`, if sensed == Senseable.noSensed then "noSensed" else logged("", sensed), op.out)
	elseif kind == "set" then
		local b = buildAt(op.x, op.y)
		assert(type(b[op.name]) == "number", op.name)
		b[op.name] = op.value
	elseif kind == "flag" then
		local of = block(op.block)
		assert(type(of[op.name]) == "boolean", op.name)
		of[op.name] = op.value
	elseif kind == "commands" then
		local told = {}
		for _, unit in Groups.unit do
			local ai = unit.controller
			if not CommandAI.instanceOf(ai) then
				table.insert(told, { unit.id })
				continue
			end
			local at = ai.targetPos
			table.insert(
				told,
				{
					unit.id,
					if ai.commandField == nil then "null" else ai.commandField.name,
					if at == nil then "null" else { toBits(at.x), toBits(at.y) },
				} :: { any }
			)
		end
		same("commands", told, op.out)
	elseif kind == "created" then
		local made = {}
		for _, event in created do
			local tile = event.spawner.tile
			table.insert(made, { event.unit.id, event.unit.type.name, tile.x, tile.y } :: { any })
		end
		table.clear(created)
		same("created", made, op.out)
	elseif kind == "ban" then
		Vars.state.rules.bannedUnits:add(named(ContentType.unit, op.type))
	elseif kind == "killUnit" then
		Groups.unit:index(op.index):kill()
	elseif kind == "overwrote" then
		buildAt(op.x, op.y):overwrote(Seq.with(buildAt(op.ox, op.oy)))
	elseif kind == "load" then
		local b = buildAt(op.x, op.y)
		local input = DataInputStream.new(ByteArrayInputStream.new(longhex.hexToBytes(hexOf(b))))
		b:readAll(Reads.new(input), b:version())
	elseif kind == "places" then
		local tiles = Vars.world.tiles
		for rotation = 0, 3 do
			local can = {}
			for i = 0, tiles.width * tiles.height - 1 do
				local fits = block(op.block):canPlaceOn(tiles:geti(i), Team.get(op.team), rotation)
				can[i + 1] = if fits then "1" else "0"
			end
			same(`{op.block} at rotation {rotation}`, table.concat(can), op.out[rotation + 1])
		end
	elseif kind == "reread" then
		local index = 0
		for _, b in Groups.build :: any do
			index += 1
			local other = b.block:newBuilding():create(b.block, b.team)
			other.tile = b.tile
			local hex = bytesOf(b, clock)
			if hex ~= nil then
				local input = DataInputStream.new(ByteArrayInputStream.new(longhex.hexToBytes(hex)))
				other:readAll(Reads.new(input), b:version())
				same(`{b.block.name} at {b.tile.x}, {b.tile.y} read again`, hexOf(other), op.out[index])
			else
				-- Java's read makes a unit and its controller, whose timers are random.
				local unit = b.payload.unit.type.constructor()
				unit:setType(b.payload.unit.type)
			end
		end
		same("buildings read again", index, #op.out)
	else
		error(`unknown operation {kind}`, 0)
	end
end

-- Runs a scenario from the log, and errors at the first thing that differs from Java's.
local function run(scenario: Scenario): number
	logic:reset()
	Groups.clear()
	-- An earlier spec's entities may still wait to be pooled, and a fire draws new timers as it is.
	Groups.updatePooling()
	-- A new entity takes an id and one from a pool doesn't, so the pools start empty, as Java's did.
	Pools.clear()
	Time.setInternalTime(0)
	Time.time = 0
	Time.delta = 1
	Mathf.rand:setSeed(20261223)
	-- The next id only goes up, but past the last int it starts at 0 again.
	EntityGroup.checkNextId(2147483647)
	EntityGroup.nextId()
	EntityGroup.checkNextId(scenario.id - 1)
	local tiles = Vars.world:resize(scenario.w, scenario.h)
	Vars.world:beginMapLoad()
	tiles:fill()
	for i = 0, scenario.w * scenario.h - 1 do
		tiles:geti(i):setFloor(Blocks.stone)
	end
	Vars.world:endMapLoad()
	Vars.state:set(GameState.State.playing)

	table.clear(created)
	local watch, clock = {}, { tick = 0, units = false, unwritten = 0 }
	for i, op in scenario.ops do
		local ok, err = xpcall(perform, function(message: any): string
			return if type(message) == "string" and string.find(message, "^%S+:%d+: ") == nil
				then message
				else `{message}\n{debug.traceback()}`
		end, op, watch, clock)
		if not ok then
			error(`{scenario.name}, operation {i} ({op.op}): {err}`, 0)
		end
	end
	for half = 0, 1 do
		local text = hexLong(Mathf.rand:getState(half))
		if text ~= scenario.rand[half + 1] then
			error(`{scenario.name}: the random numbers' state {half} is {text}, not {scenario.rand[half + 1]}`, 0)
		end
	end
	return clock.unwritten
end

-- Runs a scenario, with settings of its own, as the Java harness has: what a campaign unlocks is saved there.
-- Returns how many samples of a building with a unit in it had no bytes to compare: EntityIO can't write a unit yet.
function replay.run(scenario: Scenario): number
	local unwritten = launchedFor(function()
		return run(scenario)
	end)
	for _, list in { Vars.content:items(), Vars.content:liquids() } do
		for _, content in list do
			content.unlocked = false
		end
	end
	return unwritten
end

-- A building's bytes read into a new building of its block and written again.
local function reread(kind: any, hex: string): string
	local build = kind:newBuilding():create(kind, Team.sharded)
	local input = ByteArrayInputStream.new(longhex.hexToBytes(hex))
	build:readAll(Reads.new(DataInputStream.new(input)), build:version())
	if input:available() ~= 0 then
		error(`left {input:available()} bytes unread`, 0)
	end
	return hexOf(build)
end

-- Every distinct state a scenario's buildings saved, read and written again: the bytes must be Java's. It needs no
-- world, so it holds the save format on its own. A block in holdsUnits saves its units' ids, which it looks up once it
-- updates: until then it writes none, in Java too, so only Java's own reread (the "reread" op) says what it writes.
-- Returns how many states it held.
local function saves(scenario: Scenario, holdsUnits: { [string]: boolean }?): number
	local seen, held = {}, 0
	local last: any = nil

	local function check(name: string, hex: string, expected: string, tick: number)
		local ok, written = pcall(reread, block(name), hex)
		if not ok or written ~= expected then
			error(`{scenario.name}, tick {tick}, {name}: {hex} came back as {written}, not {expected}`, 0)
		end
		held += 1
	end

	for _, op in scenario.ops do
		if op.op == "step" then
			for _, at in op.samples do
				last = at
				for _, java in at.builds do
					local name, hex = java[3], java[4]
					if not seen[name .. hex] and not (holdsUnits ~= nil and holdsUnits[name]) then
						seen[name .. hex] = true
						check(name, hex, hex, at.tick)
					end
				end
			end
		elseif op.op == "reread" then
			for i, java in last.builds do
				check(java[3], java[4], op.out[i], last.tick)
			end
		end
	end
	return held
end

function replay.saves(scenario: Scenario, holdsUnits: { [string]: boolean }?): number
	return launchedFor(function()
		return saves(scenario, holdsUnits)
	end)
end

-- A test that waits for a part of the port, which its errors name ("not yet ported (what)"), as a parity scenario's
-- "pending" does: it may stop there and nowhere else. Once the part lands, whatever is wrong shows.
function replay.waiting(what: string, test: () -> ())
	local ok, err = pcall(test)
	if not ok and string.find(tostring(err), `not yet ported ({what})`, 1, true) == nil then
		error(err, 0)
	end
end

-- For tests/blockdraws.luau and the revisions' spec.
replay.launchedFor = launchedFor
replay.block = block
replay.hexOf = hexOf
replay.RENAMED = RENAMED

return replay
