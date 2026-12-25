--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's Object methods on Luau values: equals, hashCode, toString and Comparable's compareTo, as upstream's
-- collections call them on whatever they hold (CLAUDE.md, rule 3).
--
-- A class gives its instances Java's behavior by defining the method (Vec2.equals, Vec2.hashCode). For the rest:
-- - Strings are Java's Strings: hashCode and compareTo run over their UTF-16 code units, as Java's do.
-- - Luau has one number type, so Obj reads a number as the Java type upstream most often boxes: an integer in int
--   range as an Integer, any other integer within 2^53 as a Long, and anything else (-0 among them) as a Float.
-- - Booleans are Booleans.
-- - Anything else is compared by identity. Java's identity hash is arbitrary and differs from run to run; here it is
--   the order in which an object was first hashed, so a run that does the same things hashes the same way.
--   resetIdentities() starts the count again, for code that needs hashes to depend only on what it has done since.
local JavaString = require("./JavaString")
local Num = require("./Num")

local Obj = {}

local TWO32 = 4294967296
local TWO31 = 2147483648

local identities: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local nextIdentity = 0

-- A method a table's class defines, or nil.
local function method(x: any, name: string): any
	if type(x) ~= "table" then
		return nil
	end
	local mt = getmetatable(x)
	if mt == nil then
		return nil
	end
	local found = (x :: any)[name]
	return if type(found) == "function" then found else nil
end

-- Whether Obj reads x as an Integer or a Long: an integer within 2^53, and not -0, which only a float can be.
local function isIntegral(x: number): boolean
	return x == math.floor(x) and math.abs(x) < 2 ^ 53 and (x ~= 0 or 1 / x > 0)
end

-- Whether every byte is ASCII, so the string's UTF-16 units are its bytes.
local function isAscii(s: string): boolean
	return not string.find(s, "[\128-\255]")
end

