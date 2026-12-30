--!strict
-- Rodustry: original file (GPL-3.0).
-- src/net/UnitDelta.luau: whatever has changed of a unit, what a client makes of it is what the server wrote, to the byte, and a fight takes fewer of them.
local Api = require("../../src/api")
local Blocks: any = require("../../src/core/content/Blocks")
local BuildPlan: any = require("../../src/core/entities/units/BuildPlan")
local ByteArrayOutputStream: any = require("../../src/core/java/ByteArrayOutputStream")
local CommandAI: any = require("../../src/core/ai/types/CommandAI")
local DataOutputStream: any = require("../../src/core/java/DataOutputStream")
local EntityDeltas = require("../../src/net/EntityDeltas")
local EntityIO: any = require("../../src/core/entities/EntityIO")
local GroundAI: any = require("../../src/core/ai/types/GroundAI")
local Items: any = require("../../src/core/content/Items")
local Player: any = require("../../src/core/entities/Player")
local Rand: any = require("../../src/core/arc/math/Rand")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Team: any = require("../../src/core/game/Team")
local UnitDelta = require("../../src/net/UnitDelta")
local Vars: any = require("../../src/core/Vars")
local Vec2: any = require("../../src/core/arc/math/geom/Vec2")
local Writes: any = require("../../src/core/arc/util/io/Writes")
local assert = require("../assert")
local keep = require("../keep")

local function bytesOf(unit: any): buffer
	local stream = ByteArrayOutputStream.new()
	unit:writeSync(Writes.new(DataOutputStream.new(stream)))
	return stream:toByteArray()
end

local function copyOf(bytes: buffer): buffer
	local out = buffer.create(buffer.len(bytes))
	buffer.copy(out, 0, bytes)
	return out
end

-- A step of a fight: it goes on, turns, and aims at the same as its guns or not. Now and then something rare.
local function step(unit: any, rand: any)
	local function by(most: number): number
		return rand:random(2 * most) - most
	end
	local function chance(one: number): boolean
		return rand:randomInt(one - 1) == 0
	end
	if not chance(4) then
		unit.x += by(12)
		unit.y += by(12)
	end
	if not chance(4) then
		unit.vel:set(by(2), by(2))
	end
	if chance(2) then
		unit.rotation = rand:random(360)
	end
	if unit.baseRotation ~= nil and chance(2) then
		unit.baseRotation = rand:random(360)
	end
	if chance(2) then
		unit.aimX, unit.aimY = rand:random(4000), rand:random(4000)
		for _, mount in unit.mounts do
			if not chance(5) then
				mount.aimX, mount.aimY = unit.aimX, unit.aimY
			end
		end
	end
	for _, mount in unit.mounts do
		if chance(8) then
			mount.aimX = rand:random(4000)
		end
		if chance(6) then
			mount.shoot, mount.rotate = chance(2), chance(2)
		end
	end
	if chance(4) then
		unit.health = rand:random(unit.maxHealth)
		unit.isShooting = chance(2)
	end
	if chance(12) then
		unit.shield, unit.elevation = rand:random(50), rand:random(1)
	end
	if chance(12) then
		for _, ability in unit.abilities do
			ability.data = rand:random(100)
		end
	end
	if chance(12) then
		unit.stack.item, unit.stack.amount = if chance(2) then Items.copper else Items.lead, rand:randomInt(30)
		unit.mineTile = if chance(2) then nil else Vars.world:tile(rand:randomInt(30), rand:randomInt(30))
		unit.updateBuilding, unit.spawnedByCore = chance(2), chance(2)
		unit.flag = if chance(2) then 0 else rand:random(1000)
	end
	if chance(10) then
		unit.team = Team.get(rand:randomInt(200))
	end
	if chance(6) then
		unit.statuses:clear()
		if chance(2) then
			unit:apply(if chance(2) then StatusEffects.burning else StatusEffects.wet, 100)
			unit:apply(StatusEffects.shocked, 30)
		end
	end
	if chance(8) then
		if chance(3) then
			unit:setController(GroundAI.new())
		elseif chance(3) then
			-- not by setController, which has the player's unit be this one
			local player = Player.create()
			player.id = rand:randomInt(1000)
			unit.controller = player
		else
			local ai = CommandAI.new()
			unit:setController(ai)
			ai.targetPos = if chance(2) then Vec2.new(rand:random(300), rand:random(300)) else nil
			ai.attackTarget = if chance(3) then unit else nil
			if chance(6) then
				ai.commandQueueField:add(Vec2.new(1, 5))
			end
			if chance(6) then
				ai:setStance(Vars.content:unitStance(rand:randomInt(3)))
			end
		end
	end
	unit.plans:clear()
	if chance(20) then
		unit.plans:addLast(BuildPlan.new(3, 4, 1, Blocks.conveyor, nil))
	end
