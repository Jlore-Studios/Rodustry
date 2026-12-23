--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/IntFormat.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the StringBuilder it kept is a string.

-- A low-garbage way to format bundle strings.
--
-- get(value) and get(value1, value2) are one method. After an error in the string's format the text is empty, as Java's is.
local Core = require("../arc/Core")

local MIN_VALUE = -2147483648

local IntFormat = {}
IntFormat.__index = IntFormat

export type IntFormat = any

local function decimal(value: number): string
	return string.format("%d", value)
end

-- text is a key of the bundle. converter writes the one value of get(value).
function IntFormat.new(text: string, converter: ((number) -> string)?): IntFormat
	return setmetatable({
		builder = "",
		text = text,
		lastValue = MIN_VALUE,
		lastValue2 = MIN_VALUE,
		converter = converter or decimal,
	}, IntFormat)
end

function IntFormat.get(self: IntFormat, value1: number, value2: number?): string
	if value2 == nil then
		if self.lastValue ~= value1 then
			self.builder = ""
			self.builder = Core.bundle:format(self.text, { self.converter(value1) })
		end
		self.lastValue = value1
		return self.builder
	end
	if self.lastValue ~= value1 or self.lastValue2 ~= value2 then
		self.builder = ""
		self.builder = Core.bundle:format(self.text, { value1, value2 })
	end
	self.lastValue = value1
	self.lastValue2 = value2
	return self.builder
end

return table.freeze(IntFormat)
