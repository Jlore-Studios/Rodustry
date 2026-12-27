--!strict
-- Rodustry: original file (GPL-3.0).
-- A unit's snapshot written in one go (UnitSync.write): every kind of unit gives the bytes that its fields' own writers do, to the bit, whatever is in it,
-- with numbers rounded for clients with deltas and as they are.
local Api = require("../../../src/api")
local ByteArrayOutputStream: any = require("../../../src/core/java/ByteArrayOutputStream")
local Blocks: any = require("../../../src/core/content/Blocks")
local BuildPlan: any = require("../../../src/core/entities/units/BuildPlan")
local CommandAI: any = require("../../../src/core/ai/types/CommandAI")
local DataOutputStream: any = require("../../../src/core/java/DataOutputStream")
local EntityIO: any = require("../../../src/core/entities/EntityIO")
local GroundAI: any = require("../../../src/core/ai/types/GroundAI")
local Items: any = require("../../../src/core/content/Items")
local LogicAI: any = require("../../../src/core/ai/types/LogicAI")
local Rand: any = require("../../../src/core/arc/math/Rand")
local StatusEffects: any = require("../../../src/core/content/StatusEffects")
local Team: any = require("../../../src/core/game/Team")
local UnitSync: any = require("../../../src/core/entities/UnitSync")
local Vars: any = require("../../../src/core/Vars")
local Vec2: any = require("../../../src/core/arc/math/geom/Vec2")
local Writes: any = require("../../../src/core/arc/util/io/Writes")
local assert = require("../../assert")
local keep = require("../../keep")

-- Its bytes, how many it says it wrote, and whether UnitSync wrote them.
local function sent(unit: any, on: boolean): (string, number, boolean)
	UnitSync.on = on
	local stream = ByteArrayOutputStream.new()
	-- A byte before it, as other units are.
	stream:write(7)
	local data = DataOutputStream.new(stream)
	local whole, write = false, UnitSync.write
	UnitSync.write = function(...: any): boolean
		whole = write(...)
		return whole
	end
	unit:writeSync(Writes.new(data))
	UnitSync.write = write
	return buffer.tostring(stream:toByteArray()), data.written, whole
end

local ODD = { 0, -0, -0.01, 0.03125, 1e30, math.huge, 0 / 0 }

local function change(unit: any, rand: any, turn: number)
	local function some(most: number): number
		-- Now and then a number that is easily got wrong.
		return if turn % 5 == 4 and rand:randomInt(4) == 0
			then ODD[rand:randomInt(#ODD - 1) + 1]
			else rand:random(most) - most / 3
	end
	unit.x, unit.y, unit.rotation = some(300), some(300), some(360)
	if unit.baseRotation ~= nil then
		unit.baseRotation = some(360)
	end
	unit.health, unit.shield, unit.elevation = some(unit.maxHealth), some(50), rand:random(1)
	unit.aimX, unit.aimY = some(300), some(300)
	unit.vel:set(some(3), some(3))
	unit.isShooting, unit.updateBuilding = rand:randomInt(1) == 0, rand:randomInt(1) == 0
	unit.spawnedByCore = rand:randomInt(1) == 0
	for _, mount in unit.mounts do
		mount.aimX, mount.aimY = some(400), some(400)
		mount.shoot, mount.rotate = rand:randomInt(1) == 0, rand:randomInt(1) == 0
	end
	for _, ability in unit.abilities do
		ability.data = some(100)
	end
	unit.stack.item, unit.stack.amount = if rand:randomInt(1) == 0 then Items.copper else Items.lead, rand:randomInt(30)
	unit.plans:clear()
	unit.statuses:clear()
	unit.flag, unit.mineTile, unit.team = 0, nil, Team.get(rand:randomInt(5))
	if turn % 3 == 1 then
		unit.team = Team.get(200)
		unit.flag = rand:random(1000) - 500
		unit.mineTile = Vars.world:tile(rand:randomInt(30), rand:randomInt(30))
		for _ = 1, rand:randomInt(2) do
			unit.plans:addLast(BuildPlan.new(rand:randomInt(30), rand:randomInt(30), 1, Blocks.conveyor, nil))
			unit:apply(if rand:randomInt(1) == 0 then StatusEffects.burning else StatusEffects.wet, 100)
		end
	end
	local kind = turn % 4
	if kind == 0 then
		unit:setController(GroundAI.new())
	elseif kind == 1 then
		unit:setController(LogicAI.new())
	else
		local ai = CommandAI.new()
		unit:setController(ai)
		ai.commandField = if rand:randomInt(2) == 0 then nil else Vars.content:unitCommand(rand:randomInt(2))
		if rand:randomInt(1) == 0 then
			ai.targetPos = Vec2.new(some(300), some(300))
		end
		if kind == 3 then
			if rand:randomInt(1) == 0 then
				ai.attackTarget = if rand:randomInt(1) == 0 then unit else Vars.world:build(30, 30)
			end
			if rand:randomInt(1) == 0 then
				ai.commandQueueField:add(Vec2.new(some(300), 5))
			end
			if rand:randomInt(1) == 0 then
				ai:setStance(Vars.content:unitStance(rand:randomInt(3)))
			end
		end
	end
end

return keep({ Vars, UnitSync, EntityIO }, {
	["every kind of unit has the same bytes as from its fields' own writers"] = function()
		local world = Api.createWorld({
			map = { width = 40, height = 40, blocks = { { block = "core-shard", x = 30, y = 30, team = "sharded" } } },
			mode = "sandbox",
			seed = 5,
		} :: any)
		local player = Vars.player
		Vars.player = { id = -1 }
		local kinds, whole, others = 0, 0, 0
		local ok, why = pcall(function()
			local rand = Rand.new(12)
			for _, type_ in Vars.content:units() do
				if type_.internal or type_.constructor == nil then
					continue
				end
				local unit = type_:create(Team.sharded)
				if unit.writeSync == nil or unit.mounts == nil then
					continue
				end
				kinds += 1
				for turn = 1, 40 do
					change(unit, rand, turn)
					EntityIO.short = turn % 7 > 1
					EntityIO.speedX, EntityIO.speedY = if turn % 7 > 4 then 0.25 else nil, -1.5
					local want, wantWritten = sent(unit, false)
					local has, written, quick = sent(unit, true)
					assert.truthy(has == want, `{type_.name}, {turn}: other bytes`)
					assert.equal(written, wantWritten, type_.name)
					if quick then
						whole += 1
					else
						others += 1
					end
				end
			end
		end)
		Vars.player = player
		EntityIO.speedX, EntityIO.speedY = nil, nil
		world:close()
		if not ok then
			error(why, 0)
		end
		-- Missiles, tanks and whoever carries a payload have forms of their own, and a NaN is left to the others.
		assert.truthy(kinds > 40 and whole > 1000, `{kinds} kinds, {whole} in one go and {others} not`)
	end,
})
