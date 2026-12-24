--!strict
-- Rodustry: original file (GPL-3.0).
-- Plain data as bytes and back: numbers, booleans, texts, buffers, and lists and records of them. An intent goes to the
-- server so. A remote would carry the table itself, but then the server could only guess at its size, and would have to
-- be ready for whatever else a remote carries.
--
-- decode takes nothing on trust: whoever sends the bytes may have made them up.
--
-- A value is a tag (u8), then: an int its i32, a float its f64, a text or a buffer its length (u32) and bytes, a list its
-- length (u32) and values, a record how many fields it has (u8) and each one's name (its length, u8, and bytes) and value.
local Plain = {}

-- How deep tables may lie in each other. An intent's deepest is a plan's config of points: six.
Plain.MOST_DEPTH = 8

local FALSE, TRUE, INT, FLOAT, TEXT, BYTES, LIST, RECORD = 0, 1, 2, 3, 4, 5, 6, 7

local function isInt(value: number): boolean
	-- 1 / value: a zero below 0 is a float.
	return value % 1 == 0 and value >= -2147483648 and value <= 2147483647 and (value ~= 0 or 1 / value > 0)
end

-- A record's field names, in an order that doesn't vary; or nil for a list. An empty table is a list.
local function fieldsOf(value: any): { string }?
	if next(value) == nil or value[1] ~= nil then
		return nil
	end
	local fields: { string } = {}
	for field in value do
		if type(field) ~= "string" or #field > 255 then
			error("Plain: a record's fields have short names", 0)
		end
		table.insert(fields, field)
	end
	if #fields > 255 then
		error("Plain: a record has 255 fields at most", 0)
	end
	table.sort(fields)
	return fields
end

local function sizeOf(value: any): number
	local kind = type(value)
	if kind == "boolean" then
		return 1
	elseif kind == "number" then
		return if isInt(value) then 5 else 9
	elseif kind == "string" then
		return 5 + #value
	elseif kind == "buffer" then
		return 5 + buffer.len(value)
	elseif kind ~= "table" then
		error(`Plain: a {kind} is no plain data`, 0)
	end
	local fields = fieldsOf(value)
	local size = if fields == nil then 5 else 2
	if fields == nil then
		for i = 1, #value do
			size += sizeOf(value[i])
		end
	else
		for _, field in fields do
			size += 1 + #field + sizeOf(value[field])
		end
	end
	return size
end

-- The bytes of a value. Errors on what isn't plain data.
function Plain.encode(value: any): buffer
	local out = buffer.create(sizeOf(value))
	local at = 0
	local function tag(which: number)
		buffer.writeu8(out, at, which)
		at += 1
	end
	local function u32(number: number)
		buffer.writeu32(out, at, number)
		at += 4
	end
	local function put(one: any)
		local kind = type(one)
		if kind == "boolean" then
			tag(if one then TRUE else FALSE)
		elseif kind == "number" and isInt(one) then
			tag(INT)
			buffer.writei32(out, at, one)
			at += 4
		elseif kind == "number" then
			tag(FLOAT)
			buffer.writef64(out, at, one)
			at += 8
		elseif kind == "string" then
			tag(TEXT)
			u32(#one)
			buffer.writestring(out, at, one)
			at += #one
		elseif kind == "buffer" then
			tag(BYTES)
			u32(buffer.len(one))
			buffer.copy(out, at, one)
			at += buffer.len(one)
		else
			local fields = fieldsOf(one)
			if fields == nil then
				tag(LIST)
				u32(#one)
				for i = 1, #one do
					put(one[i])
				end
			else
				tag(RECORD)
				buffer.writeu8(out, at, #fields)
				at += 1
				for _, field in fields do
					buffer.writeu8(out, at, #field)
					buffer.writestring(out, at + 1, field)
					at += 1 + #field
					put(one[field])
				end
			end
		end
	end
	put(value)
	return out
end

-- The value of these bytes, or nil if they are no value's. most: how deep tables may lie in each other.
local function decode(data: buffer, most: number): any
	local length = buffer.len(data)
	local at = 0
	-- Steps over so many bytes, which have to be there, and returns where they start.
	local function take(count: number): number
		local from = at
		if from + count > length then
			error("Plain: cut short", 0)
		end
		at = from + count
		return from
	end
	local function read(depth: number): any
		local which = buffer.readu8(data, take(1))
		if which == FALSE or which == TRUE then
			return which == TRUE
		elseif which == INT then
			return buffer.readi32(data, take(4))
		elseif which == FLOAT then
			return buffer.readf64(data, take(8))
		elseif which == TEXT then
			local count = buffer.readu32(data, take(4))
			return buffer.readstring(data, take(count), count)
		elseif which == BYTES then
			local count = buffer.readu32(data, take(4))
			local bytes = buffer.create(math.min(count, length))
			buffer.copy(bytes, 0, data, take(count), count)
			return bytes
		elseif depth == 0 then
			error("Plain: too deep", 0)
		elseif which == LIST then
			local count = buffer.readu32(data, take(4))
			-- Each value takes a byte or more.
			if at + count > length then
				error("Plain: cut short", 0)
			end
			local list = table.create(count)
			for i = 1, count do
				list[i] = read(depth - 1)
			end
			return list
		elseif which == RECORD then
			local record = {}
			for _ = 1, buffer.readu8(data, take(1)) do
				local count = buffer.readu8(data, take(1))
				local field = buffer.readstring(data, take(count), count)
				record[field] = read(depth - 1)
			end
			return record
		end
		return error("Plain: no such tag", 0)
	end
	local ok, value = pcall(read, most)
	if not ok or at ~= length then
		return nil
	end
	return value
end

function Plain.decode(data: buffer): any
	return decode(data, Plain.MOST_DEPTH)
end

-- The record of these bytes, or nil if they are none, or one with a table in it. For what may be long: lists of millions
-- of bytes would take a hundred times as much memory.
function Plain.decodeFlat(data: buffer): { [string]: any }?
	if buffer.len(data) == 0 or buffer.readu8(data, 0) ~= RECORD then
		return nil
	end
	return decode(data, 1)
end

return Plain
