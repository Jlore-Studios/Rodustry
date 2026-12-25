--!strict
-- Rodustry: original file (GPL-3.0).
-- A unit's snapshot read where it lies in a buffer (EntityIO's quick): it leaves each kind of unit as its fields' own readers do, whatever is in
-- it, reads as many bytes, and asks none of them for what every unit has.
local Api = require("../../../src/api")
local ByteArrayOutputStream: any = require("../../../src/core/java/ByteArrayOutputStream")
local CommandAI: any = require("../../../src/core/ai/types/CommandAI")
local DataInputStream: any = require("../../../src/core/java/DataInputStream")
local DataOutputStream: any = require("../../../src/core/java/DataOutputStream")
local EntityMapping: any = require("../../../src/core/gen/EntityMapping")
local GroundAI: any = require("../../../src/core/ai/types/GroundAI")
local LogicAI: any = require("../../../src/core/ai/types/LogicAI")
local BuildPlan: any = require("../../../src/core/entities/units/BuildPlan")
local Blocks: any = require("../../../src/core/content/Blocks")
local Items: any = require("../../../src/core/content/Items")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Reads: any = require("../../../src/core/arc/util/io/Reads")
local ReusableByteInStream: any = require("../../../src/core/arc/util/io/ReusableByteInStream")
local StatusEffects: any = require("../../../src/core/content/StatusEffects")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local Writes: any = require("../../../src/core/arc/util/io/Writes")
local assert = require("../../assert")
local keep = require("../../keep")

-- What follows a unit in a snapshot, so that it isn't the last in it.
local AFTER = 400

local function sent(unit: any): buffer
	local stream = ByteArrayOutputStream.new()
	unit:writeSync(Writes.new(DataOutputStream.new(stream)))
	return stream:toByteArray()
end

-- A class of its own, of which nothing is known: its numbers come one by one.
local Slow = setmetatable({}, DataInputStream)
Slow.__index = Slow

-- Has a unit read a snapshot. How many bytes it took, and how many numbers it asked the reader for.
local function get(unit: any, bytes: buffer, slow: boolean): (number, number)
	local data = buffer.create(buffer.len(bytes) + 3 + AFTER)
	buffer.fill(data, 0, 0x5b)
	buffer.copy(data, 3, bytes)
	local input = ReusableByteInStream.new()
	input:setBytes(data)
	input:skip(3)
	local stream = DataInputStream.new(input)
	if slow then
		setmetatable(stream, Slow)
	end
	local reads, asked = Reads.new(stream), 0
	for _, name in { "f", "i", "s", "b", "bool", "d", "ub", "us" } do
		local own = reads[name]
		reads[name] = function(...: any): ...any
			asked += 1
			return own(...)
		end
	end
	unit:readSync(reads)
	return input:position() - 3, asked
end

-- All that a snapshot tells of a unit, as text.
local function told(unit: any): { [string]: any }
	local out: { [string]: any } = {}
	for name, value in unit do
		if type(value) == "number" and value == value or type(value) == "boolean" then
			out[name] = value
		end
	end
	out.id = nil
	out.team, out.type, out.mineTile =
		unit.team.id, unit.type.name, if unit.mineTile ~= nil then unit.mineTile:pos() else nil
	out.stack = `{if unit.stack.item ~= nil then unit.stack.item.name else "none"} {unit.stack.amount}`
	out.vel = `{unit.vel.x} {unit.vel.y}`
	out.plans, out.statuses = unit.plans.size, ""
	for _, plan in unit.plans do
		out.plans = `{out.plans} {plan.x} {plan.y} {plan.breaking}`
	end
	for _, entry in unit.statuses do
		out.statuses ..= `{entry.effect.name} {entry.time} `
	end
	for i, mount in unit.mounts do
		out[`mount {i}`] = `{mount.aimX} {mount.aimY} {mount.shoot} {mount.rotate}`
	end
	for i, ability in unit.abilities do
		out[`ability {i}`] = ability.data
	end
	local controller = unit.controller
	out.controller = if CommandAI.instanceOf(controller)
		then "command"
		elseif LogicAI.instanceOf(controller) then "logic"
		elseif GroundAI.instanceOf(controller) then "ground"
		else "another"
	return out
end

