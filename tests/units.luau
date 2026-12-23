--!strict
-- Rodustry: original file (GPL-3.0).
-- Helpers for the units lane's specs: Java's vectors (tools/extract/VectorsUnits.java) and the log a run is held to.
--
-- A run's log is rows of ints, a float as its bits. Java's file has a hash over every row, and some rows in full: the
-- first ones, one in a few and the last, each with the hash up to it, so a failure says where the two part.

local fs = require("@lune/fs")
local json = require("../tools/json")
local Ability = require("../src/core/entities/abilities/Ability")
local Color = require("../src/core/arc/graphics/Color")
local Num = require("../src/core/java/Num")
local Vec2 = require("../src/core/arc/math/geom/Vec2")

local units = {}

local scratch = buffer.create(4)

-- The unit under test, which an effect's data may be.
units.owner = nil :: any

-- A float's bits, or a boolean as 0 or 1. The port must have rounded the float: rounding here would hide that it didn't.
function units.bits(v: any): number
	if type(v) == "boolean" then
		return if v then 1 else 0
	end
	buffer.writef32(scratch, 0, v)
	if buffer.readf32(scratch, 0) ~= v and v == v then
		error(`{v} isn't a float: the port left out a rounding`, 2)
	end
	return buffer.readi32(scratch, 0)
end

function units.float(b: number): number
	buffer.writei32(scratch, 0, b)
	return buffer.readf32(scratch, 0)
end

local bits = units.bits

export type Log = { hash: number, rows: number, kept: { [number]: { any } }, bad: string? }

local log: Log = nil :: any

local function mul32(a: number, b: number): number
	local low = bit32.band(a, 0xffff) * b
	local high = bit32.band(bit32.rshift(a, 16) * b, 0xffff)
	return bit32.band(low + high * 65536, 0xffffffff)
end

-- Starts a log that is held to Java's. bad says where they part, once they do.
function units.startLog(want: any): Log
	log = { hash = 0x811c9dc5, rows = 0, kept = {}, bad = nil }
	for _, kept in want.kept do
		log.kept[kept[1]] = kept
	end
	return log
end

-- What is wrong with a finished log, if anything.
function units.endLog(want: any): string?
	if log.bad == nil and (log.rows ~= want.rows or log.hash ~= bit32.band(want.hash, 0xffffffff)) then
		return `{log.rows} rows of {want.rows}, and the hash differs after the last one kept`
	end
	return log.bad
end

-- Each value is an int already: floats go through bits first.
function units.row(...: number)
	local values = { ... }
	for _, value in values do
		buffer.writei32(scratch, 0, value)
		for b = 0, 3 do
			log.hash = mul32(bit32.bxor(log.hash, buffer.readu8(scratch, b)), 0x01000193)
		end
	end
	local want = log.kept[log.rows]
	if want ~= nil and log.bad == nil then
		if table.concat(want[3], ",") ~= table.concat(values, ",") then
			log.bad = `row {log.rows}: expected {table.concat(want[3], ",")}\n      got {table.concat(values, ",")}`
		elseif bit32.band(want[2], 0xffffffff) ~= log.hash then
			log.bad = `a row before row {log.rows}, after the last one kept`
		end
	end
	log.rows += 1
end

-- What an effect's data is, as VectorsUnits.kind says it.
local function kindOf(data: any): number
	if data == nil then
		return 0
	elseif data == units.owner then
		return 1
	elseif type(data) == "number" then
		return 100 + data
	elseif getmetatable(data) == Vec2 then
		return 2
	elseif type(data.index) == "number" then
		return 10 + data.index
	end
	return if Ability.instanceOf(data) then 4 else 3
end

local EFFECT = 2

-- An effect that logs what it is asked to make: every form of Effect.at.
function units.probeEffect(code: number): any
	return {
		at = function(_self: any, x: any, y: any, rotation: any, color: any, data: any)
			if type(x) == "table" then
				-- at(pos), at(pos, rotation) and at(pos, parentize)
				local pos, second = x, y
				x, y = pos:getX(), pos:getY()
				if type(second) == "number" then
					rotation = second
				elseif second then
					data = pos
				end
			elseif type(rotation) == "table" then
				-- at(x, y, color)
				rotation, color = 0, rotation
			elseif color ~= nil and getmetatable(color) ~= Color then
				-- at(x, y, rotation, data)
				color, data = nil, color
			end
			local kind = kindOf(data)
			local rgba = Num.int32((color or Color.white):rgba8888())
			units.row(EFFECT, code, bits(x), bits(y), bits(rotation or 0), rgba, kind)
			if kind == 2 then
				units.row(EFFECT, bits(data.x), bits(data.y))
			end
		end,
	}
end

-- data/upstream/vectors/units-<name>.json.
function units.read(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/units-{name}.json`))
end

-- Sets the fields a case notes: true or false, [0, an int] or [1, a float's bits].
function units.setAll(on: any, fields: { [string]: any })
	for name, value in fields do
		if type(value) == "table" then
			on[name] = if value[1] == 1 then units.float(value[2]) else value[2]
		else
			on[name] = value
		end
	end
end

return units
