--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays a scenario that tools/extract/VectorsDistribution.java ran in a small headless world: the same operations, in
-- the same order, in the port. Every sample must match to the bit: the bytes each building saves, the watched fields it
-- doesn't, and where the game's random numbers end. The first difference is an error that names the scenario, the tick,
-- the building and the field. The payloads lane's tests/worldreplay.luau reads the same format with that lane's own ops.

local BlockIndexer = require("../src/core/ai/BlockIndexer")
local Blocks = require("../src/core/content/Blocks")
local Building: any = require("../src/core/entities/Building")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local ContentLoader = require("../src/core/core/ContentLoader")
local ContentType = require("../src/core/ctype/ContentType")
local Camera: any = require("../src/core/arc/graphics/Camera")
local Core = require("../src/core/arc/Core")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local distributiondraws = require("./distributiondraws")
local DuctJunction = require("../src/core/world/blocks/distribution/DuctJunction")
local EntityGroup = require("../src/core/entities/EntityGroup")
local ItemBridge: any = require("../src/core/world/blocks/distribution/ItemBridge")
local Build = require("../src/core/world/Build")
local BuildPlan = require("../src/core/entities/units/BuildPlan")
local EventType: any = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Fx = require("../src/core/content/Fx")
local Fire: any = require("../src/core/entities/Fire")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local LAccess = require("../src/core/logic/LAccess")
local Logic = require("../src/core/core/Logic")
local MassDriver = require("../src/core/world/blocks/distribution/MassDriver")
local Mathf = require("../src/core/arc/math/Mathf")
local Planets = require("../src/core/content/Planets")
local Point2 = require("../src/core/arc/math/geom/Point2")
local Player = require("../src/core/entities/Player")
local Pools = require("../src/core/arc/util/pooling/Pools")
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local Puddle: any = require("../src/core/entities/Puddle")
local Reads = require("../src/core/arc/util/io/Reads")
local SectorDamage = require("../src/core/maps/SectorDamage")
local Senseable = require("../src/core/logic/Senseable")
local SectorInfo = require("../src/core/game/SectorInfo")
local Seq = require("../src/core/arc/struct/Seq")
local StackConveyor: any = require("../src/core/world/blocks/distribution/StackConveyor")
local Team = require("../src/core/game/Team")
local Time = require("../src/core/arc/util/Time")
local Unloader = require("../src/core/world/blocks/storage/Unloader")
local Vars = require("../src/core/Vars")
local Vec2 = require("../src/core/arc/math/geom/Vec2")
local WaveSpawner = require("../src/core/ai/WaveSpawner")
local World = require("../src/core/core/World")
local Writes = require("../src/core/arc/util/io/Writes")
local check = require("./assert")
local fs = require("@lune/fs")
local json = require("../tools/json")
local latest = require("./latest")
local listeners = require("../tools/listeners")
local longhex = require("./longhex")

local Trigger = EventType.Trigger

local replay = {}

export type Op = { [string]: any }
export type Scenario = { name: string, w: number, h: number, id: number, ops: { Op }, rand: { string } }

-- Watched fields that are ints in Java: the log holds a float as its bits, and an int as itself.
local INTS: { [string]: boolean } = {}
for name in
	string.gmatch(
		"len mid lastInserted blendbits blending blendsclx blendscly xscl yscl cdump rotations "
			.. "storageCapacity blendprox incoming state lastUsed",
		"%S+"
	)
do
	INTS[name] = true
end

local scratch = buffer.create(4)

-- What an older save has after a building's own bytes: VectorsDistribution.java's readOld makes the same.
local padding = table.create(9000)
for i = 0, 8999 do
	padding[i + 1] = string.format("%02x", bit32.band(i * i * 7 + i * 3, 0x3f))
end
local OLD_PADDING = table.concat(padding)

