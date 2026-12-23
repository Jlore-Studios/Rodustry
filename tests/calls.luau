--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays the calls a Java class answered (tools/extract/Vectors.java, Calls) against the port's module, and lists
-- each call whose result differs from Java's in any bit: a float must be the same float, -0 apart from 0, and an int
-- must not be -0. NaN matches any NaN, since Java and Luau may set different payloads.
--
-- A call's sig types its arguments and, after '>', its result: F float (its bits), D double (16 hex digits of its
-- bits), I int, J long (16 hex digits, passed to the port as hi, lo and returned as hi, lo), N a long the port takes
-- as a number, Z boolean, A a float[] (an array of bits, passed and returned as a Luau array), K an int[] (a Luau
-- array of ints), S a string, and E a double Math.pow made, written as D is but held to an ulp: Java lets Math.pow be an
-- ulp off the exact power's nearest double, and HotSpot's x86 intrinsic is where C's pow isn't. A spec adds its own types (Vec2's V, say) through options.types. A call with no
-- arguments to a name the module holds as a value reads that value. A name in options.hooks is run with the decoded
-- arguments instead of called. A call Java threw on has "error" (the exception's class) in place of "out", and the
-- port must error on it too.

local Long = require("../src/core/java/Long")

local scratch = buffer.create(8)

-- A type a spec adds: how to turn its JSON into an argument, and how to check a result of it against its JSON.
export type Type = {
	decode: (any) -> any,
	check: ((results: { any }, want: any) -> (boolean, string))?,
}

export type Options = {
	hooks: { [string]: (...any) -> () }?,
	types: { [string]: Type }?,
}

local function float(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local function double(hex: string): number
	local hi, lo = Long.fromHex(hex)
	buffer.writeu32(scratch, 0, lo)
	buffer.writeu32(scratch, 4, hi)
	return buffer.readf64(scratch, 0)
end

-- The doubles one ulp either side of x, by its bits.
local function neighbors(x: number): (number, number)
	buffer.writef64(scratch, 0, x)
	local lo, hi = buffer.readu32(scratch, 0), buffer.readu32(scratch, 4)
	local uhi, ulo = Long.add(hi, lo, 0, 1)
	local dhi, dlo = Long.sub(hi, lo, 0, 1)
	buffer.writeu32(scratch, 0, ulo)
	buffer.writeu32(scratch, 4, uhi)
	local up = buffer.readf64(scratch, 0)
	buffer.writeu32(scratch, 0, dlo)
	buffer.writeu32(scratch, 4, dhi)
	return up, buffer.readf64(scratch, 0)
end

local function show(x: any): string
	if type(x) == "number" then
		if x == 0 and 1 / x < 0 then
			return "-0"
		end
		return string.format("%.17g", x)
	end
	return tostring(x)
end

-- Appends the decoded value of type t to args: two values for a long.
local function decode(t: string, v: any, args: { any }, types: { [string]: Type })
	if types[t] then
		table.insert(args, types[t].decode(v))
	elseif t == "F" then
		table.insert(args, float(v))
	elseif t == "D" or t == "E" then
		table.insert(args, double(v))
	elseif t == "J" then
		local hi, lo = Long.fromHex(v)
		table.insert(args, hi)
		table.insert(args, lo)
	elseif t == "A" then
		local values = {}
		for i, bits in v do
			values[i] = float(bits)
		end
		table.insert(args, values)
	else
		table.insert(args, v)
	end
end

-- Whether the number got is exactly the number want: the same value, the same sign of zero, or both NaN.
local function same(got: any, want: number): boolean
	if type(got) ~= "number" then
		return false
	elseif want ~= want then
		return got ~= got
	elseif got ~= want then
		return false
	end
	return want ~= 0 or 1 / got == 1 / want
end

local function check(t: string, want: any, results: { any }, types: { [string]: Type }): (boolean, string)
	local got = results[1]
	local custom = types[t]
	if custom then
		return (custom.check :: any)(results, want)
	elseif t == "A" then
		local values = {}
		local ok = type(got) == "table" and #got == #want
		for i, bits in want do
			values[i] = show(float(bits))
			ok = ok and same(got[i], float(bits))
		end
		return ok, `\{{table.concat(values, ", ")}\}`
	elseif t == "K" then
		local ok = type(got) == "table" and #got == #want
		for i, value in want do
			ok = ok and same(got[i], value) and (value ~= 0 or 1 / got[i] > 0)
		end
		return ok, `\{{table.concat(want, ", ")}\}`
	elseif t == "F" then
		local value = float(want)
		return same(got, value), show(value)
	elseif t == "D" then
		local value = double(want)
		return same(got, value), show(value)
	elseif t == "E" then
		local value = double(want)
		local up, down = neighbors(value)
		local ok = same(got, value) or (value == value and value ~= 0 and (same(got, up) or same(got, down)))
		return ok, `{show(value)} or an ulp either side`
	elseif t == "I" then
		return same(got, want) and (want ~= 0 or 1 / got > 0), show(want)
	elseif t == "J" then
		local ok, hex = pcall(Long.toHex, results[1], results[2])
		return ok and hex == want, want
	end
	return got == want, show(want)
end

local calls = {}

calls.float = float
calls.double = double
calls.same = same
calls.show = show

-- The failures, as lines, and the names the calls covered.
function calls.replay(module: { [string]: any }, list: { any }, options: Options?): ({ string }, { [string]: boolean })
	local hooks = options and options.hooks
	local types = options and options.types or {}
	local failures: { string } = {}
	local covered: { [string]: boolean } = {}
	for _, call in list do
		local sig = call.sig :: string
		local arrow = string.find(sig, ">", 1, true) :: number
		local args: { any } = {}
		for i, v in call.args do
			decode(string.sub(sig, i, i), v, args, types)
		end
		local hook = hooks and hooks[call.fn]
		if hook then
			hook(table.unpack(args))
			continue
		end
		covered[call.fn] = true
		local target = module[call.fn]
		if call.error ~= nil then
			if pcall(target, table.unpack(args)) then
				table.insert(failures, `{call.fn}({#args} arguments) returned, Java threw {call.error}`)
			end
			continue
		end
		local results: { any }
		if type(target) == "function" then
			results = table.pack(target(table.unpack(args)))
		else
			results = { target }
		end
		local ok, want = check(string.sub(sig, arrow + 1, arrow + 1), call.out, results, types)
		if not ok then
			local shown = {}
			for i, v in args do
				shown[i] = if type(v) == "table" then tostring(v) else show(v)
			end
			local gotShown = {}
			for i = 1, math.max(results.n or #results, 1) do
				local v = results[i]
				gotShown[i] = if type(v) == "table" and getmetatable(v) == nil then "{...}" else show(v)
			end
			table.insert(
				failures,
				`{call.fn}({table.concat(shown, ", ")}) gave {table.concat(gotShown, ", ")}, Java {want}`
			)
		end
	end
	return failures, covered
end

-- The first few failures and how many there were, for an assertion message.
function calls.summary(failures: { string }, limit: number?): string
	local lines = {}
	for i = 1, math.min(#failures, limit or 12) do
		lines[i] = "  " .. failures[i]
	end
	return `{#failures} calls differ from Java:\n{table.concat(lines, "\n")}`
end

return table.freeze(calls)
