--!strict
-- Rodustry: original file (GPL-3.0).
-- Building (src/core/entities/Building.luau): tile attach through create/init, add/remove, the save IO against
-- hand-computed bytes, and the method-merge spot-check (each merged method names its winning comp). Team.get in
-- readBase is the content filter saves use: a saved team id resolves through the ported Team.

local assert = require("../../assert")
local keep = require("../../keep")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Items = require("../../../src/core/content/Items")
local Liquids = require("../../../src/core/content/Liquids")
local Pal = require("../../../src/core/graphics/Pal")
local PowerModule = require("../../../src/core/world/modules/PowerModule")
local Reads = require("../../../src/core/arc/util/io/Reads")
local Team = require("../../../src/core/game/Team")
local Tiles = require("../../../src/core/world/Tiles")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local Writes = require("../../../src/core/arc/util/io/Writes")
local Building = require("../../../src/core/entities/Building")
local BuildingComp = require("../../../src/core/entities/comp/BuildingComp")
local EntityComp = require("../../../src/core/entities/comp/EntityComp")
local Groups = require("../../../src/core/gen/Groups")
local HealthComp = require("../../../src/core/entities/comp/HealthComp")
local PosComp = require("../../../src/core/entities/comp/PosComp")
local TeamComp = require("../../../src/core/entities/comp/TeamComp")

-- A block with no modules, sounds or map limits: create and init run without the unported systems.
local function block(): any
	return {
		health = 100,
		timers = 0,
		hasItems = false,
		hasLiquids = false,
		hasPower = false,
		ambientSound = nil,
		privileged = false,
		supportsEnv = function(_self: any, _env: number)
			return true
		end,
	}
end

local function tile(b: any): any
	return {
		x = 3,
		y = 5,
		build = nil,
		block = function()
			return b
		end,
		drawx = function()
			return 28
		end,
		drawy = function()
			return 44
		end,
		isEditorTile = function()
			return false
		end,
	}
end

local function hex(buf: buffer): string
	local parts = {}
	for i = 0, buffer.len(buf) - 1 do
		table.insert(parts, string.format("%02X", buffer.readu8(buf, i)))
	end
	return table.concat(parts, " ")
end

local function writeBytes(entity: any): buffer
	local out = ByteArrayOutputStream.new()
	Building.writeBase(entity, Writes.new(DataOutputStream.new(out)))
	return out:toByteArray()
end

local function readBytes(entity: any, buf: buffer, revision: number?)
	local input = DataInputStream.new(ByteArrayInputStream.new(buf))
	if revision ~= nil then
		Building.readAll(entity, Reads.new(input), revision)
	else
		Building.readBase(entity, Reads.new(input))
	end
end