local function toFloat(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local function toBits(value: number): number
	buffer.writef32(scratch, 0, value)
	return buffer.readu32(scratch, 0)
end

local logic: any = nil
-- The replay's own world, and the content it was launched with: another spec in the process may replace that.
local ownWorld: any = nil
local launched: any = nil
local junction: any = nil

-- The duct junction: no upstream block is one, so the harness and the replay each make one. A content loader of its own
-- keeps it out of the game's.
local function ductJunction(): any
	if junction == nil then
		local content = Vars.content
		Vars.content = ContentLoader.new()
		junction = DuctJunction.new("duct-junction")
		Vars.content = content
		junction:init()
	end
	return junction
end

-- The indexer and the wave spawner that the replays use, and their listeners, which are only there while a scenario runs.
local indexer: any = nil
local spawner: any = nil
-- The player who steers a scenario's routers, once one does.
local pilot: any = nil
local listening: listeners.Listeners = {}

-- The launch: the content and one Logic, as the Java harness's setup makes them.
local function launch()
	if Vars.content ~= launched or not latest(launched) then
		Vars.init()
		local _, worlds = listeners.capture(function()
			ownWorld = World.new()
		end)
		Vars.world = ownWorld
		Vars.content:createBaseContent()
		-- What a Logic listens for stops at once: only its own methods are wanted, and its listeners would outlive the spec.
		Events.collect(function()
			logic = Logic.new()
		end)()
		Vars.content:init()
		local _, registered = listeners.capture(function()
			indexer = BlockIndexer.new()
			spawner = WaveSpawner.new()
		end)
		listening = table.move(registered, 1, #registered, #worlds + 1, worlds)
		launched = Vars.content
		junction = nil
		distributiondraws.load(ductJunction())
	end
	Vars.world = ownWorld
end

local function block(name: string): any
	if name == "duct-junction" then
		return ductJunction()
	end
	local found = Vars.content:block(name)
	if found == nil or found.name ~= name then
		error(`no block {name}`, 0)
	end
	return found
end

local function named(kind: any, name: string): any
	return (assert(Vars.content:getByName(kind, name), `no {kind.name} {name}`))
end

local function hexOf(build: any): string
	local stream = ByteArrayOutputStream.new()
	build:writeAll(Writes.new(DataOutputStream.new(stream)))
	return longhex.bytesToHex(stream:toByteArray())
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

-- A building's field by its Java name: the port adds Field to one that a method shares its name with, or that hides a
-- parent's (a mass driver's float rotation).
local function fieldOf(build: any, name: string): any
	local renamed = build[`{name}Field`]
	return if renamed ~= nil or type(build[name]) == "function" then renamed else build[name]
end

-- A port's value in the log's form (Scenario.value). isInt says how to log a number.
local function logged(name: string, value: any, isInt: boolean): any
	if value == nil then
		return "null"
	elseif type(value) == "boolean" or type(value) == "string" then
		return value
	elseif type(value) == "number" then
		return if isInt then value else toBits(value)
	elseif name == "occupied" then
		-- A Building[4] with nulls, which a Luau array holds as nils.
		local out = {}
		for i = 1, 4 do
			table.insert(out, logged("", value[i], false))
		end
		return out
	elseif value.tile ~= nil and value.block ~= nil then
		return { value.tile.x, value.tile.y }
	elseif value.floorField ~= nil then
		return { value.x, value.y }
	elseif value.name ~= nil then
		return value.name
	elseif value.canUnload ~= nil then
		-- An unloader's ContainerStat.
		local out = {}
		for _, field in { "building", "loadFactor", "canLoad", "canUnload", "lastUsed" } do
			table.insert(out, logged(field, value[field], INTS[field] == true))
		end
		return out
	end
	local out = {}
	if type(value.get) == "function" and value.size ~= nil and value.orderedItems == nil then
		for i = 0, value.size - 1 do
			table.insert(out, logged("", value:get(i), isInt))
		end
	else
		for _, item in value do
			table.insert(out, logged("", item, isInt))
		end
	end
	return out
end

local function configValue(value: any): any
	if type(value) ~= "table" then
		return nil
	elseif value.block then
		return block(value.block)
	elseif value.item then
		return named(ContentType.item, value.item)
	elseif value.liquid then
		return named(ContentType.liquid, value.liquid)
	elseif value.point then
		return Point2.new(value.point[1], value.point[2])
	end
	return value.int
end

local function buildAt(x: number, y: number): any
	return assert(Vars.world:build(x, y), `no building at {x}, {y}`)
end

-- Logic.updateEntities: the order the game updates its groups in, which isn't Groups.update()'s.
local function updateEntities()
	Groups.updatePooling()
	Groups.bullet:updatePhysics()
	Groups.unit:updatePhysics()
	Groups.player:update()
	Groups.effect:update()
	Groups.all:update()
	Groups.unit:update()
	Groups.powerGraph:update()
	Groups.build:update()
	Groups.bullet:update()
	Groups.bullet:collide()
end

local function centers(): { any }
	local builds: { any } = {}
	for i = 0, Vars.world:width() * Vars.world:height() - 1 do
		local tile = Vars.world.tiles:geti(i)
		if tile.build ~= nil and tile:isCenter() then
			table.insert(builds, tile.build)
		end
	end
	return builds
end

-- The buildings that update, in Groups.build's order, then the rest by tile, as the harness's all() lists them.
local function everyBuilding(): { any }
	local builds: { any } = {}
	for _, b in Groups.build :: any do
		table.insert(builds, b)
	end
	for _, b in centers() do
		if not b.added then
			table.insert(builds, b)
		end
	end
	return builds
end

-- Before an op that changes neighbors: wakes every building in the order of its tiles, as the harness's wake() does.
local function wake()
	for _, b in centers() do
		b:noSleep()
	end
end

-- After an op that changes neighbors: every building's proximity in the order of its tiles, as the harness's settle()
-- puts it, since Java's own order is its identity hashes'.
local function settle()
	local builds = centers()
	for _, b in builds do
		b.proximity:sort(function(p: any, q: any): number
			return p.tile:array() - q.tile:array()
		end)
	end
	for _, b in builds do
		if b.possibleBlocks ~= nil then
			b.possibleBlocks:clear()
		end
	end
	Pools.get(Unloader.ContainerStat, Unloader.ContainerStat.new):clear()
	for _, b in builds do
		b:onProximityUpdate()
	end
end

-- One operation. watch holds each block's watched fields, and tick the scenario's count.
local names: { [any]: string }? = nil

-- Runs body as a client that sees everything would, once the scenario is seen, and adds to out the effects it made and
-- what buildings sounded as they died (Scenario.look).
local function look(clock: any, out: { any }, body: () -> ())
	if not clock.seen then
		body()
		return
	end
	local effectNames: { [any]: string } = names or {}
	if names == nil then
		for name, effect in Fx :: any do
			if type(effect) == "table" then
				effectNames[effect] = name
			end
		end
		names = effectNames
	end
	local function quiet(): any
		return setmetatable({}, {
			__index = function()
				return function() end
			end,
		})
	end
	local renderer: any = Vars.renderer or {}
	local intensity, shakeTime = 0, 0
	renderer.enableEffects, renderer.blocks, renderer.minimap = true, quiet(), quiet()
	function renderer.shake(_self: any, strength: number, duration: number)
		intensity = math.max(intensity, Mathf.clamp(strength, 0, 100))
		shakeTime = math.max(shakeTime, duration)
	end
	local camera, wasRenderer, playDestroySound = Core.camera, Vars.renderer, Building.playDestroySound
	-- Notes the sound in place of playing it. Upstream's draws a pitch, too.
	Building.playDestroySound = function(b: any)
		local died = b.block
		local pitch = Mathf.random(died.destroyPitchMin, died.destroyPitchMax)
		table.insert(
			out,
			{
				"destroyed",
				toBits(b.tile:getX()),
				toBits(b.tile:getY()),
				toBits(pitch),
				toBits(died.destroySoundVolume),
			} :: any
		)
	end
	Core.camera = Camera.new()
	Core.camera.width, Core.camera.height = 10000, 10000
	Vars.renderer, Vars.headless = renderer, false
	local player, control = Vars.player, Vars.control
	Vars.control = {} :: any
	if clock.own then
		Vars.player = {
			team = Team.sharded,
		} :: any
	end
	local alarm = function()
		table.insert(out, { "teamCoreDamage" } :: any)
	end
	Events.on(Trigger.teamCoreDamage, alarm)
	local ok, err = xpcall(body, function(message: any): string
		return `{message}\n{debug.traceback()}`
	end)
	Vars.renderer, Vars.headless, Core.camera = wasRenderer, true, camera
	Building.playDestroySound = playDestroySound
	Vars.player, Vars.control = player, control
	Events.remove(Trigger.teamCoreDamage, alarm)
	if not ok then
		error(err, 0)
	end
	for _, e in Groups.effect:copy(Seq.new()) do
		table.insert(
			out,
			{
				effectNames[e.effect],
				toBits(e.x),
				toBits(e.y),
				toBits(e.rotation),
				bit32.band(e.color:rgba(), 0xffffffff),
				toBits(e.lifetime),
			} :: any
		)
		e:remove()
	end
	if intensity ~= 0 then
		table.insert(out, { "shake", toBits(intensity), toBits(shakeTime) } :: any)
	end
end

local function perform(op: Op, watch: { [string]: { string } }, clock: { tick: number, seen: boolean, own: boolean })
	local fx: { any } = {}
	local function same(what: string, actual: any, expected: any)
		local a, b = show(actual), show(expected)
		if a ~= b then
			error(`{what}: {a}, not {b}`, 0)
		end
	end

	local kind = op.op
	if kind == "watch" then
		watch[op.block] = op.fields
	elseif kind == "rule" then
		Vars.state.rules[op.name] = if type(op.value) == "table" then toFloat(op.value.f) else op.value
	elseif kind == "cheat" then
		Vars.state.rules.teams:get(Team.get(op.team)).cheat = true
	elseif kind == "client" then
		-- As a client's: the belts look at their neighbors, and power is short. Recaching is the renderer's.
		local recache = Building.recache
		Building.recache = function() end
		Vars.headless = false
		local ok, err = pcall(function()
			for _, b in everyBuilding() do
				if Building.instanceOf(b, StackConveyor.StackConveyorBuild) then
					b:onProximityUpdate()
				end
				if b.power ~= nil then
					b.power.status = toFloat(op.status)
				end
			end
		end)
		Vars.headless = true
		Building.recache = recache
		if not ok then
			error(err, 0)
		end
	elseif kind == "square" then
		for _, name in op.blocks do
			block(name).squareSprite = op.value
		end
	elseif kind == "place" then
		wake()
		Vars.world:tile(op.x, op.y):setBlock(block(op.block), Team.get(op.team), op.rot)
		settle()
	elseif kind == "remove" then
		wake()
		Vars.world:tile(op.x, op.y):remove()
		settle()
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
			error(`accepts a {op.kind}`, 0)
		end
		same(`accepts {op.name}`, result, op.out)
	elseif kind == "offer" then
		local from, to, item = buildAt(op.sx, op.sy), buildAt(op.x, op.y), named(ContentType.item, op.item)
		local results = {}
		look(clock, fx, function()
			for _ = 1, #op.out do
				local accepted = to:acceptItem(from, item)
				if accepted then
					to:handleItem(from, item)
				end
				table.insert(results, accepted)
			end
		end)
		same(`offered {op.item}`, results, op.out)
	elseif kind == "stack" then
		local b, item = buildAt(op.x, op.y), named(ContentType.item, op.item)
		local accepted = b:acceptStack(item, op.amount, nil)
		look(clock, fx, function()
			if accepted > 0 then
				b:handleStack(item, accepted, nil)
			end
		end)
		same(`takes a stack of {op.item}`, accepted, op.out)
	elseif kind == "pour" then
		local from, to, liquid = buildAt(op.sx, op.sy), buildAt(op.x, op.y), named(ContentType.liquid, op.liquid)
		local accepted = to:acceptLiquid(from, liquid)
		if accepted then
			to:handleLiquid(from, liquid, toFloat(op.amount))
		end
		same(`takes {op.liquid}`, accepted, op.out)
	elseif kind == "ask" then
		local b = buildAt(op.x, op.y)
		local config = b:config()
		if type(config) == "table" and getmetatable(config) == Point2 :: any then
			config = { config.x, config.y }
		else
			config = logged("", config, true)
		end
		same("says it lets, can, can, is, does, holds and is set to", {
			b:allowDeposit(),
			b:canPickup(),
			b:canUnload(),
			b:isCommandable(),
			b:shouldConsume(),
			b:explosionItemCap(),
			config,
		}, op.out)
	elseif kind == "campaign" then
		local sector = Planets.serpulo.sectors:get(op.sector)
		sector.info = SectorInfo.new()
		Vars.state.rules.sector = sector
	elseif kind == "coreDeltas" then
		same("the sector counted", Vars.state.rules.sector.info.coreDeltas, op.out)
	elseif kind == "overwrote" then
		local previous: any = Seq.new()
		for i = 1, #op.others, 2 do
			previous:add(buildAt(op.others[i], op.others[i + 1]))
		end
		buildAt(op.x, op.y):overwrote(previous)
	elseif kind == "taken" then
		buildAt(op.x, op.y):itemTaken(named(ContentType.item, op.item))
	elseif kind == "tap" then
		same("taps", buildAt(op.x, op.y):onConfigureBuildTapped(buildAt(op.ox, op.oy)), op.out)
	elseif kind == "steer" then
		if pilot == nil then
			pilot = Player.create()
			pilot:setTeam(Team.sharded)
		end
		local router = buildAt(op.x, op.y)
		local unit = router:unit()
		pilot:setUnit(unit)
		unit:aim(toFloat(op.tx), toFloat(op.ty))
		unit.isShooting = op.shoot
		same("is controlled, can be, and targets", {
			router:isControlled(),
			router:canControl(),
			router:shouldAutoTarget(),
		}, op.out)
	elseif kind == "steered" then
		local unit = buildAt(op.x, op.y):unit()
		same(
			"the router's unit",
			{
				toBits(unit.health),
				toBits(unit.ammo),
				unit.team.id,
				toBits(unit.x),
				toBits(unit.y),
				toBits(unit.aimX),
				toBits(unit.aimY),
			} :: { any },
			op.out
		)
	elseif kind == "letGo" then
		pilot:clearUnit()
	elseif kind == "placed" then
		buildAt(op.x, op.y):playerPlaced(nil)
	elseif kind == "command" then
		buildAt(op.x, op.y):onCommand(Vec2.new(toFloat(op.tx), toFloat(op.ty)))
	elseif kind == "receive" then
		-- The bolt is only asked where it is, and told it is gone.
		local data = MassDriver.DriverBulletData.new()
		for i, amount in op.items do
			data.items[i] = amount
		end
		local bolt: any = Vec2.new(0, 0)
		bolt.remove = function() end
		buildAt(op.x, op.y):handlePayload(bolt, data)
		same("leaves", table.move(data.items, 1, #op.items, 1, {}), op.out)
	elseif kind == "set" then
		buildAt(op.x, op.y):setPropContent(named(ContentType.item, op.item), op.amount)
	elseif kind == "terrain" then
		local tile, what = Vars.world:tile(op.x, op.y), block(op.name)
		if op.kind == "floor" then
			tile:setFloor(what)
		elseif op.kind == "overlay" then
			tile:setOverlay(what)
		else
			tile:setBlock(what)
		end
	elseif kind == "swaps" then
		local duct = block("duct")
		local none = duct.junctionReplacement
		duct.junctionReplacement = block("duct-junction")
		Vars.state.rules.revealedBlocks:add(block("duct-junction"))
		for i, case in op.cases do
			local plans = Seq.new()
			for _, plan in case[5] do
				plans:add(BuildPlan.new(plan[2], plan[3], plan[4], block(plan[1])))
			end
			local own = block(case[1])
			local swapped = own:getReplacement(BuildPlan.new(case[2], case[3], case[4], own), plans)
			same(`what case {i}, a {case[1]}, becomes`, swapped.name, case[6])
		end
		duct.junctionReplacement = none
	elseif kind == "pairs" then
		for i, name in op.names do
			local own, row = block(name), {}
			for j, other in op.names do
				row[j] = if own:canReplace(block(other)) then "1" else "0"
			end
			same(`what {name} replaces`, table.concat(row), op.rows[i])
			local made = {
				toBits(own.clipSize),
				toBits(own.lightRadius),
				own.fogRadius,
				own.emitLight,
				own:isAccessible(),
				own:outputsItems(),
			}
			same(`{name}'s clip size, light, fog, access and output`, made, op.made[i])
		end
	elseif kind == "links" then
		local index = 0
		for _, tile in Vars.world.tiles do
			if tile.build == nil or not tile:isCenter() or not ItemBridge.instanceOf(tile:block()) then
				continue
			end
			index += 1
			local bridge, row = tile:block(), {}
			for _, other in Vars.world.tiles do
				if other.build ~= nil and other:isCenter() then
					local digit = if bridge:linkValid(tile, other) then 1 else 0
					table.insert(row, digit + (if bridge:linkValid(tile, other, false) then 2 else 0))
				end
			end
			same(`the links of {bridge.name}`, { tile.x, tile.y, table.concat(row) }, op.rows[index])
		end
		same("bridges", index, #op.rows)
	elseif kind == "colors" then
		local out = {}
		for _, tile in Vars.world.tiles do
			if tile.build ~= nil and tile:isCenter() and distributiondraws.mine(tile:block()) then
				table.insert(out, tile:block():minimapColor(tile))
			end
		end
		same("the minimap's colors", out, op.out)
	elseif kind == "reach" then
		local bridge, out = block(op.block), {}
		for dx = -op.around, op.around do
			for dy = -op.around, op.around do
				local digit = if bridge:positionsValid(20, 21, 20 + dx, 21 + dy) then 1 else 0
				if op.base ~= nil and bridge:positionsValid(20, 21, 20 + dx, 21 + dy, op.base) then
					digit += 2
				end
				table.insert(out, digit)
			end
		end
		same(`how far {op.block} reaches`, table.concat(out), op.out)
	elseif kind == "path" then
		local own, points, plans, out = block(op.block), Seq.new(), Seq.new(), {}
		for i = 1, #op.points, 2 do
			points:add(Point2.new(op.points[i], op.points[i + 1]))
		end
		Vars.player = { team = Team.sharded } :: any
		local erekir = string.find(op.block, "^duct") ~= nil or string.find(op.block, "^reinforced") ~= nil
		Vars.state.rules.planet = if erekir then Planets.erekir else Planets.serpulo
		own:changePlacementPath(points, op.rot, false)
		for _, p in points do
			plans:add(BuildPlan.new(p.x, p.y, op.rot, own))
		end
		own:handlePlacementLine(plans)
		Vars.player = nil
		for _, plan in plans do
			local config: any = plan.config
			table.insert(out, {
				plan.x,
				plan.y,
				plan.block.name,
				if getmetatable(config) == Point2 then { config.x, config.y } else "none",
			})
		end
		same(`the path of {op.block}, turned {op.rot}`, out, op.out)
	elseif kind == "cores" then
		for i, name in op.names do
			local core, row = block(name), {}
			for _, tile in Vars.world.tiles do
				local digit = if core:canPlaceOn(tile, Team.get(op.team), 0) then 1 else 0
				table.insert(row, digit + (if tile.build ~= nil and core:canBreak(tile) then 2 else 0))
			end
			same(`where {name} goes`, table.concat(row), op.out[i])
		end
	elseif kind == "begin" or kind == "dropped" then
		if kind == "begin" then
			wake()
			look(clock, fx, function()
				Build.beginPlace(nil, block(op.block), Team.get(op.team), op.x, op.y, op.rot)
			end)
			settle()
		else
			buildAt(op.x, op.y):dropped()
		end
		local index = 0
		for _, b in everyBuilding() do
			index += 1
			local java = op.builds[index] or { 0, 0, "nothing", "" }
			same(`building {index}`, { b.tile.x, b.tile.y, b.block.name }, { java[1], java[2], java[3] })
			same(`{b.block.name} at {b.tile.x}, {b.tile.y}: bytes`, hexOf(b), java[4])
		end
		same("buildings", index, #op.builds)
	elseif kind == "ride" then
		local out = {}
		for i = 1, #op.offsets, 2 do
			local b = buildAt(op.x, op.y)
			local unit = named(ContentType.unit, op.unit):create(Team.sharded)
			unit:set(toFloat(toBits(b.x + toFloat(op.offsets[i]))), toFloat(toBits(b.y + toFloat(op.offsets[i + 1]))))
			b:unitOn(unit)
			b:unitOn(unit)
			table.insert(out, toBits(unit.vel.x))
			table.insert(out, toBits(unit.vel.y))
		end
		same("the units' speeds", out, op.out)
	elseif kind == "being" then
		local b = buildAt(op.x, op.y)
		local unit = b:unit()
		same("the router's unit", {
			unit.type.name,
			unit.team.id,
			unit == b:unit(),
			b:canControl(),
			b:isControlled(),
			unit.tile == b,
			b:shouldAutoTarget(),
		}, op.out)
	elseif kind == "unstack" then
		local removed = buildAt(op.x, op.y):removeStack(named(ContentType.item, op.item), op.amount)
		same(`gives a stack of {op.item}`, removed, op.out)
	elseif kind == "boost" then
		buildAt(op.x, op.y):applyBoost(toFloat(op.intensity), toFloat(op.duration))
	elseif kind == "team" then
		wake()
		buildAt(op.x, op.y):changeTeam(Team.get(op.team))
		settle()
	elseif kind == "hit" then
		wake()
		look(clock, fx, function()
			buildAt(op.x, op.y):damageTeam(if op.team < 0 then nil else Team.get(op.team), toFloat(op.amount))
		end)
		settle()
	elseif kind == "launch" then
		distributiondraws.launch(op, buildAt(op.x, op.y), toFloat, function(body: () -> ())
			look(clock, fx, body)
		end)
	elseif kind == "seen" then
		clock.seen = op.on
		for _, b in everyBuilding() do
			b.wasVisible = op.on
		end
	elseif kind == "counted" then
		local out = {}
		for _, item in op.items do
			table.insert(out, Vars.state.stats.coreItemCount:get(named(ContentType.item, item)))
		end
		same("counted", out, op.out)
	elseif kind == "own" then
		clock.own = op.on
	elseif kind == "online" then
		Vars.net.activeField, Vars.net.serverField = op.as ~= "local", op.as == "server"
	elseif kind == "fallen" then
		local core = buildAt(op.x, op.y)
		core.lastDamage = Team.get(op.team)
		wake()
		core:afterDestroyed()
		settle()
	elseif kind == "health" then
		buildAt(op.x, op.y).health = toFloat(op.health)
	elseif kind == "sectorDamage" then
		wake()
		SectorDamage.apply(toFloat(op.fraction))
		settle()
		local index = 0
		for _, b in everyBuilding() do
			index += 1
			local java = op.builds[index] or { 0, 0, "nothing", "" }
			same(`building {index}`, { b.tile.x, b.tile.y, b.block.name }, { java[1], java[2], java[3] })
			same(`{b.block.name} at {b.tile.x}, {b.tile.y}: bytes`, hexOf(b), java[4])
		end
		same("buildings", index, #op.builds)
		local plans = {}
		for _, plan in Vars.state.rules.defaultTeam:data().plans do
			table.insert(plans, { plan.x, plan.y, plan.rotation, plan.block.name })
		end
		same("plans", plans, op.plans)
	elseif kind == "overlay" then
		same(
			"overlay",
			{ Vars.world:tile(op.x, op.y):overlay().name, Vars.spawner:getSpawns().size },
			{ op.overlay, op.spawns }
		)
	elseif kind == "sense" then
		local out = {}
		for _, sensor in op.sensors do
			local bits = buffer.create(8)
			local value = buildAt(op.x, op.y):sense((LAccess :: any)[sensor])
			buffer.writef64(bits, 0, value)
			if value ~= value then
				-- Java writes every NaN as this one.
				table.insert(out, "7ff8000000000000")
				continue
			end
			table.insert(out, string.format("%08x%08x", buffer.readu32(bits, 4), buffer.readu32(bits, 0)))
		end
		same(`senses {table.concat(op.sensors, ", ")}`, out, op.out)
	elseif kind == "bolts" then
		local out = {}
		for _, b: any in Groups.bullet :: any do
			table.insert(out, {
				toBits(b.x),
				toBits(b.y),
				toBits(b.vel.x),
				toBits(b.vel.y),
				toBits(b:rotation()),
				toBits(b.lifetime),
				toBits(b.time),
				toBits(b.damage),
				b.team.id,
			})
		end
		same("bolts", out, op.out)
	elseif kind == "senseObject" then
		local out = {}
		for _, sensor in op.sensors do
			local read: any = buildAt(op.x, op.y):senseObject((LAccess :: any)[sensor])
			local isNamed = type(read) == "table" and type(read.name) == "string"
			table.insert(
				out,
				if read == Senseable.noSensed
					then "none"
					elseif read == nil then "null"
					elseif isNamed then read.name
					else tostring(read)
			)
		end
		same(`reads {table.concat(op.sensors, ", ")}`, out, op.out)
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
			look(clock, fx, function()
				Time.update()
				updateEntities()
			end)
			if i % op.every == 0 or i == op.n then
				local expected = op.samples[nextSample]
				nextSample += 1
				same("tick", clock.tick, expected.tick)
				local index = 0
				for _, b in everyBuilding() do
					index += 1
					local java = expected.builds[index]
					local at = `tick {clock.tick}, {b.block.name} at {b.tile.x}, {b.tile.y}`
					same(`{at}: order`, { b.tile.x, b.tile.y, b.block.name }, java and { java[1], java[2], java[3] })
					local fields = watch[b.block.name] or {}
					for f, name in fields do
						same(`{at}: {name}`, logged(name, fieldOf(b, name), INTS[name] == true), java[5][f])
					end
					same(`{at}: bytes`, hexOf(b), java[4])
				end
				same(`tick {clock.tick}: buildings`, index, #expected.builds)
			end
		end
	elseif kind == "random" then
		same(`tick {clock.tick}: the random numbers' state`, hexLong(Mathf.rand:getState(0)), op.state)
	elseif kind == "draws" then
		distributiondraws.run(op)
	elseif kind == "plans" then
		distributiondraws.plans(op, configValue)
	elseif kind == "readOld" then
		local index = 0
		for _, b in everyBuilding() do
			for revision = 0, b:version() - 1 do
				index += 1
				local other = b.block:newBuilding():create(b.block, b.team)
				other.tile = b.tile
				local input = DataInputStream.new(ByteArrayInputStream.new(longhex.hexToBytes(hexOf(b) .. OLD_PADDING)))
				local ok = pcall(other.readAll, other, Reads.new(input), revision)
				same(
					`{b.block.name} read as revision {revision}`,
					{ b.tile.x, b.tile.y, revision, if ok then hexOf(other) else "fails" } :: { any },
					op.out[index]
				)
			end
		end
		same("older buildings", index, #op.out)
	elseif kind == "reread" then
		local index = 0
		for _, b in everyBuilding() do
			index += 1
			local other = b.block:newBuilding():create(b.block, b.team)
			other.tile = b.tile
			local input = DataInputStream.new(ByteArrayInputStream.new(longhex.hexToBytes(hexOf(b))))
			other:readAll(Reads.new(input), b:version())
			local expected = op.out[index] or { 0, "nothing" }
			same(`{b.block.name}'s version`, b:version(), expected[1])
			same(`{b.block.name} at {b.tile.x}, {b.tile.y} read again`, hexOf(other), expected[2])
		end
		same("buildings read again", index, #op.out)
	else
		error(`unknown operation {kind}`, 0)
	end
	if op.fx ~= nil then
		for i, effect in fx do
			same(`effect {i}`, effect, op.fx[i])
		end
		same("effects", #fx, #op.fx)
	end
end

-- Runs a scenario from the log, and errors at the first thing that differs from Java's.
local function play(scenario: Scenario)
	logic:reset()
	Groups.clear()
	-- An earlier spec's entities may still wait to be pooled, and one from the pool drew its random timers there.
	Groups.updatePooling()
	Pools.get(Puddle, Puddle.new):clear()
	Pools.get(Fire, Fire.new):clear()
	Time.setInternalTime(0)
	Time.time = 0
	Time.delta = 1
	Mathf.rand:setSeed(20261223)
	EntityGroup.checkNextId(scenario.id - 1)
	local tiles = Vars.world:resize(scenario.w, scenario.h)
	Vars.world:beginMapLoad()
	tiles:fill()
	for i = 0, scenario.w * scenario.h - 1 do
		tiles:geti(i):setFloor(Blocks.stone)
	end
	Vars.world:endMapLoad()
	Vars.state:set(GameState.State.playing)
	for _, name in { "bridge-conveyor", "phase-conveyor", "bridge-conduit", "phase-conduit" } do
		block(name).lastBuild = nil
	end

	local watch, clock = {}, { tick = 0, seen = false, own = false }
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
end

-- Runs the scenario, and leaves the port's globals as it found them, for the next spec.
function replay.run(scenario: Scenario)
	local world, headless, state = Vars.world, Vars.headless, Vars.state
	local wasIndexer, wasSpawner = Vars.indexer, Vars.spawner
	-- Java's static, which a placed node raises.
	local maxRange = PowerNode.maxRange
	Vars.headless = true
	launch()
	Vars.indexer, Vars.spawner = indexer, spawner
	pilot = nil
	listeners.add(listening)
	local ok, err = pcall(play, scenario)
	Groups.clear()
	listeners.remove(listening)
	Vars.world, Vars.headless, Vars.state = world, headless, state
	Vars.indexer, Vars.spawner = wasIndexer, wasSpawner
	Vars.net.activeField, Vars.net.serverField = false, false
	PowerNode.maxRange = maxRange
	if not ok then
		error(err, 0)
	end
end

-- A spec of a log's scenarios, a test each. waits names the ones that stop at a piece another lane still ports, with the
-- error they must end with until then. Java's answer is already recorded, so once the piece lands the test fails, to say
-- that the entry can go.
function replay.spec(file: string, waits: { [string]: string }?): { [string]: () -> () }
	local tests: { [string]: () -> () } = {}
	local data: any = json.decode(fs.readFile(`data/upstream/vectors/{file}.json`), { null = "null" } :: any)
	for _, scenario in data.scenarios do
		local waitsFor = if waits then waits[scenario.name] else nil
		tests[`{scenario.name}, as Java runs it`] = function()
			if waitsFor == nil then
				replay.run(scenario)
				return
			end
			check.errors(function()
				replay.run(scenario)
			end, waitsFor)
		end
	end
	return tests
end

return replay
