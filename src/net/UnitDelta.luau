--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- What has changed of a unit between two snapshots, by what its bytes mean. EntityDeltas sends the bytes that differ, which serves any entity. But a crowd that
-- fights is nearly all of what its players are sent, and there each unit has moved, turned and aims at another place: some 30 bytes, of which ten only say which
-- of its bytes they are. In this form it is some 17:
--   - Where it is, how it is turned and how fast it goes are steps of 1/16, 1/64 and 1/512 (EntityIO.short), so what is sent is by how many it is another.
--   - Nearly all guns aim where the one before them does, and the first where the unit does. One that did so and still does isn't sent.
--   - Statuses and orders have their length, and what comes after them stays where it was.
--
-- It is for the two forms of UnitSync, that of most units and that of mechs, written with EntityIO.short on, and gives back the same bytes. What it can't write (a unit
-- with plans, with a queue of orders, one whose guns are others than before) is left to EntityDeltas.
--
-- A u8 says what follows, in this order, each number as a varint, zigzag:
--    1  x and y                      2  vel's                4  rotation         8  baseRotation        16  aimX and aimY
--   32  a varint with a bit for each gun that aims elsewhere than was to be expected, and of each how far from there, two numbers
--   64  health, 4 bytes
--  128  a second u8, right after the first, and before all else:
--    1  the statuses                 2  the orders: each its length, a u8, and its bytes
--    4  the states of the guns and whether the unit shoots, as a varint: a bit for the unit, and two for each gun
--    8  elevation, mineTile and flag, 16 bytes
--   16  whether a core made it, and its stack, 7 bytes
--   32  its team, its type and whether it builds, 4 bytes
--   64  its abilities' numbers      128  shield, 4 bytes
local UnitDelta = {}

local PLACE, ANGLE, SPEED = 16, 64, 512
-- As many guns, and as many abilities, as UnitSync has at most.
local MOST = 16
-- A number is another by fewer steps than this, or it isn't written in this form.
local FAR = 2 ^ 28

local byte, sub = string.byte, string.sub
local pack, unpack = string.pack, string.unpack
local btest = bit32.btest
local readu8, writeu8, writestring = buffer.readu8, buffer.writeu8, buffer.writestring

-- The numbers that stand together, for string.unpack.
local ONE, TWO, THREE = ">f", ">ff", ">fff"

-- Where in a unit's bytes, from 1, its orders begin and how long they are, where the number of its guns is, and where its statuses begin. nil if it has something
-- that this form has not.
local function shape(text: string, mech: boolean): (number?, number, number, number)
	local size = #text
	local orders = 2 + byte(text) * 4 + (if mech then 12 else 8)
	-- What is there in any case: the orders' byte, 21 up to the guns' number, that, 19 up to the statuses, their number, and 20 after them.
	if size < orders + 65 then
		return nil, 0, 0, 0
	end
	local kind = byte(text, orders)
	local long = 1
	if kind == 9 then
		-- A CommandAI: whether it attacks something, whether it goes somewhere, those, its command, and its queue and stances, of which it may have none.
		long = 6 + (if byte(text, orders + 1) == 0 then 0 else 5) + (if byte(text, orders + 2) == 0 then 0 else 8)
		if size < orders + long + 64 or byte(text, orders + long - 2) ~= 0 or byte(text, orders + long - 1) ~= 0 then
			return nil, 0, 0, 0
		end
	elseif kind == 0 then
		-- a player
		long = 5
	elseif kind ~= 2 then
		return nil, 0, 0, 0
	end
	local guns = orders + long + 21
	local count = byte(text, guns)
	local statuses = guns + count * 9 + 20
	if count > MOST or size < statuses + 23 or sub(text, statuses - 19, statuses - 16) ~= "\0\0\0\0" then
		return nil, 0, 0, 0
	end
	return orders, long, guns, statuses
end

local function put(out: buffer, at: number, value: number): number
	value = if value >= 0 then value * 2 else -value * 2 - 1
	while value >= 128 do
		writeu8(out, at, value % 128 + 128)
		value //= 128
		at += 1
	end
	writeu8(out, at, value)
	return at + 1
end

