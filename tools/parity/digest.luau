--!strict
-- Rodustry: original file (GPL-3.0).
-- What a digest holds, read from the port: the Luau half of ParityRun.java's digest region, metric by metric and
-- record by record in the same form. Pure.
--
-- A value has the form json() gives it in ParityRun: content, a team and an enum constant by name (a bullet type by
-- id), a building as "block@x,y", a tile as "x,y", a unit by its type's name, a point or a position as its two
-- numbers, any collection or Java array as a list, null as digest.NULL, and any other object as {class = ...}, which
-- only says there is one.
local EntityGroup = require("../../src/core/entities/EntityGroup")
local EntityProcess = require("../../src/core/entities/EntityProcess")
local Idle = require("../../src/core/entities/Idle")
local ItemStack = require("../../src/core/type/ItemStack")
local JavaArray = require("../../src/core/java/JavaArray")
local LAccess: any = require("../../src/core/logic/LAccess")
local Long = require("../../src/core/java/Long")
local Mathf = require("../../src/core/arc/math/Mathf")
local Num = require("../../src/core/java/Num")
local Point2 = require("../../src/core/arc/math/geom/Point2")
local Senseable = require("../../src/core/logic/Senseable")
local Team = require("../../src/core/game/Team")
local Tile = require("../../src/core/world/Tile")
local Time = require("../../src/core/arc/util/Time")
local Vars = require("../../src/core/Vars")
local ContentType = require("../../src/core/ctype/ContentType")

local digest = {}

-- Java's null, in a digest: tools/json decodes null to it, so a list keeps its length.
digest.NULL = table.freeze(setmetatable({}, {
	__tostring = function()
		return "null"
	end,
}))
local NULL = digest.NULL

export type Probes = { [string]: { string } }

local function at(tile: any): string
	return `{tile.x},{tile.y}`
end

local plain: (v: any) -> any

local function list(values: { any }, size: number): { any }
	local out = table.create(size)
	for i = 1, size do
		out[i] = plain(values[i])
	end
	return out
end

local function hasMethod(v: any, name: string): boolean
	return type(v[name]) == "function"
end

function plain(v: any): any
	if v == nil then
		return NULL
	elseif type(v) == "number" then
		-- Not numbers in JSON.
		if v ~= v then
			return "NaN"
		elseif v == math.huge then
			return "Infinity"
		elseif v == -math.huge then
			return "-Infinity"
		end
		return v
	elseif type(v) == "buffer" then
		-- A byte[]: Java's bytes are signed.
		local bytes = {}
		for i = 0, buffer.len(v) - 1 do
			table.insert(bytes, buffer.readi8(v, i))
		end
		return bytes
	elseif type(v) ~= "table" then
		return v
	end
	local class = getmetatable(v)
	-- One tagged with its type is an array still (JavaArray).
	if class == nil or JavaArray.kind(v) ~= nil then
		if table.isfrozen(v) and type(v.name) == "string" and type(v.ordinal) == "number" then
			return v.name
		end
		-- A Java array: its nulls are holes, and compare takes a missing element for null.
		local size = 0
		for key in v do
			if type(key) ~= "number" then
				return { class = "table" }
			end
			size = math.max(size, key)
		end
		return list(v, size)
	elseif class == Team then
		return v.name
	elseif class == Tile then
		return at(v)
	elseif class == Point2 then
		return { v.x, v.y }
	elseif class == ItemStack then
		return { plain(v.item), v.amount }
	elseif hasMethod(v, "getContentType") then
		return if v:getContentType() == ContentType.bullet then v.id else v.name
	elseif v.block ~= nil and v.tile ~= nil and v.proximity ~= nil then
		return `{v.block.name}@{at(v.tile)}`
	elseif v.type ~= nil and hasMethod(v, "isPlayer") then
		return v.type.name
	elseif type(v.orderedItems) == "function" then
		-- An OrderedSet, whose items are a Seq of its own.
		return plain(v:orderedItems())
	elseif type(v.items) == "table" and type(v.size) == "number" then
		return list(v.items, v.size)
	elseif hasMethod(v, "getX") and hasMethod(v, "getY") then
		return { plain(v:getX()), plain(v:getY()) }
	end
	return { class = "table" }
end
digest.plain = plain

