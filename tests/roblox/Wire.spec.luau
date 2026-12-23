--!strict
-- Rodustry: original file (GPL-3.0).
-- What goes over the Roblox layer's remotes: plain data as bytes (roblox/shared/Plain), and packets in a stream and in
-- bundles (roblox/shared/Frames).

local assert = require("../assert")
local Frames = require("../../roblox/shared/Frames")
local Plain = require("../../roblox/shared/Plain")
local Rand = require("../../src/core/arc/math/Rand")

local function bytes(size: number, seed: number): buffer
	local rand = Rand.new(seed)
	local out = buffer.create(size)
	for i = 0, size - 1 do
		buffer.writeu8(out, i, rand:randomInt(0, 255))
	end
	return out
end

local function texts(packets: { buffer }): { string }
	local out = {}
	for i, packet in packets do
		out[i] = buffer.tostring(packet)
	end
	return out
end

-- A list of a list of a list, or a record of a record of a record, so many deep.
local function deep(depth: number, record: boolean?): any
	local value: any = 1
	for _ = 1, depth do
		value = if record then { a = value } else { value }
	end
	return value
end

return {
	["plain data comes back as it was"] = function()
		for _, value in
			{
				true,
				false,
				0,
				-1,
				2147483647,
				-2147483648,
				2147483648,
				0.1,
				math.huge,
				-math.huge,
				1e300,
				"",
				"héllo\0",
				{},
				{ 1, "two", { 3 } },
				{ 0.5, 1, true, 2.5, "x" },
				{ type = "tileConfig", build = { x = 1, y = 2 }, value = { points = { { x = -1, y = 0 } } } },
				deep(Plain.MOST_DEPTH),
				deep(Plain.MOST_DEPTH, true),
			} :: { any }
		do
			assert.equal(Plain.decode(Plain.encode(value)), value)
		end
		local zero = Plain.decode(Plain.encode(-0))
		assert.equal(1 / zero, -math.huge)
		local nan = Plain.decode(Plain.encode(0 / 0))
		assert.truthy(nan ~= nan)
		local sent = bytes(300, 1)
		local got = Plain.decode(Plain.encode({ bytes = sent }))
		assert.equal(buffer.tostring(got.bytes), buffer.tostring(sent))
		assert.equal(buffer.len(Plain.encode(bytes(0, 1))), 5)
		-- An int takes four bytes after its tag, and any other number eight.
		for _, int in { 0, 1, 3, -7, 2147483647, -2147483648 } do
			assert.equal(buffer.len(Plain.encode(int)), 5, tostring(int))
		end
		for _, float in { 0.5, 2147483648, -2147483649, math.huge, -0 } do
			assert.equal(buffer.len(Plain.encode(float)), 9, tostring(float))
		end
		-- A record's fields go by their names, whatever order it was made in.
		assert.equal(
			buffer.tostring(Plain.encode({ g = true, c = false, f = true, a = true, e = true, b = true, d = true })),
			"\7\7\1a\1\1b\1\1c\0\1d\1\1e\1\1f\1\1g\1"
		)
		local wide = { [string.rep("n", 255)] = 1 }
		for i = 1, 254 do
			wide[`field {i}`] = i
		end
		assert.equal(Plain.decode(Plain.encode(wide)), wide)
		wide.more = 1
		assert.errors(function()
			Plain.encode(wide)
		end, "255 fields")
	end,

	["what isn't plain data can't be sent"] = function()
		for _, value in
			{
				function() end,
				{ a = function() end },
				{ [2] = 1 },
				{ [true] = 1 },
				{ [string.rep("a", 256)] = 1 },
			} :: { any }
		do
			assert.errors(function()
				Plain.encode(value)
			end, "Plain")
		end
	end,

	["bytes that are no value are nothing, wherever they are cut or changed"] = function()
		local good = Plain.encode({
			type = "clientSnapshot",
			x = 1.5,
			plans = { { x = 1, y = 2, block = "router", config = { bytes = bytes(20, 3) } } },
		})
		for size = 0, buffer.len(good) - 1 do
			local cut = buffer.create(size)
			buffer.copy(cut, 0, good, 0, size)
			assert.equal(Plain.decode(cut), nil, tostring(size))
		end
		local longer = buffer.create(buffer.len(good) + 1)
		buffer.copy(longer, 0, good)
		assert.equal(Plain.decode(longer), nil)
		assert.equal(Plain.decode(Plain.encode(deep(Plain.MOST_DEPTH + 1))), nil)
		assert.equal(Plain.decode(Plain.encode(deep(Plain.MOST_DEPTH + 1, true))), nil)
		-- Counts far past what is there take no memory.
		for tag = 4, 6 do
			local lie = buffer.create(5)
			buffer.writeu8(lie, 0, tag)
			buffer.writeu32(lie, 1, 4294967295)
			assert.equal(Plain.decode(lie), nil, tostring(tag))
		end
		assert.equal(Plain.decode(buffer.fromstring("\8")), nil)
		-- Noise never errors.
		for seed = 1, 3000 do
			local noise = bytes(1 + seed % 40, seed)
			buffer.writeu8(noise, 0, 6 + seed % 2)
			Plain.decode(noise)
			local changed = buffer.create(buffer.len(good))
			buffer.copy(changed, 0, good)
			buffer.writeu8(changed, seed % buffer.len(good), seed % 256)
			Plain.decode(changed)
		end
	end,

	["packets in a stream come whole and in order, however it is cut"] = function()
		assert.equal(Frames.stream({}), {})
		local sizes = { 0, 1, 5, 59991, 0, 60000, 200000, 3, 0 }
		local packets = {}
		for i, size in sizes do
			packets[i] = bytes(size, i)
		end
		local chunks = Frames.stream(packets)
		local total = 0
		for i, chunk in chunks do
			total += buffer.len(chunk)
			assert.equal(buffer.len(chunk), if i < #chunks then Frames.CHUNK else total % Frames.CHUNK)
		end
		assert.equal(total, 60000 * 2 + 200000 + 4 * #sizes)
		local reader = Frames.Reader.new()
		local got = {}
		for _, chunk in chunks do
			for _, packet in reader:read(chunk) do
				table.insert(got, packet)
			end
		end
		assert.equal(texts(got), texts(packets))
		-- Up to a chunk's length it is one.
		for over, count in { [-1] = 1, [0] = 1, [1] = 2 } do
			assert.equal(#Frames.stream({ buffer.create(Frames.CHUNK - 4 + over) }), count)
		end
		assert.equal(#Frames.stream({ buffer.create(2 * Frames.CHUNK - 4) }), 2)
		-- One reader reads one stream after another, and a byte at a time too.
		got = {}
		for _, chunk in Frames.stream({ bytes(3, 1), bytes(0, 1), bytes(7, 2) }) do
			for i = 0, buffer.len(chunk) - 1 do
				local one = buffer.create(1)
				buffer.copy(one, 0, chunk, i, 1)
				for _, packet in reader:read(one) do
					table.insert(got, packet)
				end
			end
		end
		assert.equal(texts(got), texts({ bytes(3, 1), bytes(0, 1), bytes(7, 2) }))
	end,

	["a stranger's stream ends at a packet longer than may be"] = function()
		local reader = Frames.Reader.new(5)
		local five, six = buffer.fromstring("12345"), buffer.fromstring("123456")
		assert.equal(#reader:read(Frames.stream({ five, five })[1]), 2)
		assert.equal(reader.broken, false)
		assert.equal(#reader:read(Frames.stream({ five, six, five })[1]), 1)
		assert.equal(reader.broken, true)
		assert.equal(reader:read(Frames.stream({ five })[1]), {})
	end,

	["packets go in as few bundles as hold them in order, none too large"] = function()
		assert.equal(Frames.bundle({}), {})
		assert.equal(Frames.fits(buffer.create(898)), true)
		assert.equal(Frames.fits(buffer.create(899)), false)
		local packets = {}
		for i, size in { 898, 448, 448, 1, 0, 895, 896, 30 } do
			packets[i] = bytes(size, i)
		end
		local bundles = Frames.bundle(packets)
		local sizes, got = {}, {}
		for i, bundle in bundles do
			sizes[i] = buffer.len(bundle)
			for _, packet in Frames.open(bundle) do
				table.insert(got, packet)
			end
		end
		assert.equal(sizes, { 900, 900, 5, 897, 898, 32 })
		assert.equal(texts(got), texts(packets))
	end,
}