local function take(data: buffer, at: number): (number, number)
	local value = readu8(data, at)
	at += 1
	if value >= 128 then
		value -= 128
		local scale = 128
		while true do
			local more = readu8(data, at)
			at += 1
			value += more % 128 * scale
			if more < 128 then
				break
			end
			scale *= 128
			if scale > 2 ^ 35 then
				error("UnitDelta: a number is too long", 0)
			end
		end
	end
	return if value % 2 == 0 then value // 2 else -(value + 1) // 2, at
end

-- How many steps there are from one number to the other, or nil if they aren't whole, or too many, or one is no number.
local function steps(from: number, to: number, size: number): number?
	local by = (to - from) * size
	return if by % 1 == 0 and by < FAR and by > -FAR then by else nil
end

-- What a unit is written into first. It takes 600 bytes at most: 370 of what is copied, and the rest as varints, of five bytes each.
local scratch = buffer.create(1024)
-- How far each gun's aim is from where it was to be expected.
local apart = table.create(MOST * 2, 0)

-- What differs in `now` from `before`, two versions of one unit, or nil if it can't be said in this form.
function UnitDelta.write(before: buffer, now: buffer, mech: boolean): buffer?
	local was, is = buffer.tostring(before), buffer.tostring(now)
	local orders, long, guns, statuses = shape(was, mech)
	local orders2, long2, guns2, statuses2 = shape(is, mech)
	-- The same number of abilities and guns, or else it is another unit.
	if orders == nil or orders ~= orders2 or byte(was, guns) ~= byte(is, guns2) then
		return nil
	end
	local count = byte(is, guns2)
	local out = scratch
	local size, size2 = #was, #is
	local bits, more, at = 0, 0, 2

	--#region what is rare
	local text, text2 = sub(was, statuses, size - 20), sub(is, statuses2, size2 - 20)
	if text ~= text2 then
		if #text2 > 255 then
			return nil
		end
		more += 1
		writeu8(out, at, #text2)
		writestring(out, at + 1, text2)
		at += 1 + #text2
	end
	text, text2 = sub(was, orders, orders + long - 1), sub(is, orders, orders + long2 - 1)
	if text ~= text2 then
		more += 2
		writeu8(out, at, long2)
		writestring(out, at + 1, text2)
		at += 1 + long2
	end
	-- What stands between the orders and the guns, but for health: elevation and flag, health, whether it shoots, and mineTile.
	local from, from2 = orders + long, orders + long2
	local state, changed = byte(is, guns2 - 5), byte(was, guns - 5) ~= byte(is, guns2 - 5)
	if state > 1 then
		return nil
	end
	local scale = 2
	for i = 0, count - 1 do
		local does = byte(is, guns2 + 1 + i * 9)
		if does > 3 then
			return nil
		end
		changed = changed or does ~= byte(was, guns + 1 + i * 9)
		state += does * scale
		scale *= 4
	end
	if changed then
		more += 4
		at = put(out, at, state)
	end
	if
		sub(was, from, from + 11) ~= sub(is, from2, from2 + 11)
		or sub(was, guns - 4, guns - 1) ~= sub(is, guns2 - 4, guns2 - 1)
	then
		more += 8
		writestring(out, at, sub(is, from2, from2 + 11))
		writestring(out, at + 12, sub(is, guns2 - 4, guns2 - 1))
		at += 16
	end
	text2 = sub(is, statuses2 - 7, statuses2 - 1)
	if sub(was, statuses - 7, statuses - 1) ~= text2 then
		more += 16
		writestring(out, at, text2)
		at += 7
	end
	text2 = sub(is, size2 - 19, size2 - 16)
	if sub(was, size - 19, size - 16) ~= text2 then
		more += 32
		writestring(out, at, text2)
		at += 4
	end
	local aims = if mech then orders - 12 else orders - 8
	if aims > 2 then
		text2 = sub(is, 2, aims - 1)
		if sub(was, 2, aims - 1) ~= text2 then
			if #text2 > MOST * 4 then
				return nil
			end
			more += 64
			writestring(out, at, text2)
			at += #text2
		end
	end
	text2 = sub(is, statuses2 - 11, statuses2 - 8)
	if sub(was, statuses - 11, statuses - 8) ~= text2 then
		more += 128
		writestring(out, at, text2)
		at += 4
	end
	--#endregion

	local velX, velY, x, y = unpack(">ffff", was, size - 15)
	local velX2, velY2, x2, y2 = unpack(">ffff", is, size2 - 15)
	if x ~= x2 or y ~= y2 then
		local byX, byY = steps(x, x2, PLACE), steps(y, y2, PLACE)
		if byX == nil or byY == nil then
			return nil
		end
		bits += 1
		at = put(out, put(out, at, byX), byY)
	end
	if velX ~= velX2 or velY ~= velY2 then
		local byX, byY = steps(velX, velX2, SPEED), steps(velY, velY2, SPEED)
		if byX == nil or byY == nil then
			return nil
		end
		bits += 2
		at = put(out, put(out, at, byX), byY)
	end
	local rotation, rotation2 = unpack(ONE, was, statuses - 15), unpack(ONE, is, statuses2 - 15)
	if rotation ~= rotation2 then
		local by = steps(rotation, rotation2, ANGLE)
		if by == nil then
			return nil
		end
		bits += 4
		at = put(out, at, by)
	end
	local aimX, aimY, base
	local aimX2, aimY2, base2
	if mech then
		aimX, aimY, base = unpack(THREE, was, aims)
		aimX2, aimY2, base2 = unpack(THREE, is, aims)
		if base ~= base2 then
			local by = steps(base, base2, ANGLE)
			if by == nil then
				return nil
			end
			bits += 8
			at = put(out, at, by)
		end
	else
		aimX, aimY = unpack(TWO, was, aims)
		aimX2, aimY2 = unpack(TWO, is, aims)
	end
	if aimX ~= aimX2 or aimY ~= aimY2 then
		local byX, byY = steps(aimX, aimX2, PLACE), steps(aimY, aimY2, PLACE)
		if byX == nil or byY == nil then
			return nil
		end
		bits += 16
		at = put(out, put(out, at, byX), byY)
	end
	local others = 0
	do
		local lastX, lastY, lastX2, lastY2 = aimX, aimY, aimX2, aimY2
		for i = 0, count - 1 do
			local toX, toY = unpack(TWO, was, guns + 2 + i * 9)
			local toX2, toY2 = unpack(TWO, is, guns2 + 2 + i * 9)
			local fromX, fromY = toX, toY
			if toX == lastX and toY == lastY then
				fromX, fromY = lastX2, lastY2
			end
			if toX2 ~= fromX or toY2 ~= fromY then
				local byX, byY = steps(fromX, toX2, PLACE), steps(fromY, toY2, PLACE)
				if byX == nil or byY == nil then
					return nil
				end
				others += 2 ^ i
				apart[i * 2 + 1], apart[i * 2 + 2] = byX, byY
			end
			lastX, lastY, lastX2, lastY2 = toX, toY, toX2, toY2
		end
		if others ~= 0 then
			bits += 32
			at = put(out, at, others)
			for i = 0, count - 1 do
				if btest(others, 2 ^ i) then
					at = put(out, put(out, at, apart[i * 2 + 1]), apart[i * 2 + 2])
				end
			end
		end
	end
	text2 = sub(is, from2 + 12, from2 + 15)
	if sub(was, from + 12, from + 15) ~= text2 then
		bits += 64
		writestring(out, at, text2)
		at += 4
	end

	local start = 1
	if more ~= 0 then
		bits += 128
		start = 0
		writeu8(out, 1, more)
	end
	writeu8(out, start, bits)
	local exact = buffer.create(at - start)
	buffer.copy(exact, 0, out, start, at - start)
	return exact
end

-- The unit's bytes that `write` was given as `now`, from those before and what it wrote, at `at` of `data`. And where that ends.
function UnitDelta.read(before: buffer, data: buffer, at: number, mech: boolean): (buffer, number)
	local was = buffer.tostring(before)
	local size = #was
	local orders, long, guns, statuses = shape(was, mech)
	if orders == nil then
		error("UnitDelta: no unit has these bytes", 0)
	end
	local count = byte(was, guns)
	local bits, more = readu8(data, at), 0
	at += 1
	if bits >= 128 then
		more = readu8(data, at)
		at += 1
	end

	local out: buffer
	-- By how much further on is what comes after the orders, and what comes after the statuses.
	local on, last = 0, 0
	if more % 4 == 0 then
		out = buffer.create(size)
		buffer.copy(out, 0, before)
	else
		local held, told = sub(was, statuses, size - 20), sub(was, orders, orders + long - 1)
		if btest(more, 1) then
			held = buffer.readstring(data, at + 1, readu8(data, at))
			at += 1 + #held
		end
		if btest(more, 2) then
			told = buffer.readstring(data, at + 1, readu8(data, at))
			at += 1 + #told
		end
		on = #told - long
		last = on + #held - (size - 19 - statuses)
		out = buffer.create(size + last)
		buffer.copy(out, 0, before, 0, orders - 1)
		writestring(out, orders - 1, told)
		buffer.copy(out, orders - 1 + #told, before, orders - 1 + long, statuses - orders - long)
		writestring(out, statuses - 1 + on, held)
		buffer.copy(out, size - 20 + last, before, size - 20, 20)
	end
	-- From here on places are from 0, in `out`.
	local mounts, tail = guns + on, size - 20 + last
	if more > 3 then
		if btest(more, 4) then
			local state
			state, at = take(data, at)
			writeu8(out, mounts - 6, state % 2)
			state //= 2
			for i = 0, count - 1 do
				writeu8(out, mounts + i * 9, state % 4)
				state //= 4
			end
		end
		if btest(more, 8) then
			buffer.copy(out, orders - 1 + long + on, data, at, 12)
			buffer.copy(out, mounts - 5, data, at + 12, 4)
			at += 16
		end
		if btest(more, 16) then
			buffer.copy(out, statuses - 8 + on, data, at, 7)
			at += 7
		end
		if btest(more, 32) then
			buffer.copy(out, tail, data, at, 4)
			at += 4
		end
		if btest(more, 64) then
			local all = byte(was) * 4
			buffer.copy(out, 1, data, at, all)
			at += all
		end
		if btest(more, 128) then
			buffer.copy(out, statuses - 12 + on, data, at, 4)
			at += 4
		end
	end

	local by
	if bits % 4 ~= 0 then
		local velX, velY, x, y = unpack(">ffff", was, size - 15)
		if bits % 2 == 1 then
			by, at = take(data, at)
			x += by / PLACE
			by, at = take(data, at)
			y += by / PLACE
		end
		if bits % 4 > 1 then
			by, at = take(data, at)
			velX += by / SPEED
			by, at = take(data, at)
			velY += by / SPEED
		end
		writestring(out, tail + 4, pack(">ffff", velX, velY, x, y))
	end
	if btest(bits, 4) then
		by, at = take(data, at)
		writestring(out, statuses - 16 + on, pack(ONE, unpack(ONE, was, statuses - 15) + by / ANGLE))
	end
	if btest(bits, 8) then
		by, at = take(data, at)
		writestring(out, orders - 5, pack(ONE, unpack(ONE, was, orders - 4) + by / ANGLE))
	end
	if btest(bits, 48) then
		local aims = if mech then orders - 12 else orders - 8
		local lastX, lastY = unpack(TWO, was, aims)
		local lastX2, lastY2 = lastX, lastY
		if btest(bits, 16) then
			by, at = take(data, at)
			lastX2 += by / PLACE
			by, at = take(data, at)
			lastY2 += by / PLACE
			writestring(out, aims - 1, pack(TWO, lastX2, lastY2))
		end
		local others = 0
		if btest(bits, 32) then
			others, at = take(data, at)
		end
		for i = 0, count - 1 do
			local toX, toY = unpack(TWO, was, guns + 2 + i * 9)
			local toX2, toY2 = toX, toY
			if toX == lastX and toY == lastY then
				toX2, toY2 = lastX2, lastY2
			end
			if others ~= 0 and btest(others, 2 ^ i) then
				by, at = take(data, at)
				toX2 += by / PLACE
				by, at = take(data, at)
				toY2 += by / PLACE
			end
			if toX2 ~= toX or toY2 ~= toY then
				writestring(out, mounts + 1 + i * 9, pack(TWO, toX2, toY2))
			end
			lastX, lastY, lastX2, lastY2 = toX, toY, toX2, toY2
		end
	end
	if btest(bits, 64) then
		buffer.copy(out, orders + long + on + 11, data, at, 4)
		at += 4
	end
	return out, at
end

return table.freeze(UnitDelta)