local function byteBuffer(...: number): buffer
	local bytes = { ... }
	local buf = buffer.create(#bytes)
	for i, b in bytes do
		buffer.writeu8(buf, i - 1, b)
	end
	return buf
end

return keep({}, {
	["new holds every mixin's defaults"] = function()
		local entity = Building.new()
		assert.truthy(not entity.added)
		assert.equal(entity.x, 0)
		assert.equal(entity.y, 0)
		assert.truthy(entity.team == Team.derelict)
		assert.equal(entity.health, 0)
		assert.equal(entity.hitTime, 0)
		assert.equal(entity.maxHealth, 1)
		assert.truthy(not entity.dead)
		assert.truthy(entity.enabled)
		assert.equal(entity.rotation, 0)
		assert.equal(entity.timeScale, 1)
		assert.equal(entity.efficiency, 0)
		assert.equal(entity.lastHealTime, -1200)
		assert.equal(entity.healSuppressionTime, -1)
		assert.equal(entity.lastDamageTime, -300)
		assert.equal(entity.visibleFlagsHi, 0)
		assert.equal(entity.visibleFlagsLo, 0)
		assert.truthy(not entity.initialized)
		assert.truthy(entity.suppressColor == Pal.sapBullet)
		assert.equal(entity.proximity.size, 0)
		assert.truthy(entity.proximity ~= Building.new().proximity)
		assert.equal(#entity.timerField:getTimes(), 6)
	end,

	["create sets the block, team, health and timer"] = function()
		local b = block()
		local entity = Building.create(Building.new(), b, Team.sharded)
		assert.truthy(entity.block == b)
		assert.truthy(entity.team == Team.sharded)
		assert.equal(entity.health, 100)
		assert.equal(entity.maxHealth, 100)
		assert.equal(#entity.timerField:getTimes(), 0)
		assert.truthy(entity.initialized)
		assert.truthy(not entity.added)
	end,

	["create makes the item and liquid modules, which write and read with the base"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local b = block()
		b.hasItems = true
		b.hasLiquids = true
		local wrote = Building.create(Building.new(), b, Team.sharded)
		assert.truthy(wrote.items ~= nil)
		assert.truthy(wrote.liquids ~= nil)
		assert.equal(Building.moduleBitmask(wrote), 13, "items, liquids and the old consume bit")

		wrote.items:add(Items.copper, 10)
		wrote.liquids:add(Liquids.water, 2.5)
		local bytes = writeBytes(wrote)
		assert.equal(hex(bytes), "42 C8 00 00 80 01 03 01 0D 00 01 00 00 00 00 00 0A 00 01 00 00 40 20 00 00 00 00")

		local entity = Building.create(Building.new(), b, Team.sharded)
		readBytes(entity, bytes)
		assert.equal(entity.items:get(Items.copper), 10)
		assert.equal(entity.liquids:get(Liquids.water), 2.5)
		assert.equal(entity.liquids:current(), Liquids.water)

		-- A building without the modules reads the same bytes into throwaway ones, as upstream's does.
		local bare = Building.new()
		bare.block = b
		readBytes(bare, bytes)
		assert.equal(bare.items, nil)
		assert.equal(bare.liquids, nil)
		assert.equal(bare.health, 100)
	end,

	["init attaches the tile and adds"] = function()
		local b = block()
		local t = tile(b)
		local entity = Building.init(Building.new(), t, Team.sharded, true, 2)
		assert.truthy(entity.tile == t)
		assert.equal(entity.rotation, 2)
		assert.equal(entity.x, 28)
		assert.equal(entity.y, 44)
		assert.truthy(entity.added)
		assert.truthy(entity.enabled)
		assert.equal(entity.proximity.size, 0)
	end,

	["tileX and tileY read the tile, isValid the tile's build"] = function()
		local b = block()
		local t = tile(b)
		local entity = Building.init(Building.new(), t, Team.sharded, false, 0)
		assert.equal(Building.tileX(entity), 3)
		assert.equal(Building.tileY(entity), 5)
		assert.truthy(not (Building.isValid(entity)))
		t.build = entity
		assert.truthy(Building.isValid(entity))
		entity.dead = true
		assert.truthy(not (Building.isValid(entity)))
	end,

	["add sets added, remove clears it"] = function()
		local entity = Building.new()
		Building.add(entity)
		assert.truthy(entity.added)
		Building.remove(entity)
		assert.truthy(not entity.added)
		-- With power, add first adds the graph's updater (BuildingComp.add: power.graph.checkAdd()).
		entity.power = PowerModule.new()
		Building.add(entity)
		assert.truthy(entity.added)
		assert.truthy(entity.power.graph.entity.added, "the graph updater is added with the building")
		assert.truthy(not entity.power.init, "checkAdd does not add the building to the graph's lists")
	end,

	["version is 0 and the module-less bitmask is the old consume bit"] = function()
		local entity = Building.new()
		assert.equal(Building.version(entity), 0)
		assert.equal(Building.moduleBitmask(entity), 8)
		entity.timeScale = 2.5
		assert.equal(Building.moduleBitmask(entity), 24)
		entity.lastDisabler = {
			isValid = function()
				return true
			end,
		}
		assert.equal(Building.moduleBitmask(entity), 56)
	end,

	["writeBase writes the hand-computed bytes"] = function()
		local b = block()
		local entity = Building.create(Building.new(), b, Team.sharded)
		entity.rotation = 2
		assert.equal(hex(writeBytes(entity)), "42 C8 00 00 82 01 03 01 08 00 00")
		-- Any NaN is Java's one, as writeFloat has it, and each byte is of its own field.
		entity.health, entity.enabled, entity.efficiency, entity.optionalEfficiency = -(0 / 0), false, 1, 0.5
		assert.equal(hex(writeBytes(entity)), "7F C0 00 00 82 01 03 00 08 FF 7F")
		entity.health = 0 / 0
		assert.equal(hex(writeBytes(entity)), "7F C0 00 00 82 01 03 00 08 FF 7F")
	end,

	["writeBase writes who has seen a building only where there is fog, as another version"] = function()
		local entity = Building.create(Building.new(), block(), Team.sharded)
		local rules = Vars.state.rules
		local fog = rules.fog
		local function written(isFog: boolean, hi: number, lo: number): string
			rules.fog, entity.visibleFlagsHi, entity.visibleFlagsLo = isFog, hi, lo
			return hex(writeBytes(entity))
		end
		local got = { written(true, 0, 0), written(false, 1, 2), written(true, 0, 2), written(true, 1, 0) }
		rules.fog = fog
		assert.equal(got, {
			"42 C8 00 00 80 01 03 01 08 00 00",
			"42 C8 00 00 80 01 03 01 08 00 00",
			"42 C8 00 00 80 01 04 01 08 00 00 00 00 00 00 00 00 00 02",
			"42 C8 00 00 80 01 04 01 08 00 00 00 00 00 01 00 00 00 00",
		})
	end,

	["readBase reads what writeBase writes"] = function()
		local b = block()
		local wrote = Building.create(Building.new(), b, Team.sharded)
		wrote.rotation = 2
		local entity = Building.new()
		entity.block = b
		readBytes(entity, writeBytes(wrote))
		assert.equal(entity.health, 100)
		assert.equal(entity.rotation, 2)
		assert.truthy(entity.team == Team.sharded)
		assert.truthy(entity.enabled)
		assert.equal(entity.efficiency, 0)
		assert.equal(entity.optionalEfficiency, 0)
		assert.equal(entity.timeScale, 1)
	end,

	["writeAll is writeBase and readAll reads it with the revision"] = function()
		local b = block()
		local wrote = Building.create(Building.new(), b, Team.sharded)
		wrote.rotation = 2
		local out = ByteArrayOutputStream.new()
		Building.writeAll(wrote, Writes.new(DataOutputStream.new(out)))
		assert.equal(hex(out:toByteArray()), "42 C8 00 00 82 01 03 01 08 00 00")
		local entity = Building.new()
		entity.block = b
		readBytes(entity, out:toByteArray(), 0)
		assert.equal(entity.rotation, 2)
		assert.truthy(entity.team == Team.sharded)
	end,

	["the timescale branch round-trips"] = function()
		local b = block()
		local wrote = Building.create(Building.new(), b, Team.sharded)
		wrote.rotation = 2
		wrote.timeScale = 2.5
		wrote.timeScaleDuration = 7
		assert.equal(hex(writeBytes(wrote)), "42 C8 00 00 82 01 03 01 18 40 20 00 00 40 E0 00 00 00 00")
		local entity = Building.new()
		entity.block = b
		readBytes(entity, writeBytes(wrote))
		assert.equal(entity.timeScale, 2.5)
		assert.equal(entity.timeScaleDuration, 7)
	end,

	["the lastDisabler branch writes its pos"] = function()
		local b = block()
		local wrote = Building.create(Building.new(), b, Team.sharded)
		wrote.lastDisabler = {
			isValid = function()
				return true
			end,
			pos = function()
				return 42
			end,
		}
		assert.equal(hex(writeBytes(wrote)), "42 C8 00 00 80 01 03 01 28 00 00 00 2A 00 00")
	end,

	["efficiency writes as one byte and reads back"] = function()
		local b = block()
		local wrote = Building.create(Building.new(), b, Team.sharded)
		wrote.efficiency = 1
		assert.equal(hex(writeBytes(wrote)), "42 C8 00 00 80 01 03 01 08 FF 00")
		local entity = Building.new()
		entity.block = b
		readBytes(entity, writeBytes(wrote))
		assert.equal(entity.efficiency, 1)
	end,

	["a disabled building writes and reads its flag"] = function()
		local b = block()
		local wrote = Building.create(Building.new(), b, Team.sharded)
		wrote.enabled = false
		assert.equal(hex(writeBytes(wrote)), "42 C8 00 00 80 01 03 00 08 00 00")
		local entity = Building.new()
		entity.block = b
		readBytes(entity, writeBytes(wrote))
		assert.truthy(not entity.enabled)
	end,

	["readBase reads the legacy unversioned format"] = function()
		local entity = Building.new()
		entity.block = block()
		-- health 50, rotation 2 without the version bit, team 1, then the version-2-and-below bool.
		readBytes(entity, byteBuffer(0x42, 0x48, 0x00, 0x00, 0x02, 0x01, 0x00))
		assert.equal(entity.health, 50)
		assert.equal(entity.rotation, 2)
		assert.truthy(entity.team == Team.sharded)
		assert.truthy(entity.enabled)
		assert.equal(entity.efficiency, 0)
	end,

	["create makes the power module, which writes and reads with the base"] = function()
		local b = block()
		b.hasPower = true
		local wrote = Building.create(Building.new(), b, Team.sharded)
		assert.truthy(wrote.power ~= nil)
		assert.truthy(PowerModule.instanceOf(wrote.power))
		assert.truthy(wrote.power.graph ~= nil, "the module is born in its own graph")
		assert.equal(Building.moduleBitmask(wrote), 10, "power and the old consume bit")

		wrote.power.status = 0.5
		local bytes = writeBytes(wrote)
		assert.equal(hex(bytes), "42 C8 00 00 80 01 03 01 0A 00 00 3F 00 00 00 00 00")

		local entity = Building.create(Building.new(), b, Team.sharded)
		readBytes(entity, bytes)
		assert.equal(entity.power.status, 0.5)
		assert.equal(entity.power.links.size, 0)

		-- A building without the module reads the same bytes into a throwaway one, as upstream's does.
		local bare = Building.new()
		bare.block = b
		readBytes(bare, bytes)
		assert.equal(bare.power, nil)
		assert.equal(bare.health, 100)
	end,

	["the lastDisabler bit reads the building that disabled it"] = function()
		local world = World.new()
		local saved = Vars.world
		Vars.world = world
		world.tiles = Tiles.new(8, 8)
		world.tiles:fill()
		local disabler = Building.new()
		world:tile(2, 3).build = disabler
		local entity = Building.new()
		entity.block = block()
		-- bit 5 of the module bitmask: the packed position of (2, 3) follows.
		readBytes(
			entity,
			byteBuffer(0x42, 0xC8, 0, 0, 0x82, 0x01, 0x03, 0x01, 0x20, 0x00, 0x02, 0x00, 0x03, 0x00, 0x00)
		)
		Vars.world = saved
		assert.truthy(entity.lastDisabler == disabler)
	end,

	["writeSync writes all and readSync reads it, write and read are empty"] = function()
		local b = block()
		local wrote = Building.create(Building.new(), b, Team.sharded)
		wrote.rotation = 2
		local out = ByteArrayOutputStream.new()
		Building.writeSync(wrote, Writes.new(DataOutputStream.new(out)))
		assert.equal(hex(out:toByteArray()), "42 C8 00 00 82 01 03 01 08 00 00")
		local entity = Building.new()
		entity.block = b
		local input = DataInputStream.new(ByteArrayInputStream.new(out:toByteArray()))
		Building.readSync(entity, Reads.new(input), 0)
		assert.equal(entity.rotation, 2)
		Building.write(wrote, nil)
		Building.read(entity, nil, 0)
	end,

	["allowUpdate needs a live team and a supported env"] = function()
		local b = block()
		local live = Building.create(Building.new(), b, Team.sharded)
		live.tile = tile(b)
		assert.truthy(Building.allowUpdate(live))
		local dead = Building.create(Building.new(), b, Team.derelict)
		assert.truthy(not (Building.allowUpdate(dead)))
		Building.checkAllowUpdate(dead)
		assert.truthy(not dead.enabled)
		local picky = block()
		picky.supportsEnv = function(_self: any, _env: number)
			return false
		end
		assert.truthy(not (Building.allowUpdate(Building.create(Building.new(), picky, Team.sharded))))
		-- Outside the map limit only a privileged block or an editor tile updates. The tile is at (3, 5).
		local rules = Vars.state.rules :: any
		rules.limitMapArea = true
		rules.disableOutsideArea = true
		rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 0, 0, 3, 3
		assert.equal(live:allowUpdate(), false, "outside the limit")
		b.privileged = true
		assert.equal(live:allowUpdate(), true, "privileged")
		b.privileged = false
		rules.limitWidth, rules.limitHeight = 10, 10
		assert.equal(live:allowUpdate(), true, "inside the limit")
		rules.limitWidth = 3
		rules.disableOutsideArea = false
		assert.equal(live:allowUpdate(), true, "disableOutsideArea off")
		Vars.init()
	end,

	["merge: one winner per merged method, chains where several run"] = function()
		-- tileX/tileY: BuildingComp wins over PosComp (@Replace).
		assert.truthy(Building.tileX == BuildingComp.tileX)
		assert.truthy(Building.tileX ~= PosComp.tileX)
		assert.truthy(Building.tileY == BuildingComp.tileY)
		assert.truthy(Building.tileY ~= PosComp.tileY)
		-- isValid: BuildingComp wins over HealthComp (@Replace).
		assert.truthy(Building.isValid == BuildingComp.isValid)
		assert.truthy(Building.isValid ~= HealthComp.isValid)
		-- add: BuildingComp.add then EntityComp.add (comp-name order, no @Replace).
		assert.truthy(Building.add ~= EntityComp.add)
		assert.truthy(Building.add ~= BuildingComp.add)
		local entity = Building.new()
		entity.power = PowerModule.new()
		Building.add(entity)
		assert.truthy(entity.power.graph.entity.added, "Building.add runs BuildingComp.add (checkAdd) first")
		assert.truthy(entity.added, "Building.add then runs EntityComp.add")
		-- pos, delta and cheating: single-source assignments from their comps.
		assert.truthy(Building.pos == BuildingComp.pos)
		assert.truthy(Building.delta == BuildingComp.delta)
		assert.truthy(Building.getPowerConnections == BuildingComp.getPowerConnections)
		assert.truthy(Building.cheating == TeamComp.cheating)
		-- remove: EntityComp's, after leaving Groups.build, as the generated class does.
		assert.equal(
			Groups.build:contains(function(e: any)
				return e == entity
			end),
			true,
			"add joins Groups.build"
		)
		Building.remove(entity)
		assert.truthy(not entity.added, "Building.remove runs EntityComp.remove")
		assert.equal(
			Groups.build:contains(function(e: any)
				return e == entity
			end),
			false,
			"remove leaves Groups.build"
		)
		assert.truthy(Building.isAdded == EntityComp.isAdded)
	end,

	["a call Java dispatches reaches a building class's override"] = function()
		local Sub = setmetatable({}, Building) :: any
		Sub.__index = Sub
		local calls: { [string]: number } = {}
		local function count(name: string)
			calls[name] = (calls[name] or 0) + 1
		end
		function Sub.create(self: any, b: any, team: any): any
			count("create")
			return Building.create(self, b, team)
		end
		function Sub.moduleBitmask(self: any): number
			count("moduleBitmask")
			return Building.moduleBitmask(self)
		end
		function Sub.delta(_self: any): number
			return 3
		end
		function Sub.getPowerConnections(self: any, out: any): any
			count("getPowerConnections")
			return Building.getPowerConnections(self, out)
		end
		function Sub.updatePowerGraph(self: any)
			count("updatePowerGraph")
			Building.updatePowerGraph(self)
		end
		function Sub.powerGraphRemoved(self: any)
			count("powerGraphRemoved")
			Building.powerGraphRemoved(self)
		end

		local entity = setmetatable({}, Sub) :: any
		Building.construct(entity)
		local b = block()
		b.hasPower = true
		entity:init(tile(b), Team.sharded, false, 0)
		assert.equal(calls.create, 1, "init")

		local bytes = writeBytes(entity)
		assert.equal(calls.moduleBitmask, 1, "writeBase")
		readBytes(entity, bytes)
		assert.equal(calls.moduleBitmask, 2, "readBase")

		entity.efficiency = 0.5
		assert.equal(entity:edelta(), 1.5, "edelta")

		entity:onProximityAdded()
		assert.equal(calls.updatePowerGraph, 1, "onProximityAdded")
		assert.equal(calls.getPowerConnections, 1, "updatePowerGraph")
		entity:onProximityRemoved()
		assert.equal(calls.powerGraphRemoved, 1, "onProximityRemoved")
	end,

	["recache does nothing on a server, and waits for the renderer on a client"] = function()
		local headless = Vars.headless
		local ok, err = pcall(function()
			Vars.headless = true
			Building.recache({})
			Vars.headless = false
			assert.errors(function()
				Building.recache({})
			end, "Vars.renderer isn't set")
		end)
		Vars.headless = headless
		if not ok then
			error(err, 0)
		end
	end,
})