-- The AI classes a unit can be driven by, by class. One that isn't ported yet can't be driving a unit.
local aiNames: { [any]: string }? = nil
digest.AI_TYPES = {
	"AssemblerAI",
	"BoostAI",
	"BuilderAI",
	"CargoAI",
	"CommandAI",
	"DefenderAI",
	"FlyingAI",
	"FlyingFollowAI",
	"GroundAI",
	"HugAI",
	"LogicAI",
	"MinerAI",
	"MissileAI",
	"NoAI",
	"PrebuildAI",
	"RepairAI",
	"SuicideAI",
}

local function aiName(controller: any): string
	local known: { [any]: string } = aiNames or {}
	if aiNames == nil then
		for _, name in digest.AI_TYPES do
			local ok, class = pcall(require :: any, `../../src/core/ai/types/{name}`)
			if ok then
				known[class] = name
			end
		end
		known[require("../../src/core/entities/Player") :: any] = "Player"
		aiNames = known
	end
	return known[getmetatable(controller)] or error("a unit with a controller tools/parity/digest.luau can't name", 0)
end

-- The class that drives a unit, and the one a command gave it: "CommandAI/MinerAI".
local function ai(unit: any): string
	local controller = unit.controller
	local name = aiName(controller)
	if name == "CommandAI" and controller.commandController ~= nil then
		name ..= "/" .. aiName(controller.commandController)
	end
	return name
end

-- One part of a probe's path on `value`: "name" a field, "name()" a method. The port's own names for the two where a
-- Luau table can't hold both (CLAUDE.md, rule 3) are tried too.
local function step(value: any, part: string): any
	local name = string.match(part, "^(.+)%(%)$")
	if name == "controller" then
		-- A unit's getter is its field (UnitComp).
		return value.controller
	elseif name then
		local capital = string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
		for _, candidate in { name, "get" .. capital, "is" .. capital } do
			if type(value[candidate]) == "function" then
				return value[candidate](value)
			end
		end
		-- an entity's getter reads a field that holds it here (docs/ENTITY_COMPONENTS.md)
		if value[name] ~= nil and type(value[name]) ~= "function" then
			return value[name]
		end
		error(`no method {name}() in the port`, 0)
	end
	if part == "unit" and type(value.ownUnit) == "function" then
		-- A turret makes its unit when somebody asks for it (Turret).
		return value:ownUnit()
	end
	-- Its own Field name first: a part of the class under it can have the plain one (a turret's rotation is
	-- rotationField, and every building has a rotation).
	local field = value[part .. "Field"]
	if field == nil then
		field = value[part]
	end
	if part == "unit" and type(value.ownUnit) == "function" then
		-- A turret's is made when it is first asked for, which leaves no trace in the world (TurretBuild.ownUnit).
		return value:ownUnit()
	end
	-- A method alone means the field that shares its name is nil.
	return if type(field) == "function" then nil else field
end

-- All that a processor's sensor reads of it, by name, but for its id. What it can't sense, or none of, is left out.
local function senses(target: any): { [string]: any }
	local out = {}
	for _, what in LAccess.senseable do
		if what == LAccess.id then
			continue
		end
		local object = target:senseObject(what)
		if object == Senseable.noSensed then
			local number = target:sense(what)
			if number == number then
				out[what.name] = plain(number)
			end
		elseif object ~= nil then
			out[what.name] = plain(object)
		end
	end
	local function ask(content: any)
		local number = target:senseContent(content)
		if number ~= 0 and number == number then
			out[content.name] = plain(number)
		end
	end
	for _, item in Vars.content:items() do
		ask(item)
	end
	for _, liquid in Vars.content:liquids() do
		ask(liquid)
	end
	-- Of the blocks and the units only what it holds: there are hundreds.
	local held = target:senseObject(LAccess.payloadType)
	if held ~= nil and held ~= Senseable.noSensed then
		ask(held)
	end
	return out
end

-- How many bytes a building begins with, in a buffer of their own.
local BASE = 9

