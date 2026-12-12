--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/SerializationException.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: a Throwable stand-in with its trace (src/core/java/Throwable.luau).
--
-- The trace rides in a weak table beside the Throwable, because Throwable's fields are fixed. Raise one with
-- error(SerializationException.new(...)): pcall hands the table back as-is, as Java's catch does.
local Throwable = require("../../../java/Throwable")

local SerializationException = {}

SerializationException.className = "arc.util.serialization.SerializationException"

-- addTrace's lines per exception, in order. Untyped: Throwable's type is recursive, and the checker can't
-- hold it here.
local traces: { [any]: { string } } = setmetatable({}, { __mode = "k" }) :: any

-- SerializationException(), (message, cause?) and (cause), told apart by the first argument's type: Java's (t)
-- takes t.toString() as its message, as Throwable(cause) does.
function SerializationException.new(a: any, t: any): Throwable.Throwable
	if a == nil then
		return Throwable.new(SerializationException.className, nil, nil)
	end
	if type(a) == "string" then
		return Throwable.new(SerializationException.className, a, t)
	end
	local cause = a :: Throwable.Throwable
	return Throwable.new(SerializationException.className, cause:toString(), cause)
end

-- Java's getMessage: the message, then "Serialization trace:" and each added line. A missing message writes
-- "null", as StringBuilder's append of a null String does.
function SerializationException.getMessage(self: Throwable.Throwable): string
	local lines = traces[self]
	if lines == nil then
		local message = self:getMessage()
		return message :: string
	end
	local message = self:getMessage()
	local out = if message == nil then "null" else message
	if #out > 0 then
		out ..= "\n"
	end
	return out .. "Serialization trace:\n" .. table.concat(lines, "\n")
end

-- True if any exception the chain causes is of the class with this name. Java takes a Class; Luau classes have no
-- runtime tags to read, so callers pass the class name (Throwable.className).
function SerializationException.causedBy(self: Throwable.Throwable, className: string): boolean
	local cause: any = self:getCause()
	while cause ~= nil and cause ~= self do
		if type(cause) == "table" and (cause :: Throwable.Throwable).className == className then
			return true
		end
		if type(cause) ~= "table" then
			return false
		end
		cause = (cause :: Throwable.Throwable):getCause()
	end
	return false
end

function SerializationException.addTrace(self: Throwable.Throwable, info: string)
	if info == nil then
		error("IllegalArgumentException: info cannot be null.", 0)
	end
	local lines = traces[self]
	if lines == nil then
		lines = {}
		traces[self] = lines
	end
	table.insert(lines, info)
end

return table.freeze(SerializationException)