-- The UTF-16 code units of a string, as Java holds it: Java's s.length() is their count and s.charAt(i) is unit i + 1.
-- JavaString says how a Luau string holds them.
local function utf16(s: string): { number }
	if isAscii(s) then
		local units = table.create(#s)
		for i = 1, #s do
			units[i] = string.byte(s, i)
		end
		return units
	end
	local chars, count = JavaString.toChars(s)
	local units = table.create(count)
	for i = 0, count - 1 do
		units[i + 1] = buffer.readu16(chars, 2 * i)
	end
	return units
end

Obj.utf16 = utf16
Obj.isAscii = isAscii

-- System.identityHashCode: the order in which x was first hashed, from 1.
@native
function Obj.identityHashCode(x: any): number
	local id = identities[x]
	if id == nil then
		nextIdentity += 1
		id = Num.int32(nextIdentity)
		identities[x] = id
	end
	return id
end

-- x's identity hash, which is this one if it has none yet. For an object whose hash a game goes by: the count above goes
-- on from the games before in the same process, and the same game would go another way.
function Obj.giveIdentityHashCode(x: any, hash: number): number
	if identities[x] == nil then
		identities[x] = Num.int32(hash)
	end
	return identities[x]
end

-- Forgets every identity hash and starts from 1 again. A map that has such objects for keys, like the sounds' ids, no
-- longer finds them, until restoreIdentities() puts them back.
function Obj.resetIdentities()
	identities = setmetatable({}, { __mode = "k" }) :: any
	nextIdentity = 0
end

-- The identity hashes there are, and the last one given, for restoreIdentities() to put back after a resetIdentities().
function Obj.identityState(): (any, number)
	return identities, nextIdentity
end

function Obj.restoreIdentities(state: any, last: number)
	if not rawequal(state, identities) then
		identities, nextIdentity = state, last
	end
end

-- String.hashCode: s[0]*31^(n-1) + ... + s[n-1], over UTF-16 code units, wrapped to an int.
@native
function Obj.stringHashCode(s: string): number
	local h = 0
	if isAscii(s) then
		for i = 1, #s do
			h = (31 * h + string.byte(s, i)) % TWO32
		end
	else
		for _, unit in utf16(s) do
			h = (31 * h + unit) % TWO32
		end
	end
	return if h >= TWO31 then h - TWO32 else h
end

-- Object.hashCode, by the rules in the header. Objects.hashCode(null) is 0.
@native
function Obj.hashCode(x: any): number
	local t = type(x)
	if x == nil then
		return 0
	elseif t == "string" then
		return Obj.stringHashCode(x)
	elseif t == "number" then
		if isIntegral(x) then
			if x >= -TWO31 and x < TWO31 then
				return x -- Integer.hashCode
			end
			-- Long.hashCode: (int)(value ^ (value >>> 32))
			local hi = (x // TWO32) % TWO32
			local lo = x % TWO32
			return Num.int32(bit32.bxor(hi, lo))
		end
		return Num.floatToIntBits(x)
	elseif t == "boolean" then
		return if x then 1231 else 1237
	end
	local hashCode = method(x, "hashCode")
	if hashCode then
		return hashCode(x)
	end
	return Obj.identityHashCode(x)
end

-- a.equals(b) for a non-null a, by the rules in the header: Float's equals for numbers (NaN equals NaN, and 0 is not
-- -0), String's for strings, and the class's own or identity for anything else.
@native
function Obj.equals(a: any, b: any): boolean
	if type(a) == "number" then
		-- Before rawequal, which finds 0 and -0 equal.
		if type(b) ~= "number" then
			return false
		elseif a ~= a then
			return b ~= b
		end
		return a == b and (a ~= 0 or 1 / a == 1 / b)
	elseif rawequal(a, b) then
		return true
	end
	local equals = method(a, "equals")
	if equals then
		return equals(a, b)
	end
	return false
end

-- String.valueOf: "null", a string as it is, a number as Integer's or Float's toString writes it (by the rules in
-- the header), a boolean, or the class's toString. Without one, Java writes ClassName@hash: here Object@hash.
function Obj.toString(x: any): string
	local t = type(x)
	if x == nil then
		return "null"
	elseif t == "string" then
		return x
	elseif t == "number" then
		if isIntegral(x) then
			return string.format("%d", x)
		end
		return Num.floatToString(x)
	elseif t == "boolean" then
		return if x then "true" else "false"
	end
	local toString = method(x, "toString")
	if toString then
		return toString(x)
	end
	return `Object@{string.format("%x", Obj.identityHashCode(x) % TWO32)}`
end

-- Java's `x instanceof cls`: x's class, or a superclass of it (a class table's metatable), is cls.
function Obj.instanceOf(x: any, cls: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == cls then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- a.compareTo(b), Comparable's natural order: Float.compare for numbers (-0 below 0, NaN above everything),
-- String.compareTo for strings (the difference of the first UTF-16 code units that differ, or of the lengths),
-- false below true, and the class's own compareTo for anything else.
function Obj.compareTo(a: any, b: any): number
	local t = type(a)
	if t == "number" then
		if a < b then
			return -1
		elseif a > b then
			return 1
		end
		-- Equal, or NaN, or zeros of either sign: Float.compare orders by floatToIntBits.
		local abits, bbits = Num.floatToIntBits(a), Num.floatToIntBits(b)
		return if abits == bbits then 0 elseif abits < bbits then -1 else 1
	elseif t == "string" then
		if isAscii(a) and isAscii(b) then
			local n = math.min(#a, #b)
			for i = 1, n do
				local c1, c2 = string.byte(a, i), string.byte(b, i)
				if c1 ~= c2 then
					return c1 - c2
				end
			end
			return #a - #b
		end
		local u1, u2 = utf16(a), utf16(b)
		for i = 1, math.min(#u1, #u2) do
			if u1[i] ~= u2[i] then
				return u1[i] - u2[i]
			end
		end
		return #u1 - #u2
	elseif t == "boolean" then
		return if a == b then 0 elseif a then 1 else -1
	end
	local compareTo = method(a, "compareTo")
	if compareTo == nil then
		error(`{Obj.toString(a)} is not Comparable`, 2)
	end
	return compareTo(a, b)
end

return table.freeze(Obj)
