--!strict
-- Rodustry: original file (GPL-3.0).
-- UnitCommand (src/core/ai/UnitCommand.luau): its constructors and defaults, the commands loadAll builds and the
-- controllers it gives them, its icon and its key binding. Their values after init are the content check's
-- (tests/ContentParity.spec.luau).

local assert = require("../../assert")
local Binding = require("../../../src/core/input/Binding")
local BuilderAI = require("../../../src/core/ai/types/BuilderAI")
local ContentType = require("../../../src/core/ctype/ContentType")
local Icon = require("../../../src/core/gen/Icon") :: any
local MinerAI = require("../../../src/core/ai/types/MinerAI")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local RepairAI = require("../../../src/core/ai/types/RepairAI")
local Core: any = require("../../../src/core/arc/Core")
local KeyBind: any = require("../../../src/core/arc/input/KeyBind")
local Settings: any = require("../../../src/core/arc/Settings")
local keep = require("../../keep")
local UnitCommand = require("../../../src/core/ai/UnitCommand")
local UnitStance = require("../../../src/core/ai/UnitStance")
local Vars = require("../../../src/core/Vars")
local commands = require("../../../src/core/content/data/unitCommand")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

local NAMES = {
	{ "moveCommand", "move" },
	{ "repairCommand", "repair" },
	{ "rebuildCommand", "rebuild" },
	{ "assistCommand", "assist" },
	{ "mineCommand", "mine" },
	{ "enterPayloadCommand", "enterPayload" },
	{ "loadUnitsCommand", "loadUnits" },
	{ "loadBlocksCommand", "loadBlocks" },
	{ "unloadPayloadCommand", "unloadPayload" },
	{ "loopPayloadCommand", "loopPayload" },
}

