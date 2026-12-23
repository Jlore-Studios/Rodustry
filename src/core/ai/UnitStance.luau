--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/UnitStance.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the stances are data, made by ContentData.

-- A stance an RTS-controlled unit holds alongside its command: hold fire, patrol, mine an item.
--
-- loadAll() has ContentData build the stances from the content dump (src/core/content/data/unitStance.luau), which
-- sets the statics below, upstream's names (UnitStance.stop), as it goes; each is nil until loadAll() runs. The stances
-- of the items, ItemUnitStance's, are among the dump's entries: ContentData makes each from its item, as upstream's
-- loop over the items does. The keybinds are Binding's.
local Binding = require("../input/Binding") :: any
local Bits = require("../arc/struct/Bits")
local ContentData = require("../content/ContentData")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local Iconc = require("../gen/Iconc")
local MappableContent = require("../ctype/MappableContent")
local Seq = require("../arc/struct/Seq")
local UnitCommand = require("./UnitCommand")
local Vars = require("../Vars")

local UnitStance = setmetatable({}, MappableContent)
UnitStance.__index = UnitStance

export type UnitStance = any

UnitStance.stop = nil :: any
UnitStance.holdFire = nil :: any
UnitStance.pursueTarget = nil :: any
UnitStance.patrol = nil :: any
UnitStance.ram = nil :: any
UnitStance.boost = nil :: any
UnitStance.holdPosition = nil :: any
UnitStance.mineAuto = nil :: any

-- UnitStance(name, icon, keybind, toggle), and UnitStance(name, icon, keybind), which toggles.
function UnitStance.construct(self: UnitStance, name: string, icon: string?, keybind: any?, toggle: boolean?)
	MappableContent.construct(self, name)
	-- Name of UI icon (from Icon class).
	self.icon = nil
	-- Key to press for this stance.
	self.keybind = nil
	-- Commands that are mutually exclusive to this stance. This is used for convenience, for writing only!
	self.incompatibleCommands = Seq.new()
	-- Stances that are mutually exclusive to this stance. This is used for convenience, for writing only!
	self.incompatibleStances = Seq.new()
	-- If true, this stance can be toggled on or off.
	self.toggle = true
	-- Incompatible stances as a bitset for easier operations. This is where incompatibility is actually stored.
	self.incompatibleStanceBits = Bits.new(32)
	self.incompatibleCommandBits = Bits.new(32)

	-- The constructor's body.
	self.icon = icon
	self.keybind = keybind
	self.toggle = if toggle == nil then true else toggle
end

function UnitStance.new(name: string, icon: string?, keybind: any?, toggle: boolean?): UnitStance
	local self = setmetatable({}, UnitStance)
	UnitStance.construct(self, name, icon, keybind, toggle)
	return self
end

function UnitStance.init(self: UnitStance)
	MappableContent.init(self)

	for _, stance in self.incompatibleStances do
		if stance == self then
			continue
		end
		self.incompatibleStanceBits:set(stance.id)
		stance.incompatibleStanceBits:set(self.id)
	end

	for _, command in self.incompatibleCommands do
		self.incompatibleCommandBits:set(command.id)
	end
end

function UnitStance.isCompatible(self: UnitStance, other: any?): boolean
	return other == nil or not self.incompatibleCommandBits:get((other :: any).id)
end

function UnitStance.localized(self: UnitStance): string
	return Core.bundle:get("stance." .. self.name)
end

function UnitStance.getIcon(self: UnitStance): any
	return Icon.icons:get(self.icon, Icon.cancel)
end

-- The icon font's character: Java's char, as its code.
function UnitStance.getEmoji(self: UnitStance): number
	return Iconc.codes[self.icon] or Iconc.codes.cancel
end

function UnitStance.getContentType(_self: UnitStance): any
	return ContentType.unitStance
end

function UnitStance.toString(self: UnitStance): string
	return "UnitStance:" .. self.name
end

function UnitStance.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitStance then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- (ItemUnitStance extends this class, so it's required here, on first use.)
local function itemUnitStance(): any
	return (require :: any)("./ItemUnitStance")
end

function UnitStance.loadAll()
	itemUnitStance().clear()
	ContentData.load("unitStance", "UnitStance", UnitStance :: any)

	-- The dump keeps what each key binding holds: the object is Binding's.
	UnitStance.stop.keybind = Binding.cancelOrders
	UnitStance.holdFire.keybind = Binding.unitStanceHoldFire
	UnitStance.pursueTarget.keybind = Binding.unitStancePursueTarget
	UnitStance.patrol.keybind = Binding.unitStancePatrol
	UnitStance.ram.keybind = Binding.unitStanceRam
	UnitStance.boost.keybind = Binding.unitStanceBoost
	UnitStance.holdPosition.keybind = Binding.unitStanceHoldPosition

	Seq.with(UnitCommand.repairCommand, UnitCommand.assistCommand, UnitCommand.rebuildCommand):each(function(c: any)
		c.extraStances:add(UnitStance.holdPosition)
	end)
end

function UnitStance.loadAfterMods()
	local ItemUnitStance = itemUnitStance()
	-- load stances for mod items
	for _, item in Vars.content:items() do
		if ItemUnitStance.getByItem(item) == nil then
			ItemUnitStance.new(item)
		end
	end
end

return UnitStance
