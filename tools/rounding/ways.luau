--!strict
-- Rodustry: original file (GPL-3.0).
-- What one rounding to a 32-bit float costs, interpreted, in each way that Luau has: lune run tools/rounding/ways. Half a minute.
-- Each way is a chunk of its own, compiled as Roblox does (level 2, no native code), whose loop does the work ten times over. A loop
-- that does the same without rounding is taken off.
local luau = require("@lune/luau")

local LOOPS, TURNS = 50000, 25

-- `head` comes before the loop, `each` is the line that is written ten times. x and y are floats that change, o an object.
local WAYS: { { name: string, head: string?, each: string } } = {
	{ name = "nothing (taken off below)", each = "z = x * y" },
	{ name = "nothing, once more", each = "z = x * y" },
	{
		name = "Num.f32(x), a frozen module's",
		head = "local Num = table.freeze({ f32 = function(x: number): number return vector.create(x, 0, 0).x end })",
		each = "z = Num.f32(x * y)",
	},
	{
		name = "local f32 = Num.f32, called",
		head = "local Num = table.freeze({ f32 = function(x: number): number return vector.create(x, 0, 0).x end })\nlocal f32 = Num.f32",
		each = "z = f32(x * y)",
	},
	{
		name = "a local function, put in place",
		head = "local function f32(x: number): number return vector.create(x, 0, 0).x end",
		each = "z = f32(x * y)",
	},
	{ name = "vector.create(x, 0, 0).x", each = "z = vector.create(x * y, 0, 0).x" },
	{ name = "vector.create(x, 0).x", each = "z = vector.create(x * y, 0).x" },
	{ name = "vector.create(x, x, x).x", each = "local w = x * y z = vector.create(w, w, w).x" },
	{
		name = "create = vector.create, a local",
		head = "local create = vector.create",
		each = "z = create(x * y, 0, 0).x",
	},
	{ name = "(x * ONE).x, ONE a vector", head = "local ONE = vector.one", each = "z = (x * y * ONE).x" },
	{ name = "(x * vector.one).x", each = "z = (x * y * vector.one).x" },
	{
		name = "that as a local function",
		head = "local function f32(x: number): number return (x * vector.one).x end",
		each = "z = f32(x * y)",
	},
	{
		name = "that as a function of a frozen module",
		head = "local Num = table.freeze({ f32 = function(x: number): number return (x * vector.one).x end })\nlocal f32 = Num.f32",
		each = "z = f32(x * y)",
	},
	{
		name = "vector.create(x, 0).x, a frozen module's",
		head = "local Num = table.freeze({ f32 = function(x: number): number return vector.create(x, 0).x end })\nlocal f32 = Num.f32",
		each = "z = f32(x * y)",
	},
	{
		name = "vector.create(x, 0).x, a local function",
		head = "local function f32(x: number): number return vector.create(x, 0).x end",
		each = "z = f32(x * y)",
	},
	{ name = "(ONE * x).x", head = "local ONE = vector.one", each = "z = (ONE * (x * y)).x" },
	{
		name = "vector.dot(create(x, 0, 0), X)",
		head = "local X = vector.create(1, 0, 0)",
		each = "z = vector.dot(x * y * X, X)",
	},
	{
		name = "buffer.writef32, readf32",
		head = "local b = buffer.create(4)",
		each = "buffer.writef32(b, 0, x * y) z = buffer.readf32(b, 0)",
	},
	{ name = "string.pack, unpack", each = "z = string.unpack('<f', string.pack('<f', x * y))" },
	{
		name = "Dekker: t = x * C, t - (t - x)",
		head = "local C = 536870913",
		each = "local w = x * y local t = w * C z = t - (t - w)",
	},
	-- for scale
	{
		name = "a call that does nothing",
		head = "local o = table.freeze({ f = function(x: number): number return x end })\nlocal f = o.f",
		each = "z = f(x * y)",
	},
	{ name = "a field read", head = "local o = { a = 1.5 }", each = "z = x * y w = o.a" },
	{ name = "a field written", head = "local o = { a = 1.5 }", each = "z = x * y o.a = x" },
	{ name = "one product more", each = "z = x * y w = z * y" },
	-- two numbers at once: x += vx * d, both rounded after each step
	{ name = "two sums, no rounding", head = "local d = 1.5", each = "z = x + y * d w = y + x * d" },
	{
		name = "two sums, 4 f32 called",
		head = "local d = 1.5\nlocal Num = table.freeze({ f32 = function(x: number): number return vector.create(x, 0, 0).x end })\nlocal f32 = Num.f32",
		each = "z = f32(x + f32(y * d)) w = f32(y + f32(x * d))",
	},
	{
		name = "two sums, 4 in place",
		head = "local d = 1.5",
		each = "z = vector.create(x + vector.create(y * d, 0, 0).x, 0, 0).x w = vector.create(y + vector.create(x * d, 0, 0).x, 0, 0).x",
	},
	{
		name = "two sums, 4 times * vector.one",
		head = "local d = 1.5",
		each = "z = ((x + (y * d * vector.one).x) * vector.one).x w = ((y + (x * d * vector.one).x) * vector.one).x",
	},
	{
		name = "a sum read off a product: y * d * ONE",
		head = "local d = 1.5",
		each = "local v = y * d * vector.one z = v.x",
	},
	{ name = "two numbers rounded in one vector", each = "local v = vector.create(x * y, y * x) z = v.x w = v.y" },
	{
		name = "two sums, as vectors",
		head = "local d = 1.5",
		each = "local v = vector.create(x, y, 0) + vector.create(y, x, 0) * d z = v.x w = v.y",
	},
}

local function chunk(way: { name: string, head: string?, each: string }): () -> number
	local source = table.concat({
		way.head or "",
		"return function()",
		"local x, y, z, w = 1.25, 0.1, 0, 0",
		"local began = os.clock()",
		`for i = 1, {LOOPS} do`,
		"x = i",
		string.rep(`do {way.each} end\n`, 10),
		"end",
		`return (os.clock() - began) * 1e9 / {LOOPS * 10} + (z + w) * 0`,
		"end",
	}, "\n")
	local bytecode = luau.compile(source, { optimizationLevel = 2, debugLevel = 1 })
	return (luau.load(bytecode, { debugName = way.name, codegenEnabled = false }) :: any)()
end

local runs, least = {}, {}
for i, way in WAYS do
	runs[i], least[i] = chunk(way), math.huge
end
-- in turns, so that a slow moment of the machine has them all
for _ = 1, TURNS do
	for i, run in runs do
		least[i] = math.min(least[i], run())
	end
end
print("ns each, the least of the turns, without the loop's own")
for i, way in WAYS do
	print(string.format("%-36s %6.1f", way.name, if i == 1 then least[1] else least[i] - least[1]))
end
