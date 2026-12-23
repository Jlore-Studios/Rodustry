--!strict
-- Rodustry: original file (GPL-3.0).
-- UnitStance (src/core/ai/UnitStance.luau): its constructors and defaults, the stances loadAll builds, how init turns
-- the incompatibility lists into bits both ways, which commands each is compatible with, loadAfterMods, its icon and
-- its key binding. Their values after init are the content check's (tests/ContentParity.spec.luau).

local assert = require("../../assert")
local Binding = require("../../../src/core/input/Binding")
local ContentType = require("../../../src/core/ctype/ContentType")
local Icon = require("../../../src/core/gen/Icon") :: any
local Item = require("../../../src/core/type/Item")
local ItemUnitStance = require("../../../src/core/ai/ItemUnitStance")
local Items = require("../../../src/core/content/Items")
local Core: any = require("../../../src/core/arc/Core")
local KeyBind: any = require("../../../src/core/arc/input/KeyBind")
local Settings: any = require("../../../src/core/arc/Settings")
local keep = require("../../keep")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local UnitCommand = require("../../../src/core/ai/UnitCommand")
local UnitStance = require("../../../src/core/ai/UnitStance")
local Vars = require("../../../src/core/Vars")
local stances = require("../../../src/core/content/data/unitStance")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local NAMES = {
	{ "stop", "stop" },
	{ "holdFire", "holdfire" },
	{ "pursueTarget", "pursuetarget" },
	{ "patrol", "patrol" },
	{ "ram", "ram" },
	{ "boost", "boost" },
	{ "holdPosition", "holdposition" },
	{ "mineAuto", "mineauto" },
}