-- Changes something of a unit at random. rare: what few units have, too.
local function change(unit: any, rand: any, rare: boolean)
	unit.x, unit.y, unit.rotation = rand:random(300), rand:random(300) - 20, rand:random(360)
	unit.health, unit.shield, unit.elevation = rand:random(unit.maxHealth), rand:random(50), rand:random(1)
	unit.aimX, unit.aimY = rand:random(300), -rand:random(300)
	unit.vel:set(rand:random(3), -rand:random(3))
	unit.isShooting, unit.updateBuilding = rand:randomInt(1) == 0, rand:randomInt(1) == 0
	for _, mount in unit.mounts do
		mount.aimX, mount.aimY = rand:random(400), -rand:random(400)
		mount.shoot, mount.rotate = rand:randomInt(1) == 0, rand:randomInt(1) == 0
	end
	for _, ability in unit.abilities do
		ability.data = rand:random(100)
	end
	unit.stack.amount = rand:randomInt(30)
	unit.plans:clear()
	unit.statuses:clear()
	if not rare then
		unit.flag, unit.mineTile = 0, nil
		if not GroundAI.instanceOf(unit.controller) then
			unit:setController(GroundAI.new())
		end
		return
	end
	unit.stack.item = if rand:randomInt(1) == 0 then Items.copper else Items.lead
	unit.flag = if rand:randomInt(1) == 0 then 0 else rand:random(1000) - 500
	unit.team = Team.get(rand:randomInt(5))
	unit.mineTile = if rand:randomInt(1) == 0 then nil else Vars.world:tile(rand:randomInt(30), rand:randomInt(30))
	for _ = 1, rand:randomInt(2) do
		unit.plans:addLast(BuildPlan.new(rand:randomInt(30), rand:randomInt(30), 1, Blocks.conveyor, nil))
		unit:apply(
			if rand:randomInt(1) == 0 then StatusEffects.burning else StatusEffects.wet,
			100 + rand:randomInt(50)
		)
	end
	local kind = rand:randomInt(3)
	unit:setController(if kind == 0 then CommandAI.new() elseif kind == 1 then LogicAI.new() else GroundAI.new())
end

return keep({ Vars }, {
	["every kind of unit is as its fields' own readers leave it, and as many bytes are read"] = function()
		local world = Api.createWorld({
			map = { width = 40, height = 40, blocks = { { block = "core-shard", x = 30, y = 30, team = "sharded" } } },
			mode = "sandbox",
			seed = 5,
		} :: any)
		-- Without a player each unit that nobody controls would be the player's own.
		local player = Vars.player
		Vars.player = { id = -1 }
		local ok, why = pcall(function()
			local rand = Rand.new(11)
			local kinds, plain = 0, 0
			for _, type_ in Vars.content:units() do
				if type_.internal or type_.constructor == nil then
					continue
				end
				local unit = type_:create(Team.sharded)
				if unit.readSync == nil or unit.mounts == nil then
					continue
				end
				kinds += 1
				local quick, slow = EntityMapping.mapInt(unit:classId())(), EntityMapping.mapInt(unit:classId())()
				-- A new unit has times at random, which no snapshot tells.
				for name, value in quick do
					if type(value) == "number" and name ~= "id" then
						slow[name] = value
					end
				end
				for turn = 1, 24 do
					change(unit, rand, turn % 4 == 0)
					local bytes = sent(unit)
					local took, asked = get(quick, bytes, false)
					local want, numbers = get(slow, bytes, true)
					assert.equal({ took, want }, { buffer.len(bytes), buffer.len(bytes) }, type_.name)
					local has, due = told(quick), told(slow)
					for name, value in due do
						assert.equal(has[name], value, `{type_.name}, snapshot {turn}: {name}`)
					end
					for name in has do
						assert.truthy(due[name] ~= nil, `{type_.name}, snapshot {turn}: {name} is new`)
					end
					assert.truthy(numbers > 20, `{type_.name}: {numbers}`)
					if turn % 4 == 3 and #unit.mounts <= 16 and quick.payloads == nil then
						-- What it is given now is what it had, but for numbers.
						assert.truthy(asked <= 8, `{type_.name}: asked for {asked} of {numbers}`)
						plain += 1
					end
				end
			end
			assert.truthy(kinds > 40 and plain > 100, `{kinds} kinds, {plain} snapshots`)
		end)
		-- The next world's host has the same player.
		Vars.player = player
		world:close()
		if not ok then
			error(why, 0)
		end
	end,
})
