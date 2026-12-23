--!strict
-- Rodustry: original file (GPL-3.0).
-- What the drawn cases of ControllerVectors.spec can't reach: the controllers' defaults, NoAI, a command read from a
-- save, a type with no commands, and the units RtsAI makes at its cores. Each value is what the Java method gives. The
-- commands' and stances' text and characters come from Java's own run (tools/extract/VectorsAi.java).
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local AIController = require("../../../src/core/entities/units/AIController")
local CargoAI = require("../../../src/core/ai/types/CargoAI")
local CommandAI = require("../../../src/core/ai/types/CommandAI")
local Core = require("../../../src/core/arc/Core")
local Fx = require("../../../src/core/content/Fx")
local Groups = require("../../../src/core/gen/Groups")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local LogicAI = require("../../../src/core/ai/types/LogicAI")
local Mathf = require("../../../src/core/arc/math/Mathf")
local NoAI = require("../../../src/core/ai/types/NoAI")
local RtsAI = require("../../../src/core/ai/RtsAI")
local Seq = require("../../../src/core/arc/struct/Seq")
local Time = require("../../../src/core/arc/util/Time")
local UnitCommand = require("../../../src/core/ai/UnitCommand")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

-- A CommandAI asks the content loader for its stances.
local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

return {
	["a plain controller keeps no state, leaves the path alone and has no fallback"] = function()
		local ai = AIController.new()
		assert.equal(ai:keepState(), false)
		assert.equal(ai:isLogicControllable(), true)
		assert.equal(ai:fallback(), nil)
		local vector = Vec2.new(3, 4)
		assert.equal(ai:alterPathfind(vector), vector)
		assert.equal(LogicAI.new():keepState(), true)
	end,

	["a unit is set once, and the controller made ready then"] = function()
		local ai = AIController.new() :: any
		local made = 0
		ai.init = function()
			made += 1
		end
		local unit = {}
		ai:setUnit(unit)
		ai:setUnit(unit)
		assert.equal(ai.unit, unit)
		assert.equal(made, 1)
		ai:setUnit({})
		assert.equal(made, 2)
	end,

	["NoAI does nothing"] = function()
		local ai = NoAI.new()
		local unit = {}
		ai:setUnit(unit)
		assert.equal(ai.unit, unit)
		assert.equal(ai:isValidController(), true)
		assert.equal(ai:isLogicControllable(), false)
		ai:updateUnit()
		ai:hit({})
		ai:removed(unit)
		ai:afterRead(unit)
		assert.equal(NoAI.instanceOf(ai), true)
		assert.equal(AIController.instanceOf(ai), false)
	end,

	["a command read from a save finds the unit it attacks"] = function()
		build()
		local ai = CommandAI.new() :: any
		local target = {}
		local asked: { number } = {}
		local real = Groups.unit;
		(Groups :: any).unit = {
			getByID = function(_: any, id: number): any
				table.insert(asked, id)
				return target
			end,
		}
		local ok, err = pcall(function()
			ai:afterRead({})
			assert.equal(#asked, 0)
			assert.equal(ai.attackTarget, nil)
			ai.readAttackTarget = 7
			ai:afterRead({})
			ai:afterRead({})
		end)
		Groups.unit = real
		assert.truthy(ok, tostring(err))
		assert.equal(#asked, 1)
		assert.equal(asked[1], 7)
		assert.equal(ai.attackTarget, target)
		assert.equal(ai.readAttackTarget, -1)
	end,

	["the commands' and stances' text and characters are Java's"] = function()
		build()
		local before = Core.bundle
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:getProperties():put("command.move", "Move")
		Core.bundle:getProperties():put("stance.patrol", "Patrol")
		local cases = json.decode(fs.readFile("data/upstream/vectors/ai-text.json"))
		local ok, err = pcall(function()
			assert.equal(#cases, Vars.content:unitCommands().size + Vars.content:unitStances().size + 1)
			for _, case in cases do
				local kind, name, text, emoji = case[1], case[2], case[3], case[4]
				if kind == "none" then
					assert.equal(UnitCommand.new("rodustry-probe", "no-such-icon", nil):getEmoji(), emoji, name)
					continue
				end
				local of = if kind == "command" then Vars.content:unitCommand(name) else Vars.content:unitStance(name)
				assert.equal(of:getEmoji(), emoji, name)
				if kind ~= "item" then
					assert.equal(of:localized(), text, name)
				end
			end
		end)
		Core.bundle = before
		assert.truthy(ok, tostring(err))
	end,

	["a type with no commands gets the move command"] = function()
		build()
		local ai = CommandAI.new() :: any
		ai:setUnit({ type = { commands = Seq.new(), defaultCommand = nil } })
		assert.equal(ai.commandField, UnitCommand.moveCommand)
		-- and the type's first one, where it has some but no default
		local first = CommandAI.new() :: any
		first:setUnit({ type = { commands = Seq.with(UnitCommand.mineCommand), defaultCommand = nil } })
		assert.equal(first.commandField, UnitCommand.mineCommand)
	end,

	["a command queue takes 50 places, each once"] = function()
		build()
		local ai = CommandAI.new() :: any
		ai.targetPos = Vec2.new()
		ai:commandQueue(Vec2.new(1, 1))
		ai:commandQueue(Vec2.new(1, 1))
		assert.equal(ai.commandQueueField.size, 1)
		for i = 2, 49 do
			ai:commandQueue(Vec2.new(i, 1))
		end
		assert.equal(ai.commandQueueField.size, 49)
		ai:commandQueue(Vec2.new(50, 1))
		ai:commandQueue(Vec2.new(51, 1))
		assert.equal(ai.commandQueueField.size, 50)
		assert.equal(ai.commandQueueField:get(49).x, 50)
	end,

	["CargoAI waits without a building, or items in it"] = function()
		local ai = CargoAI.new() :: any
		ai.unit = { components = {}, building = {} }
		ai:updateMovement()
		ai.unit = { components = { BuildingTetherComp = true }, building = nil }
		ai:updateMovement()
		ai.unit = { components = { BuildingTetherComp = true }, building = { items = nil } }
		ai:updateMovement()
		assert.equal(ai.unloadTarget, nil)
	end,

	["CargoAI sorts by fewest items, then the nearest"] = function()
		local function point(total: number, dst: number): any
			return {
				items = {
					total = function(): number
						return total
					end,
				},
				dst2 = function(): number
					return dst
				end,
			}
		end
		local a, b, c = point(5, 1), point(2, 9), point(2, 4)
		local points = Seq.with(a, b, c)
		local ai = CargoAI.new() :: any
		ai.unit = {}
		ai:sortTargets(points)
		assert.equal(points:get(0), c)
		assert.equal(points:get(1), b)
		assert.equal(points:get(2), a)
	end,

	["RtsAI makes a core's unit while the team has fewer than cores, every seven seconds"] = function()
		local spawn = Fx.spawn
		local made: { any } = {}
		local effects: { any } = {}
		local cores = Seq.new()
		local count, spawns = 0, true
		local team: any = {}
		local unitType = {
			create = function(_: any, of: any): any
				assert.equal(of, team)
				local unit: any = { added = false }
				unit.set = function(_: any, at: any)
					unit.at = at
				end
				unit.add = function()
					unit.added = true
				end
				table.insert(made, unit)
				return unit
			end,
		}
		cores:add({ block = { unitType = unitType } })
		cores:add({ block = { unitType = unitType } })
		team.rules = function(): any
			return { aiCoreSpawn = spawns }
		end
		local data: any = {
			team = team,
			cores = cores,
			hasCore = function(): boolean
				return cores.size > 0
			end,
			core = function(): any
				return cores:first()
			end,
			countType = function(_: any, of: any): number
				assert.equal(of, unitType)
				return count
			end,
		}
		local before = Time.getInternalTime()
		local ok, err = pcall(function()
			Fx.spawn = {
				at = function(_: any, unit: any)
					table.insert(effects, unit)
				end,
			} :: any
			Mathf.rand:setSeed(3)
			Time.setInternalTime(1000)
			local ai = RtsAI.new(data)
			spawns = false
			ai:checkBuilding()
			assert.equal(#made, 0)
			spawns = true
			ai:checkBuilding()
			assert.equal(#made, 1)
			assert.equal(made[1].added, true)
			assert.truthy(cores:contains(made[1].at))
			assert.equal(effects[1], made[1])
			-- not again yet
			Time.setInternalTime(1000 + 60 * 7 - 1)
			ai:checkBuilding()
			assert.equal(#made, 1)
			Time.setInternalTime(1000 + 60 * 7)
			ai:checkBuilding()
			assert.equal(#made, 2)
			-- as many as cores
			count = 2
			Time.setInternalTime(1000 + 60 * 14)
			ai:checkBuilding()
			assert.equal(#made, 2)
		end)
		Fx.spawn = spawn
		Time.setInternalTime(before)
		assert.truthy(ok, tostring(err))
	end,
}
