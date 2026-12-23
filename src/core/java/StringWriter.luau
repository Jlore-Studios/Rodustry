--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.StringWriter: a Writer that collects what it's given; toString() is all of it so far. Two halves of a surrogate
-- pair written apart stay apart (as JavaString holds them), where Java's join.
local Writer = require("./Writer")

local StringWriter = setmetatable({}, Writer)
StringWriter.__index = StringWriter

export type StringWriter = any

function StringWriter.new(): StringWriter
	return setmetatable({ parts = {} }, StringWriter) :: any
end

function StringWriter.writeString(self: StringWriter, s: string)
	table.insert(self.parts, s)
end

function StringWriter.toString(self: StringWriter): string
	local text = table.concat(self.parts)
	self.parts = { text }
	return text
end

StringWriter.__tostring = StringWriter.toString

return StringWriter