-- What a building or a unit writes to a save: its floats as they are, and the bytes of all that is between them in hexadecimal.
local function saved(target: any): { any }
	local out: { any }, bytes: { string } = {}, {}
	local function flush()
		if #bytes > 0 then
			table.insert(out, table.concat(bytes))
			table.clear(bytes)
		end
	end
	local function bits(value: number, count: number)
		for i = count - 1, 0, -1 do
			table.insert(bytes, string.format("%02x", bit32.extract(bit32.band(value, 0xFFFFFFFF), i * 8, 8)))
		end
	end
	local output = {}
	function output.write(_: any, b: number | buffer, offset: number?, length: number?)
		if type(b) == "number" then
			bits(b, 1)
			return
		end
		local from, count = offset or 0, length or buffer.len(b)
		if count == BASE and buffer.len(b) == BASE then
			-- A building's health and what follows it, at once (BuildingComp.writeBase). It may be a payload, and so anywhere.
			local health = buffer.create(4)
			buffer.writeu32(health, 0, bit32.byteswap(buffer.readu32(b, from)))
			flush()
			table.insert(out, plain(buffer.readf32(health, 0)))
			from += 4
			count -= 4
		end
		for i = from, from + count - 1 do
			bits(buffer.readu8(b, i), 1)
		end
	end
	function output.writeByte(_: any, v: number)
		bits(v, 1)
	end
	function output.writeBoolean(_: any, v: boolean)
		bits(if v then 1 else 0, 1)
	end
	function output.writeShort(_: any, v: number)
		bits(v, 2)
	end
	function output.writeChar(_: any, v: number)
		bits(v, 2)
	end
	function output.writeInt(_: any, v: number)
		bits(v, 4)
	end
	function output.writeLong(_: any, hi: number, lo: number)
		bits(hi, 4)
		bits(lo, 4)
	end
	function output.writeFloat(_: any, v: number)
		flush()
		table.insert(out, plain(v))
	end
	output.writeDouble = output.writeFloat
	function output.writeUTF(_: any, text: string)
		bits(#text, 2)
		for i = 1, #text do
			bits(string.byte(text, i), 1)
		end
	end
	local writes = require("../../src/core/arc/util/io/Writes").new(output)
	if target.writeAll ~= nil then
		target:writeAll(writes)
	else
		target:write(writes)
	end
	flush()
	return out
end

local function probe(record: { [string]: any }, probes: Probes, key: string, target: any)
	for _, path in probes[key] or {} do
		if path == "senses" then
			record[path] = senses(target)
			continue
		elseif path == "saved" then
			record[path] = saved(target)
			continue
		end
		local value = target
		for _, part in string.split(path, ".") do
			if value == nil then
				break
			end
			local ok, result = pcall(step, value, part)
			if not ok then
				error(`probe {path} of {key}: {result}`, 0)
			end
			value = result
		end
		record[path] = plain(value)
	end
end

local function items(build: any): { [string]: number }
	local out = {}
	build.items:each(function(item: any, amount: number)
		if amount ~= 0 then
			out[item.name] = amount
		end
	end)
	return out
end

-- The entity groups, which the entities lane ports (docs/ENTITY_COMPONENTS.md).
local function groups(): any
	local ok, Groups = pcall(function()
		return (require :: any)("../../src/core/gen/Groups")
	end)
	if not ok then
		error("the entity groups are not ported yet", 0)
	end
	return Groups
end

local function each(group: any, visit: (any) -> ())
	for i = 0, group:size() - 1 do
		visit(group:index(i))
	end
end

-- Every entity that fits, in the order of the group of all of them, as `record` makes it.
local function entities(fits: (any) -> boolean, record: (any) -> { [string]: any }): { any }
	local out = {}
	each(groups().all, function(e)
		if fits(e) then
			table.insert(out, record(e))
		end
	end)
	return out
end

-- Each game over of the scenario: the winning team and the update it came in. The harness fills it.
digest.overs = {} :: { string }
-- Who joined, which the player fills too.
digest.players = {} :: { any }

-- The calls so far that threw, by name. The harness fills it too.
digest.refused = {} :: { string }

local function counts(map: any, of: any?): { [string]: number }
	local out = {}
	for _, content in of or Vars.content:blocks() do
		if map:get(content) ~= 0 then
			out[content.name] = map:get(content)
		end
	end
	return out
end

type Metric = (probes: Probes) -> any

-- ParityRun.METRICS, name for name.
digest.METRICS = {
	wave = function()
		return Vars.state.wave
	end,
	lastId = function()
		return EntityGroup.lastId
	end,
	refused = function()
		return table.clone(digest.refused)
	end,
	wavetime = function()
		return Vars.state.wavetime
	end,
	enemies = function()
		return Vars.state.enemies
	end,
	updateId = function()
		return Vars.state.updateId
	end,
	gameOver = function()
		return Vars.state.gameOver
	end,
	time = function()
		return Time.time
	end,
	units = function()
		return groups().unit:size()
	end,
	buildings = function()
		return groups().build:size()
	end,
	bullets = function()
		return groups().bullet:size()
	end,
	rand = function()
		return `{Long.toHex(Mathf.rand:getState(0))},{Long.toHex(Mathf.rand:getState(1))}`
	end,
	cores = function()
		local out = {}
		for _, data in Vars.state.teams:getActive() do
			if data:hasCore() then
				out[data.team.name] = items(data:core())
			end
		end
		return out
	end,
	bases = function()
		local out: { [string]: any } = {}
		for _, tile in Vars.world.tiles do
			local build = tile.build
			if build == nil or build.tile ~= tile then
				continue
			end
			local base = out[build.team.name]
			if base == nil then
				base = { buildings = 0, health = 0, efficiency = 0, power = 0, items = {}, liquids = {} }
				out[build.team.name] = base
			end
			base.buildings += 1
			base.health += build.health
			base.efficiency += build.efficiency
			if build.power ~= nil then
				base.power += build.power.status
			end
			if build.items ~= nil then
				for name, amount in items(build) do
					base.items[name] = (base.items[name] or 0) + amount
				end
			end
			if build.liquids ~= nil then
				for _, liquid in Vars.content:liquids() do
					local amount = build.liquids:get(liquid)
					if amount ~= 0 then
						base.liquids[liquid.name] = (base.liquids[liquid.name] or 0) + amount
					end
				end
			end
		end
		return out
	end,
	objectives = function()
		local completed, flags = {}, {}
		for _, objective in Vars.state.rules.objectives do
			table.insert(completed, objective:isCompleted())
		end
		for _, flag in Vars.state.rules.objectiveFlags do
			table.insert(flags, flag)
		end
		table.sort(flags)
		return { completed = completed, flags = flags }
	end,
	builds = function(probes)
		local builds = {}
		-- From the tiles, row by row: Groups.build leaves out the blocks that don't update (a wall, a sorter).
		for _, tile in Vars.world.tiles do
			if tile.build ~= nil and tile.build.tile == tile then
				table.insert(builds, tile.build)
			end
		end
		local out = {}
		for _, build in builds do
			-- one that rests holds what it had when it began to
			Idle.settled(build)
			local r: { [string]: any } = {
				at = at(build.tile),
				block = build.block.name,
				team = build.team.name,
				rotation = build.rotation,
				health = plain(build.health),
				efficiency = plain(build.efficiency),
			}
			if build.items ~= nil then
				r.items = items(build)
			end
			if build.liquids ~= nil then
				local liquids = {}
				for _, liquid in Vars.content:liquids() do
					if build.liquids:get(liquid) ~= 0 then
						liquids[liquid.name] = plain(build.liquids:get(liquid))
					end
				end
				r.liquids = liquids
			end
			if build.power ~= nil then
				r.power = plain(build.power.status)
			end
			probe(r, probes, build.block.name, build)
			table.insert(out, r)
		end
		return out
	end,
	unitList = function(probes)
		local out = {}
		each(groups().unit, function(unit)
			local r: { [string]: any } = {
				type = unit.type.name,
				team = unit.team.name,
				x = plain(unit.x),
				y = plain(unit.y),
				rotation = plain(unit.rotation),
				health = plain(unit.health),
				shield = plain(unit.shield),
				elevation = plain(unit.elevation),
				ai = ai(unit),
			}
			if unit.stack.amount > 0 then
				r.stack = { [unit.stack.item.name] = unit.stack.amount }
			end
			probe(r, probes, unit.type.name, unit)
			table.insert(out, r)
		end)
		return out
	end,
	bulletList = function(probes)
		local out = {}
		each(groups().bullet, function(bullet)
			local r: { [string]: any } = {
				type = bullet.type.id,
				team = bullet.team.name,
				x = plain(bullet.x),
				y = plain(bullet.y),
				rotation = plain(step(bullet, "rotation()")),
				time = plain(bullet.time),
				damage = plain(bullet.damage),
			}
			probe(r, probes, "bullet", bullet)
			table.insert(out, r)
		end)
		return out
	end,
	statuses = function()
		local out = {}
		each(groups().unit, function(unit)
			local effects = {}
			for i = 0, unit.statuses.size - 1 do
				local entry = unit.statuses:get(i)
				table.insert(effects, { entry.effect.name, plain(entry.time) })
			end
			table.insert(out, effects)
		end)
		return out
	end,
	players = function()
		local out = {}
		for _, player in digest.players do
			local r: any = { x = plain(player.x), y = plain(player.y), dead = player:dead() }
			local unit = player.unit
			if unit ~= nil then
				r.unit = unit.type.name
				r.rotation = plain(unit.rotation)
				r.shooting = unit.isShooting
				r.docked = if unit.dockedType == nil then plain(nil) else unit.dockedType.name
				r.core = unit.spawnedByCore
				if EntityProcess.is(unit, "BlockUnitComp") then
					r.turret = at(unit.tile.tile)
				end
			end
			table.insert(out, r)
		end
		return out
	end,
	fires = function(probes)
		local Fire = (require :: any)("../../src/core/entities/Fire")
		return entities(function(e)
			return getmetatable(e) == Fire
		end, function(fire)
			local r = { at = at(fire.tile), time = plain(fire.time), lifetime = plain(fire.lifetime) }
			probe(r, probes, "fire", fire)
			return r
		end)
	end,
	puddles = function(probes)
		local Puddle = (require :: any)("../../src/core/entities/Puddle")
		return entities(function(e)
			return getmetatable(e) == Puddle
		end, function(puddle)
			local r = { at = at(puddle.tile), liquid = puddle.liquid.name, amount = plain(puddle.amount) }
			probe(r, probes, "puddle", puddle)
			return r
		end)
	end,
	weather = function()
		local out = {}
		each(groups().weather, function(w)
			table.insert(out, {
				weather = w.weather.name,
				intensity = plain(w.intensity),
				opacity = plain(w.opacity),
				life = plain(w.life),
				effectTimer = plain(w.effectTimer),
				windX = plain(w.windVector.x),
				windY = plain(w.windVector.y),
			})
		end)
		return out
	end,
	game = function()
		local state = Vars.state
		local cooldowns = {}
		for _, entry in state.rules.weather do
			table.insert(cooldowns, plain(entry.cooldown))
		end
		return {
			over = table.clone(digest.overs),
			tick = state.tick,
			waves = state.rules.waves,
			attackMode = state.rules.attackMode,
			enemyUnitsDestroyed = state.stats.enemyUnitsDestroyed,
			buildingsBuilt = state.stats.buildingsBuilt,
			buildingsDeconstructed = state.stats.buildingsDeconstructed,
			buildingsDestroyed = state.stats.buildingsDestroyed,
			unitsCreated = state.stats.unitsCreated,
			placedBlockCount = counts(state.stats.placedBlockCount),
			destroyedBlockCount = counts(state.stats.destroyedBlockCount),
			weatherCooldowns = cooldowns,
		}
	end,
	journey = function()
		local state, world, now = Vars.state, Vars.world, Vars.state.rules.sector
		local hash = 0
		for _, tile in world.tiles :: any do
			for _, id in { tile:floorID(), tile:overlayID(), tile:blockID() } do
				hash = Num.int32(hash * 31 + id)
			end
		end
		local objectives, flags, unlocked = {}, {}, {}
		for _, o in state.rules.objectives.all do
			table.insert(
				objectives,
				o:typeName() .. (if o:isCompleted() then " done" elseif o:qualified() then " now" else "")
			)
		end
		for _, flag in state.rules.objectiveFlags do
			table.insert(flags, flag)
		end
		table.sort(flags)
		for _, kind in ContentType.all do
			for _, content in Vars.content:getBy(kind) do
				if content.isUnlocked ~= nil and content:isUnlocked() then
					table.insert(unlocked, `{kind.name} {content.name}`)
				end
			end
		end
		local sectors = {}
		for _, s in now.planet.sectors do
			if s.save == nil then
				continue
			end
			local info = s.info
			local stored, made = {}, {}
			info.items:each(function(item: any, amount: number)
				if amount ~= 0 then
					stored[item.name] = amount
				end
			end)
			info.production:each(function(item: any, stat: any)
				if stat.mean ~= 0 then
					made[item.name] = stat.mean
				end
			end)
			sectors[tostring(s.id)] = {
				base = s:hasBase(),
				captured = s:isCaptured(),
				wasCaptured = info.wasCaptured,
				core = if info.hasCore then info.bestCoreType.name else nil,
				attack = info.attack,
				waves = info.waves,
				wave = info.wave,
				winWave = info.winWave,
				waveSpacing = info.waveSpacing,
				spawns = info.hasSpawns,
				attempts = info.attempts,
				origin = if info.origin == nil then nil else info.origin.id,
				destination = if info.destination == nil then nil else info.destination.id,
				spawn = `{Point2.x(info.spawnPosition)},{Point2.y(info.spawnPosition)}`,
				preset = info.lastPresetName,
				size = { info.lastWidth, info.lastHeight },
				minutes = info.minutesCaptured,
				capacity = info.storageCapacity,
				items = stored,
				production = made,
				saveWave = s.save:getWave(),
			}
		end
		return {
			sector = now.id,
			mapSize = { world:width(), world:height() },
			tiles = string.format("%x", hash % 4294967296),
			objectives = objectives,
			flags = flags,
			unlocked = unlocked,
			sectors = sectors,
		}
	end,
	trade = function()
		local sectors = {}
		for _, s in Vars.state:getPlanet().sectors do
			if s.save == nil then
				continue
			end
			local info = s.info
			local function means(stats: any): { [string]: number }
				local out = {}
				stats:each(function(item: any, stat: any)
					if stat.mean ~= 0 then
						out[item.name] = stat.mean
					end
				end)
				return out
			end
			local rates: { [string]: number } = {}
			if info.importRateCache ~= nil then
				for _, item in Vars.content:items() do
					local rate = info.importRateCache[item.id + 1]
					if rate ~= 0 then
						rates[item.name] = rate
					end
				end
			end
			sectors[tostring(s.id)] = {
				destination = if info.destination == nil then nil else info.destination.id,
				exports = means(info.export),
				imports = means(info.imports),
				rates = rates,
			}
		end
		return sectors
	end,
	campaign = function()
		local state = Vars.state
		local rules, info = state.rules, state.rules.sector.info
		local stats = state:getPlanet():getStats()
		local enemy = rules.teams:get(rules.waveTeam)
		local floors: { [string]: number } = {}
		for _, tile in Vars.world.tiles :: any do
			local name = tile:floor().name
			floors[name] = (floors[name] or 0) + 1
		end
		return {
			captured = info.wasCaptured,
			infoWinWave = info.winWave,
			seconds = Vars.universe:seconds(),
			enemyUnitsDestroyed = counts(stats.enemyUnitsDestroyed, Vars.content:units()),
			unitsDestroyed = counts(stats.unitsDestroyed, Vars.content:units()),
			unitsProduced = counts(stats.unitsProduced, Vars.content:units()),
			enemyBuildingsDestroyed = counts(stats.enemyBuildingsDestroyed),
			buildingsDestroyed = counts(stats.buildingsDestroyed),
			buildingsBuilt = counts(stats.buildingsBuilt),
			buildingsDeconstructed = counts(stats.buildingsDeconstructed),
			sectorsLost = stats.sectorsLost,
			sectorsCaptured = stats.sectorsCaptured,
			wavesLasted = stats.wavesLasted,
			winWave = rules.winWave,
			coreIncinerates = rules.coreIncinerates,
			canGameOver = rules.canGameOver,
			infiniteResources = rules.infiniteResources,
			allowEditRules = rules.allowEditRules,
			allowEditWorldProcessors = rules.allowEditWorldProcessors,
			worldProcessorPlayerLink = rules.worldProcessorPlayerLink,
			disableWorldProcessors = rules.disableWorldProcessors,
			fog = rules.fog,
			lighting = rules.lighting,
			ambientLight = rules.ambientLight.a,
			objectiveTimerMultiplier = rules.objectiveTimerMultiplier,
			enemy = {
				enemy.infiniteResources,
				enemy.fillItems,
				enemy.rtsAi,
				enemy.rtsMaxSquad,
				enemy.buildSpeedMultiplier,
				enemy.unitFactoryActivationDelay,
				enemy.blockHealthMultiplier,
				enemy.unitHealthMultiplier,
				enemy.unitCostMultiplier,
				enemy.unitBuildSpeedMultiplier,
			} :: { any },
			floors = floors,
		}
	end,
	plans = function()
		local teams = {}
		for _, team in Team.all do
			local data = Vars.state.teams:getOrNull(team)
			if data ~= nil and not data.plans:isEmpty() then
				local out = {}
				for _, plan in data.plans do
					table.insert(out, `{plan.block.name} {plan.x},{plan.y} {plan.rotation}`)
				end
				teams[team.name] = out
			end
		end
		return teams
	end,
	blocks = function()
		local out = {}
		for _, tile in Vars.world.tiles do
			if tile.build == nil and tile:block().name ~= "air" then
				out[at(tile)] = tile:block().name
			end
		end
		return out
	end,
} :: { [string]: Metric }

return digest