end

-- Runs what takes each kind of unit that has a form, in a world of its own.
local function each(run: (unit: any, mech: boolean, name: string) -> ()): number
	local world = Api.createWorld({
		map = { width = 40, height = 40, blocks = { { block = "core-shard", x = 30, y = 30, team = "sharded" } } },
		mode = "sandbox",
		seed = 5,
	} :: any)
	local player = Vars.player
	Vars.player = { id = -1 }
	EntityIO.short = true
	local kinds = 0
	local ok, why = pcall(function()
		for _, type_ in Vars.content:units() do
			if type_.internal or type_.constructor == nil then
				continue
			end
			local unit = type_:create(Team.sharded)
			local form = if unit.writeSync ~= nil and unit.mounts ~= nil then unit.syncForm() else "other"
			if form ~= "other" then
				kinds += 1
				run(unit, form == "mech", type_.name)
			end
		end
	end)
	EntityIO.short = false
	Vars.player = player
	world:close()
	if not ok then
		error(why, 0)
	end
	return kinds
end

return keep({ Vars, EntityIO }, {
	["whatever has changed of a unit, it is read as it was written"] = function()
		local rand = Rand.new(3)
		local written, left = 0, 0
		local kinds = each(function(unit, mech, name)
			local before = bytesOf(unit)
			for turn = 1, 60 do
				step(unit, rand)
				local now = bytesOf(unit)
				local delta = UnitDelta.write(before, now, mech)
				if delta == nil then
					left += 1
				else
					written += 1
					-- somewhere in a packet
					local data = buffer.create(buffer.len(delta) + 9)
					buffer.fill(data, 0, 255)
					buffer.copy(data, 5, delta)
					local out, at = UnitDelta.read(before, data, 5, mech)
					assert.truthy(buffer.tostring(out) == buffer.tostring(now), `{name}, {turn}: other bytes`)
					assert.equal(at, 5 + buffer.len(delta), name)
				end
				before = now
			end
		end)
		assert.truthy(kinds > 40, `{kinds} kinds`)
		-- What is left has plans, a queue of orders or a stance.
		assert.truthy(written > left * 3, `{written} written, {left} not`)
	end,

	["a unit that a player has goes in this form too"] = function()
		each(function(unit, mech, name)
			if name ~= "dagger" then
				return
			end
			local player = Player.create()
			player.id = 70000
			unit.controller = player
			local before = bytesOf(unit)
			unit.x += 8
			local now = bytesOf(unit)
			local delta = UnitDelta.write(before, now, mech) :: buffer
			assert.equal(buffer.len(delta), 4)
			assert.equal(buffer.tostring((UnitDelta.read(before, delta, 0, mech))), buffer.tostring(now))
		end)
	end,

	["what a unit does in a fight takes few bytes"] = function()
		local sizes: { number } = {}
		each(function(unit, mech, name)
			if name ~= "dagger" then
				return
			end
			unit.x, unit.y, unit.aimX, unit.aimY = 1000, 700, 1100, 800
			unit.vel:set(0.25, 0.25)
			local function aims(x: number, y: number)
				unit.aimX, unit.aimY = x, y
				for _, mount in unit.mounts do
					mount.aimX, mount.aimY = x, y
				end
			end
			aims(1100, 800)
			local before = bytesOf(unit)
			table.insert(sizes, buffer.len(UnitDelta.write(before, bytesOf(unit), mech) :: buffer))
			unit.x += 3
			unit.y += 3
			table.insert(sizes, buffer.len(UnitDelta.write(before, bytesOf(unit), mech) :: buffer))
			-- and its two guns with it
			aims(1101, 801)
			table.insert(sizes, buffer.len(UnitDelta.write(before, bytesOf(unit), mech) :: buffer))
			-- one of them no more
			unit.mounts[2].aimX += 2
			table.insert(sizes, buffer.len(UnitDelta.write(before, bytesOf(unit), mech) :: buffer))
			-- a status, which has all that comes after it elsewhere: its length, and ten bytes
			unit:apply(StatusEffects.wet, 100)
			table.insert(sizes, buffer.len(UnitDelta.write(before, bytesOf(unit), mech) :: buffer))
		end)
		assert.equal(table.concat(sizes, " "), "1 3 5 8 20")
	end,

	["a unit with more guns, and numbers that aren't steps of it, are left to the bytes"] = function()
		each(function(unit, mech, name)
			if name ~= "dagger" then
				return
			end
			local before = bytesOf(unit)
			local mounts = unit.mounts
			unit.mounts = { mounts[1] }
			assert.equal(UnitDelta.write(before, bytesOf(unit), mech), nil)
			unit.mounts = mounts
			for _, field in { "x", "y", "rotation", "baseRotation", "aimX", "aimY" } do
				for _, value in { 0 / 0, math.huge, 1e30, -1e30 } do
					local was = unit[field]
					unit[field] = value
					assert.equal(UnitDelta.write(before, bytesOf(unit), mech), nil, `{field} {value}`)
					unit[field] = was
				end
			end
			EntityIO.short = false
			unit.x += 1 / 3
			assert.equal(UnitDelta.write(before, bytesOf(unit), mech), nil)
			EntityIO.short = true
		end)
	end,

	["bytes that are cut or wrong are an error, and make nothing large"] = function()
		local rand = Rand.new(9)
		each(function(unit, mech, name)
			if name ~= "fortress" then
				return
			end
			local before = bytesOf(unit)
			for _ = 1, 40 do
				step(unit, rand)
				local delta = UnitDelta.write(before, bytesOf(unit), mech)
				for _ = 1, if delta ~= nil then 100 else 0 do
					local cut = buffer.create(rand:randomInt(1, buffer.len(delta :: buffer)))
					buffer.copy(cut, 0, delta :: buffer, 0, buffer.len(cut))
					buffer.writeu8(cut, rand:randomInt(buffer.len(cut) - 1), rand:randomInt(255))
					local ok, out = pcall(UnitDelta.read, before, cut, 0, mech)
					assert.truthy(not ok or buffer.len(out :: any) <= buffer.len(before) + 2 * 255)
				end
			end
			assert.errors(function()
				local none = buffer.create(100)
				buffer.fill(none, 0, 255)
				UnitDelta.read(none, buffer.create(4), 0, mech)
			end, "no unit has these bytes")
		end)
	end,

	["a unit goes in its own form between two who have deltas, and others by their bytes"] = function()
		each(function(unit, mech, name)
			if name ~= "dagger" and name ~= "flare" then
				return
			end
			local form = if mech then EntityDeltas.MECH else EntityDeltas.UNIT
			local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
			local function round(sync: number, bytes: buffer, as: number): (number, number)
				local data = buffer.create(5 + buffer.len(bytes))
				buffer.writeu32(data, 0, bit32.byteswap(7))
				buffer.writeu8(data, 4, 3)
				buffer.copy(data, 5, bytes)
				local packets = writer:write(EntityDeltas.source(sync, data, { 0 }, nil, { as }))
				local out = reader:read(packets[1])
				assert.equal(buffer.tostring(out :: buffer), buffer.tostring(data), `{name}, {sync}`)
				local ranges = (reader:received())
				writer:received(ranges[1])
				return buffer.len(packets[1]), buffer.readu8(packets[1], 6)
			end
			local bytes = bytesOf(unit)
			round(1, bytes, form)
			unit.x += 8
			bytes = bytesOf(unit)
			-- 5 of the packet, its id, the snapshot, and what differs
			local size, head = round(2, bytes, form)
			assert.equal(size, 5 + 1 + 1 + 4, name)
			assert.equal(head, 64 + 2 + (if mech then 1 else 0), name)
			unit.x += 8
			unit.aimX += 8
			local plain = copyOf(bytesOf(unit))
			-- As something else once, it goes by its bytes, and again until it was sent as a unit.
			assert.equal(select(2, round(3, plain, EntityDeltas.OTHER)), 2)
			unit.x += 8
			assert.equal(select(2, round(4, bytesOf(unit), form)), 2)
			unit.x += 8
			assert.equal((round(5, bytesOf(unit), form)), 5 + 1 + 1 + 4, name)
			-- As far back as a version is kept.
			unit.x += 8
			assert.equal((round(5 + EntityDeltas.KEEP, bytesOf(unit), form)), 5 + 1 + 1 + 4, name)
		end)
	end,
})
