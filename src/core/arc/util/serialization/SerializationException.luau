--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/SerializationException.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: a subclass of the Throwable stand-in (src/core/java/Throwable.luau).
--
-- Raise one with error(SerializationException.new(...), 0): pcall hands the table back as-is, as Java's catch does.
local Throwable = require("../../../java/Throwable")

local SerializationException = setmetatable({}, Throwable) :: any
SerializationException.__index = SerializationException
SerializationException.__tostring = Throwable.toString

SerializationException.className = "arc.util.serialization.SerializationException"

-- SerializationException(), (message, cause?) and (cause), told apart by the first argument's type: Java's (cause)
-- has an empty message, unlike Throwable(cause).
function SerializationException.new(a: any, t: any): any
	local message, cause = a, t
	if a ~= nil and type(a) ~= "string" then
		message, cause = "", a
	end
	local self: any = Throwable.new(SerializationException.className, message, cause)
	return setmetatable(self, SerializationException)
end

-- Whether a caught value is one: Java's instanceof.
function SerializationException.instanceOf(value: any): boolean
	local class = if type(value) == "table" then getmetatable(value) else nil
	while type(class) == "table" do
		if class == SerializationException then
			return true
		end
		class = getmetatable(class :: any)
	end
	return false
end

-- True if any exception the chain causes is of the class with this name. Java takes a Class; a Throwable knows its
-- class's name alone, so callers pass that, and a subclass of it doesn't count.
function SerializationException.causedBy(self: any, className: string): boolean
	local ex = self
	while true do
		local cause = ex:getCause()
		if cause == nil or cause == ex then
			return false
		end
		if cause.className == className then
			return true
		end
		ex = cause
	end
end

-- The message, then "Serialization trace:" and each added line. A missing message writes "null", as StringBuilder's
-- append of a null String does.
function SerializationException.getMessage(self: any): string?
	if self.trace == nil then
		return self.message
	end
	local out = if self.message == nil then "null" else self.message
	if #out > 0 then
		out ..= "\n"
	end
	return `{out}Serialization trace:{self.trace}`
end

-- Adds information to the message about where in the object graph serialization failed.
function SerializationException.addTrace(self: any, info: string)
	if info == nil then
		error("IllegalArgumentException: info cannot be null.", 0)
	end
	self.trace = `{self.trace or ""}\n{info}`
end

return SerializationException