return {
	["a command starts with upstream's defaults, and no controller is one that gives none"] = function()
		Vars.init()
		local command = UnitCommand.new("probe", "right")
		assert.equal(command.name, "probe")
		assert.equal(command.icon, "right")
		assert.equal(command.id, 0)
		assert.equal(command.switchToMove, true)
		assert.equal(command.drawTarget, false)
		assert.equal(command.resetTarget, true)
		assert.equal(command.snapToBuilding, false)
		assert.equal(command.exactArrival, false)
		assert.equal(command.refreshOnSelect, false)
		assert.equal(command.keybind, nil)
		assert.equal(command.extraStances.size, 0)
		assert.equal(type(command.controller), "function")
		assert.equal(command.controller({}), nil)
		assert.equal(Vars.content:getByName(ContentType.unitCommand, "probe"), command)
	end,

	["UnitCommand(name, icon, controller) and (name, icon, keybind, controller) take what they're given"] = function()
		Vars.init()
		local ai = {}
		local controller = function(_u: any): any
			return ai
		end
		local key = { name = "a_key" }
		local plain = UnitCommand.new("plain", "up", controller)
		assert.equal(plain.controller, controller)
		assert.equal(plain.keybind, nil)
		local keyed = UnitCommand.new("keyed", "up", key, controller)
		assert.equal(keyed.keybind, key)
		assert.equal(keyed.controller, controller)
		assert.equal(keyed.controller({}), ai)
		local keyOnly = UnitCommand.new("keyOnly", "up", key, nil)
		assert.equal(keyOnly.keybind, key)
		assert.equal(keyOnly.controller({}), nil, "no controller")
		local noKey = UnitCommand.new("noKey", "up", nil, controller)
		assert.equal(noKey.keybind, nil)
		assert.equal(noKey.controller, controller)
	end,

	["it says what it is"] = function()
		Vars.init()
		local command = UnitCommand.new("probe", "right")
		assert.equal(command:toString(), "UnitCommand:probe")
		assert.equal(command:getContentType(), ContentType.unitCommand)
		assert.truthy(UnitCommand.instanceOf(command))
		assert.equal(UnitCommand.instanceOf({}), false)
		assert.equal(UnitCommand.instanceOf(nil), false)
	end,

	["loadAll builds upstream's commands, in its order, each its static"] = function()
		build()
		local all = Vars.content:getBy(ContentType.unitCommand)
		assert.equal(all.size, #NAMES)
		for i, pair in NAMES do
			local command = UnitCommand[pair[1]]
			assert.equal(command, all:get(i - 1), pair[1])
			assert.equal(command.id, i - 1)
			assert.equal(command.name, pair[2])
			assert.truthy(UnitCommand.instanceOf(command))
		end
		assert.equal(UnitCommand.moveCommand.drawTarget, true)
		assert.equal(UnitCommand.moveCommand.resetTarget, false)
		assert.equal(UnitCommand.loadBlocksCommand.exactArrival, true)
		assert.equal(UnitCommand.enterPayloadCommand.snapToBuilding, true)
		assert.equal(UnitCommand.mineCommand.refreshOnSelect, true)
		assert.equal(UnitCommand.mineCommand.icon, "production")
		assert.equal(UnitCommand.moveCommand.keybind.name, "unit_command_move", "the dump's keybind")
	end,

	["the builders' commands offer holding position as well"] = function()
		build()
		for _, command in { UnitCommand.repairCommand, UnitCommand.assistCommand, UnitCommand.rebuildCommand } do
			assert.equal(command.extraStances.size, 1)
			assert.equal(command.extraStances:get(0), UnitStance.holdPosition)
		end
		assert.equal(UnitCommand.moveCommand.extraStances.size, 0)
	end,

	["the commands with no AI of their own give none; the rest give theirs"] = function()
		build()
		for _, name in
			{
				"moveCommand",
				"enterPayloadCommand",
				"loadUnitsCommand",
				"loadBlocksCommand",
				"unloadPayloadCommand",
				"loopPayloadCommand",
			}
		do
			assert.equal(UnitCommand[name].controller({}), nil, name)
		end
		local ais =
			{ repairCommand = RepairAI, rebuildCommand = BuilderAI, assistCommand = BuilderAI, mineCommand = MinerAI }
		for name, class in ais do
			local ai = UnitCommand[name].controller({})
			assert.equal(getmetatable(ai), class, name)
			assert.equal(UnitCommand[name].controller({}) ~= ai, true, `{name} makes one per unit`)
			assert.equal(ai.onlyAssist, if class == BuilderAI then name == "assistCommand" else nil, name)
		end
	end,

	["its icon is the drawable of its icon's name, and cancel's for a name that is none's"] = keep({ Core, Icon }, {
		test = function()
			Vars.init()
			local right: any, cancel: any = { "right" }, { "cancel" }
			Icon.icons = ObjectMap.new()
			Icon.icons:put("right", right)
			Icon.cancel = cancel
			local command = UnitCommand.new("probe", "right")
			assert.equal(command:getIcon(), right)
			command.icon = "nothing's"
			assert.equal(command:getIcon(), cancel)
			command:init()
		end,
	}).test,

	["upstream's keybinds are Binding's, once there are settings"] = keep({ Core }, {
		test = function()
			Core.settings = Settings.new()
			build()
			local bound = {
				moveCommand = "unitCommandMove",
				repairCommand = "unitCommandRepair",
				rebuildCommand = "unitCommandRebuild",
				assistCommand = "unitCommandAssist",
				mineCommand = "unitCommandMine",
				enterPayloadCommand = "unitCommandEnterPayload",
				loadUnitsCommand = "unitCommandLoadUnits",
				loadBlocksCommand = "unitCommandLoadBlocks",
				unloadPayloadCommand = "unitCommandUnloadPayload",
				loopPayloadCommand = "unitCommandLoopPayload",
			}
			for name, key in bound do
				assert.equal(UnitCommand[name].keybind, (Binding :: any)[key], name)
			end
			for _, command in Vars.content:unitCommands() do
				local key = command.keybind
				assert.equal(key == nil or KeyBind.instanceOf(key), true, command.name)
			end
		end,
	}).test,
	["its icon's drawable is the interface's by that name, or the cancel one"] = function()
		Vars.init()
		local command = UnitCommand.new("probe", "right")
		local cancel, other = {}, {}
		Icon.cancel = cancel
		assert.truthy(command:getIcon() == cancel, "none by that name")
		Icon.icons:put(command.icon, other)
		assert.truthy(command:getIcon() == other)
		Icon.unload()
		Icon.cancel = nil
		command:init()
	end,

	["its icon is Icon's, or its cross"] = function()
		Vars.init()
		local icons, cancel = Icon.icons, Icon.cancel
		Icon.icons, Icon.cancel = ObjectMap.new(), {}
		local drawable = {}
		Icon.icons:put("hammer", drawable)
		local command = UnitCommand.new("probe", "hammer", nil)
		local known = command:getIcon()
		command.icon = "nope"
		local unknown = command:getIcon()
		local cross = Icon.cancel
		Icon.icons, Icon.cancel = icons, cancel
		assert.equal(known, drawable)
		assert.equal(unknown, cross)
		command:init()
	end,

	["its key binding is Binding's, which holds what the dump has"] = function()
		build()
		local bound = {
			{ "moveCommand", "unitCommandMove" },
			{ "repairCommand", "unitCommandRepair" },
			{ "rebuildCommand", "unitCommandRebuild" },
			{ "assistCommand", "unitCommandAssist" },
			{ "mineCommand", "unitCommandMine" },
			{ "enterPayloadCommand", "unitCommandEnterPayload" },
			{ "loadUnitsCommand", "unitCommandLoadUnits" },
			{ "loadBlocksCommand", "unitCommandLoadBlocks" },
			{ "unloadPayloadCommand", "unitCommandUnloadPayload" },
			{ "loopPayloadCommand", "unitCommandLoopPayload" },
		}
		for _, pair in bound do
			local keybind = (UnitCommand :: any)[pair[1]].keybind
			assert.equal(keybind, (Binding :: any)[pair[2]], pair[1])
			assert.equal(
				keybind.defaultValue,
				KeyCode.unset,
				`{pair[1]}'s default, which the dump's copy must not replace`
			)
			local dumped
			for _, entry in (commands :: any).entries do
				if entry.keybind ~= nil and entry.keybind.name == keybind.name then
					dumped = entry
				end
			end
			assert.equal(dumped.name, (UnitCommand :: any)[pair[1]].name, pair[2])
		end
	end,
}
