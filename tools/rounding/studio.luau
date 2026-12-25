--!strict
--!optimize 2
-- Rodustry: original file (GPL-3.0).
-- For a Script in ServerScriptService of an empty place in Roblox (docs/lanes/rounding.md): whether vector.create(x, 0).x has the bits of the
-- way with a third number there too, and what each takes. It prints two lines, after about a second.
local function long(x: number): number
	return vector.create(x, 0, 0).x
end
local function short(x: number): number
	return vector.create(x, 0).x
end

local bits, a, b = buffer.create(8), buffer.create(8), buffer.create(8)
local state, wrong = 2463534242, 0
for _ = 1, 500000 do
	for at = 0, 4, 4 do
		state = bit32.bxor(state, bit32.lshift(state, 13))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5))
		buffer.writeu32(bits, at, state)
	end
	local x = buffer.readf64(bits, 0)
	buffer.writef64(a, 0, long(x))
	buffer.writef64(b, 0, short(x))
	if buffer.readu32(a, 0) ~= buffer.readu32(b, 0) or buffer.readu32(a, 4) ~= buffer.readu32(b, 4) then
		wrong += 1
	end
end
print(`{wrong} of 500000 differ`)

local none, first, second = math.huge, math.huge, math.huge
for _ = 1, 10 do
	local x = 0
	local began = os.clock()
	for i = 1, 200000 do
		x = i * 0.1
		x = i * 0.1
		x = i * 0.1
		x = i * 0.1
	end
	none = math.min(none, os.clock() - began)
	began = os.clock()
	for i = 1, 200000 do
		x = long(i * 0.1)
		x = long(i * 0.1)
		x = long(i * 0.1)
		x = long(i * 0.1)
	end
	first = math.min(first, os.clock() - began + x * 0)
	began = os.clock()
	for i = 1, 200000 do
		x = short(i * 0.1)
		x = short(i * 0.1)
		x = short(i * 0.1)
		x = short(i * 0.1)
	end
	second = math.min(second, os.clock() - began)
end
local each = 1e9 / 800000
print(string.format("%.1f ns with a third number, %.1f without", (first - none) * each, (second - none) * each))
