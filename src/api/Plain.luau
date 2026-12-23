--!strict
-- Rodustry: original file (GPL-3.0).
-- Plain data for the public API, to and from what the game has for it: a tile's place is { x, y }, content is its name,
-- and what a block can be set to is a text, a whole number, a boolean, nothing, or one thing by its kind
-- ({ item = "copper" }).
--
-- A reader takes nothing from outside on trust: it is given what the value is called and the value, and gives a copy
-- the game can keep, or refuses by an error that refused() knows.
local ContentType = require("../core/ctype/ContentType")
local JavaArray = require("../core/java/JavaArray")
local JavaNumber = require("../core/java/JavaNumber")
local Num = require("../core/java/Num")
local Point2 = require("../core/arc/math/geom/Point2")
local Vars: any = require("../core/Vars")
local Vec2 = require("../core/arc/math/geom/Vec2")

local Plain = {}

export type Read = (what: string, value: any) -> any

-- TypeIO's limits: the longest array and byte array it reads, and the longest string of Java's writeUTF.
local MAX_ARRAY, MAX_BYTES, MAX_STRING = 1000, 40000, 65535
local INT_MIN, INT_MAX = -2147483648, 2147483647
local FLOAT_MAX = 3.4028234663852886e38

-- A refusal: what is wrong, thrown.
local Refusal = {}

function Plain.refuse(message: string): never
	error(setmetatable({ message = message }, Refusal), 0)
end
local refuse = Plain.refuse

-- What a refusal says, or nil for any other error.
function Plain.refused(thrown: any): string?
	return if getmetatable(thrown) == Refusal then thrown.message else nil
end

function Plain.table_(what: string, value: any, keys: { [string]: boolean }): { [string]: any }
	if type(value) ~= "table" then
		refuse(`{what} is a table`)
	end
	for key in value do
		if type(key) ~= "string" or not keys[key] then
			refuse(`{what} has a field it can't have`)
		end
	end
	return value
end
local table_ = Plain.table_

function Plain.int(what: string, value: any): number
	if type(value) ~= "number" or value % 1 ~= 0 or value < INT_MIN or value > INT_MAX then
		refuse(`{what} is a whole number`)
	end
	return value
end
local int = Plain.int

function Plain.float(what: string, value: any): number
	if type(value) ~= "number" or value ~= value or math.abs(value) > FLOAT_MAX then
		refuse(`{what} is a number`)
	end
	return Num.f32(value)
end
local float = Plain.float

function Plain.boolean(what: string, value: any): boolean
	if type(value) ~= "boolean" then
		refuse(`{what} is true or false`)
	end
	return value
end

function Plain.text(what: string, value: any): string
	if type(value) ~= "string" or #value > MAX_STRING or utf8.len(value) == nil then
		refuse(`{what} is a text`)
	end
	return value
end
local text = Plain.text

-- An array of up to `max`, each read by `one`.
function Plain.list(what: string, value: any, max: number, one: Read): { any }
	if type(value) ~= "table" or #value > max then
		refuse(`{what} is a list of up to {max}`)
	end
	local out = table.create(#value)
	for i = 1, #value do
		out[i] = one(`{what}[{i}]`, value[i])
	end
	return out
end
local list = Plain.list

local POINT = { x = true, y = true }

function Plain.point(what: string, value: any): any
	local at = table_(what, value, POINT)
	return Point2.new(int(`{what}.x`, at.x), int(`{what}.y`, at.y))
end
local point = Plain.point

function Plain.vec(what: string, value: any): any
	local at = table_(what, value, POINT)
	return Vec2.new(float(`{what}.x`, at.x), float(`{what}.y`, at.y))
end

function Plain.content(kind: any, called: string): Read
	return function(what: string, value: any): any
		local found = if type(value) == "string" then Vars.content:getByName(kind, value) else nil
		return found or refuse(`{what} is the name of {called}`)
	end
end
local content = Plain.content

Plain.block = content(ContentType.block, "a block")

local function copyOf(bytes: buffer): buffer
	local copy = buffer.create(buffer.len(bytes))
	buffer.copy(copy, 0, bytes)
	return copy
end

--#region configs

-- What a building can be set to, besides a text, a number, a boolean or nothing: { item = "copper" }.
local CONFIGS: { [string]: Read } = {
	block = Plain.block,
	bytes = function(what: string, value: any): any
		if type(value) ~= "buffer" or buffer.len(value) > MAX_BYTES then
			refuse(`{what} is a buffer of up to {MAX_BYTES} bytes`)
		end
		return copyOf(value)
	end,
	command = content(ContentType.unitCommand, "a unit command"),
	-- A target dummy's.
	ints = function(what: string, value: any): any
		return JavaArray.of("int", list(what, value, MAX_ARRAY, int))
	end,
	item = content(ContentType.item, "an item"),
	liquid = content(ContentType.liquid, "a liquid"),
	point = point,
	points = function(what: string, value: any): any
		return JavaArray.of("Point2", list(what, value, MAX_ARRAY, point))
	end,
	unit = content(ContentType.unit, "a unit type"),
}
Plain.item, Plain.command = CONFIGS.item, CONFIGS.command

local CONFIG_KEYS: { [string]: boolean } = {}
for key in CONFIGS do
	CONFIG_KEYS[key] = true
end

function Plain.config(what: string, value: any): any
	if value == nil or type(value) == "boolean" then
		return value
	elseif type(value) == "number" then
		-- No block takes a float.
		return int(what, value)
	elseif type(value) == "string" then
		return text(what, value)
	end
	local fields = table_(what, value, CONFIG_KEYS)
	local kind, inner = next(fields)
	if kind == nil or next(fields, kind) ~= nil then
		refuse(`{what} is one thing`)
	end
	return CONFIGS[kind :: string](`{what}.{kind}`, inner)
end

local KINDS: { [any]: string } = {
	[ContentType.block] = "block",
	[ContentType.item] = "item",
	[ContentType.liquid] = "liquid",
	[ContentType.unit] = "unit",
	[ContentType.unitCommand] = "command",
}

local function pointOf(p: any): any
	return table.freeze({ x = p.x, y = p.y })
end

-- The other way: a config of the game's as config() takes it, frozen. Nil too for one that no block takes, which a file
-- may still have (a float, a team).
function Plain.ofConfig(value: any): any
	if type(value) == "boolean" or type(value) == "number" or type(value) == "string" then
		return value
	elseif type(value) == "buffer" then
		return table.freeze({ bytes = copyOf(value) })
	elseif value == nil or JavaNumber.instanceOf(value) then
		return nil
	elseif getmetatable(value) == Point2 then
		return table.freeze({ point = pointOf(value) })
	end
	local kind = JavaArray.kind(value)
	if kind == "Point2" then
		local points = {}
		for i, p in value do
			points[i] = pointOf(p)
		end
		return table.freeze({ points = table.freeze(points) })
	elseif kind == "int" then
		return table.freeze({ ints = table.freeze(table.move(value, 1, #value, 1, {})) })
	elseif kind == nil and type(value.getContentType) == "function" then
		local called = KINDS[value:getContentType()]
		return if called == nil then nil else table.freeze({ [called] = value.name })
	end
	return nil
end

--#endregion

return table.freeze(Plain)
