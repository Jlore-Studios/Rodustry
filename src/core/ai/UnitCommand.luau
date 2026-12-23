--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/UnitCommand.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the commands are data, made by ContentData.

-- Defines a pattern of behavior that an RTS-controlled unit should follow. Shows up in the command UI.
--
-- loadAll() has ContentData build the commands from the content dump (src/core/content/data/unitCommand.luau), which
-- sets the statics below, upstream's names (UnitCommand.moveCommand), as it goes, and then gives each command upstream's
-- controller. Each static is nil until loadAll() runs. The keybinds are Binding's.
--
-- UnitCommand(name, icon, controller) and UnitCommand(name, icon, keybind, controller) are one constructor, told apart
-- by its third argument: a function is the controller; anything else is the keybind, and the controller follows it.
local Binding = require("../input/Binding") :: any
local ContentData = require("../content/ContentData")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local Iconc = require("../gen/Iconc")
local MappableContent = require("../ctype/MappableContent")
local Seq = require("../arc/struct/Seq")

local UnitCommand = setmetatable({}, MappableContent)
UnitCommand.__index = UnitCommand

export type UnitCommand = any

UnitCommand.moveCommand = nil :: any
UnitCommand.repairCommand = nil :: any
UnitCommand.rebuildCommand = nil :: any
UnitCommand.assistCommand = nil :: any
UnitCommand.mineCommand = nil :: any
UnitCommand.enterPayloadCommand = nil :: any
UnitCommand.loadUnitsCommand = nil :: any
UnitCommand.loadBlocksCommand = nil :: any
UnitCommand.unloadPayloadCommand = nil :: any
UnitCommand.loopPayloadCommand = nil :: any

-- The default behavior: no controller of the command's own.
local function noController(_u: any): any
	return nil
end

function UnitCommand.construct(self: UnitCommand, name: string, icon: string?, keybind: any?, controller: any?)
	if type(keybind) == "function" then
		keybind, controller = nil, keybind
	end
	MappableContent.construct(self, name)
	-- If true, this unit will automatically switch away to the move command when given a position.
	self.switchToMove = true
	-- Whether to draw the movement/attack target.
	self.drawTarget = false
	-- Whether to reset targets when switching to or from this command.
	self.resetTarget = true
	-- Whether to snap the command destination to ally buildings.
	self.snapToBuilding = false
	-- If true, the unit will arrive at this command's exact endpoint.
	self.exactArrival = false
	-- If true, this command refreshes the list of stances when selected TODO: do not use, this will likely be removed
	-- later!
	self.refreshOnSelect = false
	-- Key to press for this command.
	self.keybind = nil
	-- Extra stances that are available when this command is selected. These ignore incompatibleStances.
	self.extraStances = Seq.new()

	-- The constructor's body. Name of UI icon (from Icon class).
	self.icon = icon
	-- Controller that this unit will use when this command is used. Return null for "default" behavior.
	self.controller = if controller == nil then noController else controller
	self.keybind = keybind
end

function UnitCommand.new(name: string, icon: string?, keybind: any?, controller: any?): UnitCommand
	local self = setmetatable({}, UnitCommand)
	UnitCommand.construct(self, name, icon, keybind, controller)
	return self
end

function UnitCommand.localized(self: UnitCommand): string
	return Core.bundle:get("command." .. self.name)
end

function UnitCommand.getIcon(self: UnitCommand): any
	return Icon.icons:get(self.icon, Icon.cancel)
end

-- The icon font's character: Java's char, as its code.
function UnitCommand.getEmoji(self: UnitCommand): number
	return Iconc.codes[self.icon] or Iconc.codes.cancel
end

function UnitCommand.getContentType(_self: UnitCommand): any
	return ContentType.unitCommand
end

function UnitCommand.toString(self: UnitCommand): string
	return "UnitCommand:" .. self.name
end

function UnitCommand.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitCommand then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

function UnitCommand.loadAll()
	ContentData.load("unitCommand", "UnitCommand", UnitCommand :: any)

	-- The dump keeps what each key binding holds: the object is Binding's.
	UnitCommand.moveCommand.keybind = Binding.unitCommandMove
	UnitCommand.repairCommand.keybind = Binding.unitCommandRepair
	UnitCommand.rebuildCommand.keybind = Binding.unitCommandRebuild
	UnitCommand.assistCommand.keybind = Binding.unitCommandAssist
	UnitCommand.mineCommand.keybind = Binding.unitCommandMine
	UnitCommand.enterPayloadCommand.keybind = Binding.unitCommandEnterPayload
	UnitCommand.loadUnitsCommand.keybind = Binding.unitCommandLoadUnits
	UnitCommand.loadBlocksCommand.keybind = Binding.unitCommandLoadBlocks
	UnitCommand.unloadPayloadCommand.keybind = Binding.unitCommandUnloadPayload
	UnitCommand.loopPayloadCommand.keybind = Binding.unitCommandLoopPayload

	-- The controllers upstream's constructors take; the dump keeps only that each is a lambda. The rest have none.
	-- Their modules require this one's, so each is required on first use.
	UnitCommand.repairCommand.controller = function(_u: any): any
		return (require :: any)("./types/RepairAI").new()
	end
	UnitCommand.rebuildCommand.controller = function(_u: any): any
		return (require :: any)("./types/BuilderAI").new()
	end
	UnitCommand.assistCommand.controller = function(_u: any): any
		local ai = (require :: any)("./types/BuilderAI").new()
		ai.onlyAssist = true
		return ai
	end
	UnitCommand.mineCommand.controller = function(_u: any): any
		return (require :: any)("./types/MinerAI").new()
	end
end

return UnitCommand