return {
	["a stance starts with upstream's defaults, and toggles unless told not to"] = function()
		Vars.init()
		local key = { name = "a_key" }
		local stance = UnitStance.new("probe", "cancel", key)
		assert.equal(stance.name, "probe")
		assert.equal(stance.icon, "cancel")
		assert.equal(stance.keybind, key)
		assert.equal(stance.toggle, true)
		assert.equal(stance.incompatibleCommands.size, 0)
		assert.equal(stance.incompatibleStances.size, 0)
		assert.equal(stance.incompatibleStanceBits:isEmpty(), true)
		assert.equal(stance.incompatibleCommandBits:isEmpty(), true)
		assert.equal(stance.incompatibleStanceBits:numBits(), 64, "Bits(32): one long")
		assert.equal(UnitStance.new("once", "none", nil, false).toggle, false)
		assert.equal(Vars.content:getByName(ContentType.unitStance, "once").toggle, false)
	end,

	["it says what it is"] = function()
		Vars.init()
		local stance = UnitStance.new("probe", "cancel", nil)
		assert.equal(stance:toString(), "UnitStance:probe")
		assert.equal(stance:getContentType(), ContentType.unitStance)
		assert.truthy(UnitStance.instanceOf(stance))
		assert.equal(UnitStance.instanceOf(UnitCommand.new("move", "right")), false)
		assert.equal(UnitStance.instanceOf(nil), false)
	end,

	["init makes stances incompatible both ways, skips itself, and marks its commands"] = function()
		Vars.init()
		local moveTo = UnitCommand.new("moveTo", "right")
		local fix = UnitCommand.new("fix", "hammer")
		local a = UnitStance.new("a", "none", nil)
		local b = UnitStance.new("b", "none", nil)
		local c = UnitStance.new("c", "none", nil)
		a.incompatibleStances:add(a):add(c)
		a.incompatibleCommands:add(fix)
		a:init()
		assert.equal(a.incompatibleStanceBits:get(a.id), false, "not itself")
		assert.equal(a.incompatibleStanceBits:get(c.id), true)
		assert.equal(c.incompatibleStanceBits:get(a.id), true, "both ways")
		assert.equal(b.incompatibleStanceBits:isEmpty(), true)
		assert.equal(c.incompatibleCommandBits:isEmpty(), true, "commands only one way")
		assert.equal(a:isCompatible(fix), false)
		assert.equal(a:isCompatible(moveTo), true)
		assert.equal(a:isCompatible(nil), true, "no command")
		assert.equal(c:isCompatible(fix), true)
	end,

	["loadAll builds upstream's stances, in its order, each its static, then one for each item"] = function()
		build()
		local all = Vars.content:getBy(ContentType.unitStance)
		local items = Vars.content:items()
		assert.equal(all.size, #NAMES + items.size)
		for i, pair in NAMES do
			local stance = UnitStance[pair[1]]
			assert.equal(stance, all:get(i - 1), pair[1])
			assert.equal(stance.id, i - 1)
			assert.equal(stance.name, pair[2])
		end
		for i = 0, items.size - 1 do
			local stance = all:get(#NAMES + i)
			assert.truthy(ItemUnitStance.instanceOf(stance))
			assert.equal(stance.item, items:get(i))
		end
		assert.equal(UnitStance.stop.toggle, false)
		assert.equal(UnitStance.mineAuto.toggle, false)
		assert.equal(UnitStance.mineAuto.keybind, nil)
		assert.equal(UnitStance.patrol.icon, "refresh")
	end,

	["the base stances are compatible with the commands upstream's are"] = function()
		build()
		local repair, assist, rebuild = UnitCommand.repairCommand, UnitCommand.assistCommand, UnitCommand.rebuildCommand
		for _, command in { repair, assist, rebuild } do
			assert.equal(UnitStance.patrol:isCompatible(command), false)
			assert.equal(UnitStance.boost:isCompatible(command), false)
			assert.equal(UnitStance.ram:isCompatible(command), true)
		end
		assert.equal(UnitStance.boost:isCompatible(UnitCommand.enterPayloadCommand), false)
		assert.equal(UnitStance.patrol:isCompatible(UnitCommand.enterPayloadCommand), true)
		assert.equal(UnitStance.patrol:isCompatible(UnitCommand.moveCommand), true)
		assert.equal(UnitStance.stop:isCompatible(UnitCommand.mineCommand), true)
	end,

	["mining by hand and mining an item exclude each other"] = function()
		build()
		local copper = ItemUnitStance.getByItem(Items.copper)
		for _, stance in ItemUnitStance.all() do
			assert.equal(UnitStance.mineAuto.incompatibleStanceBits:get(stance.id), true, stance.name)
			assert.equal(stance.incompatibleStanceBits:get(UnitStance.mineAuto.id), true, stance.name)
		end
		assert.equal(copper.incompatibleStanceBits:get(ItemUnitStance.getByItem(Items.lead).id), false)
		assert.equal(UnitStance.mineAuto.incompatibleStanceBits:get(UnitStance.stop.id), false)
	end,

	["loadAfterMods gives a stance to each item without one, and only those"] = function()
		build()
		local count = Vars.content:getBy(ContentType.unitStance).size
		UnitStance.loadAfterMods()
		assert.equal(Vars.content:getBy(ContentType.unitStance).size, count, "the base items have theirs")
		local ore = Item.new("ore")
		UnitStance.loadAfterMods()
		local stance = ItemUnitStance.getByItem(ore)
		assert.truthy(stance ~= nil)
		assert.equal(stance.name, "item-ore")
		assert.equal(stance.id, count)
		UnitStance.loadAfterMods()
		assert.equal(Vars.content:getBy(ContentType.unitStance).size, count + 1)
	end,

	["its icon is the drawable of its icon's name, and cancel's for a name that is none's"] = keep({ Core, Icon }, {
		test = function()
			Vars.init()
			local right: any, cancel: any = { "right" }, { "cancel" }
			Icon.icons = ObjectMap.new()
			Icon.icons:put("right", right)
			Icon.cancel = cancel
			local stance = UnitStance.new("probe", "right", nil)
			assert.equal(stance:getIcon(), right)
			stance.icon = "nothing's"
			assert.equal(stance:getIcon(), cancel)
			stance:init()
		end,
	}).test,

	["upstream's keybinds are Binding's, once there are settings"] = keep({ Core }, {
		test = function()
			Core.settings = Settings.new()
			build()
			local bound = {
				stop = "cancelOrders",
				holdFire = "unitStanceHoldFire",
				pursueTarget = "unitStancePursueTarget",
				patrol = "unitStancePatrol",
				ram = "unitStanceRam",
				boost = "unitStanceBoost",
				holdPosition = "unitStanceHoldPosition",
			}
			for name, key in bound do
				assert.equal(UnitStance[name].keybind, (Binding :: any)[key], name)
			end
			for _, stance in Vars.content:unitStances() do
				local key = stance.keybind
				assert.equal(key == nil or KeyBind.instanceOf(key), true, stance.name)
			end
		end,
	}).test,
	["its icon's drawable is the interface's by that name, or the cancel one"] = function()
		Vars.init()
		local stance = UnitStance.new("probe", "cancel", nil)
		local cancel, other = {}, {}
		Icon.cancel = cancel
		assert.truthy(stance:getIcon() == cancel, "none by that name")
		Icon.icons:put(stance.icon, other)
		assert.truthy(stance:getIcon() == other)
		Icon.unload()
		Icon.cancel = nil
		stance:init()
	end,

	["its icon is Icon's, or its cross"] = function()
		Vars.init()
		local icons, cancel = Icon.icons, Icon.cancel
		Icon.icons, Icon.cancel = ObjectMap.new(), {}
		local drawable = {}
		Icon.icons:put("hammer", drawable)
		local stance = UnitStance.new("probe", "hammer", nil)
		local known = stance:getIcon()
		stance.icon = "nope"
		local unknown = stance:getIcon()
		local cross = Icon.cancel
		Icon.icons, Icon.cancel = icons, cancel
		assert.equal(known, drawable)
		assert.equal(unknown, cross)
		stance:init()
	end,

	["its key binding is Binding's, which holds what the dump has"] = function()
		build()
		local bound = {
			{ "stop", "cancelOrders" },
			{ "holdFire", "unitStanceHoldFire" },
			{ "pursueTarget", "unitStancePursueTarget" },
			{ "patrol", "unitStancePatrol" },
			{ "ram", "unitStanceRam" },
			{ "boost", "unitStanceBoost" },
			{ "holdPosition", "unitStanceHoldPosition" },
		}
		for _, pair in bound do
			local keybind = (UnitStance :: any)[pair[1]].keybind
			assert.equal(keybind, (Binding :: any)[pair[2]], pair[1])
			assert.equal(
				keybind.defaultValue,
				KeyCode.unset,
				`{pair[1]}'s default, which the dump's copy must not replace`
			)
			local dumped
			for _, entry in (stances :: any).entries do
				if entry.keybind ~= nil and entry.keybind.name == keybind.name then
					dumped = entry
				end
			end
			assert.equal(dumped.name, (UnitStance :: any)[pair[1]].name, pair[2])
		end
	end,
}
