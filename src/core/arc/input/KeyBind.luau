--!strict
-- Rodustry: derived from Arc arc-core/src/arc/input/KeyBind.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A key binding: a KeyCode or an Axis by name, which the player can change and Core.settings keeps.
--
-- KeybindValue, Java's interface for an Axis or a KeyCode, has no methods, so it's only a type here.
local Core = require("../Core")
local KeyCode = require("./KeyCode")
local Seq = require("../struct/Seq")

type KeyCode = KeyCode.KeyCode

-- Represents an Axis or a KeyCode.
export type KeybindValue = any

local Axis = {}
Axis.__index = Axis

export type Axis = any

-- Axis.new(key), for axis-type keys only, or Axis.new(min, max), for keyboards/mice, or multiple buttons on a
-- controller. min, max and key can each be nil.
function Axis.new(a: KeyCode, b: KeyCode?): Axis
	local self = setmetatable({ min = nil, max = nil, key = nil } :: any, Axis)
	if b == nil then
		self.key = a
	else
		self.min = a
		self.max = b
	end
	return self
end

function Axis.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Axis
end

function Axis.equals(self: Axis, o: any): boolean
	if rawequal(self, o) then
		return true
	end
	if not Axis.instanceOf(o) then
		return false
	end

	return self.min == o.min and self.max == o.max and self.key == o.key
end

local KeyBind = {}
KeyBind.__index = KeyBind

export type KeyBind = any

KeyBind.Axis = Axis
KeyBind.all = Seq.new()

function KeyBind.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == KeyBind
end

function KeyBind.new(name: string, defaultValue: KeybindValue, category: string?): KeyBind
	local self: any = setmetatable({
		name = name,
		defaultValue = defaultValue,
		category = category,
		value = if Axis.instanceOf(defaultValue) then defaultValue else Axis.new(defaultValue),
	}, KeyBind)

	KeyBind.all:add(self)

	self:load()
	return self
end

-- Registers a new key binding.
-- name: Unique name of the keybind.
-- defaultValue: The default value for this key; can be an Axis or a KeyCode.
-- category: Name of the category in the list of keybinds. This should be your mod name. In a bundle, it uses the key
-- `category.{name}.name`. Without one, it's not for use in mods.
function KeyBind.add(name: string, defaultValue: KeybindValue, category: string?): KeyBind
	return KeyBind.new(name, defaultValue, category)
end

function KeyBind.resetAll()
	for _, def in KeyBind.all do
		def:resetToDefault()
	end
end

-- Saves this keybind to Settings. Call after modifying the value.
function KeyBind.save(self: KeyBind)
	local settings = Core.settings
	local value = self.value
	local name = self:settingsKey()
	settings:put(name .. "-single", value.key ~= nil)

	if value.key ~= nil then
		settings:putInt(name .. "-key", value.key.ordinal)
	else
		settings:putInt(name .. "-min", value.min.ordinal)
		settings:putInt(name .. "-max", value.max.ordinal)
	end
end

-- Loads this keybind from settings. Calling this manually should not be necessary in most cases.
function KeyBind.load(self: KeyBind)
	local settings = Core.settings
	if settings == nil then
		return --headless usage
	end

	local loaded: Axis?
	local name = self:settingsKey()
	if settings:getBool(name .. "-single", true) then
		local ordinal = settings:getInt(name .. "-key", -1)
		loaded = if ordinal < 0 then nil else Axis.new(KeyCode.byOrdinal(ordinal))
	else
		local min = KeyCode.byOrdinal(settings:getInt(name .. "-min", KeyCode.unset.ordinal))
		local max = KeyCode.byOrdinal(settings:getInt(name .. "-max", KeyCode.unset.ordinal))
		loaded = if min == KeyCode.unset or max == KeyCode.unset then nil else Axis.new(min, max)
	end

	if loaded ~= nil then
		self.value = loaded
	end
end

function KeyBind.resetToDefault(self: KeyBind)
	local settings = Core.settings
	local name = self:settingsKey()
	settings:remove(name .. "-single")
	settings:remove(name .. "-key")
	settings:remove(name .. "-min")
	settings:remove(name .. "-max")

	local defaultValue = self.defaultValue
	if Axis.instanceOf(defaultValue) then
		if defaultValue.min == nil then
			self.value = Axis.new(defaultValue.key)
		else
			self.value = Axis.new(defaultValue.min, defaultValue.max)
		end
	else
		self.value = Axis.new(defaultValue)
	end
end

function KeyBind.unset(self: KeyBind)
	self.value = Axis.new(KeyCode.unset)
end

function KeyBind.isDefault(self: KeyBind): boolean
	local defaultValue, value = self.defaultValue, self.value
	if Axis.instanceOf(defaultValue) then
		if defaultValue.min == nil then
			return defaultValue.key == value.key
		else
			return defaultValue.max == value.max and defaultValue.min == value.min
		end
	else
		return defaultValue == value.key
	end
end

function KeyBind.isUnset(self: KeyBind): boolean
	return self.value.key == KeyCode.unset
end

function KeyBind.settingsKey(self: KeyBind): string
	return "keybind-default-keyboard-" .. self.name
end

return KeyBind
