--!strict
-- Rodustry: original file (GPL-3.0).
-- src/net/EntityDeltas.luau: whatever way its packets go, what a client reads is what the server wrote.
local EntityDeltas = require("../../src/net/EntityDeltas")
local PacketCodec = require("../../src/net/PacketCodec")
local Rand = require("../../src/core/arc/math/Rand")
local assert = require("../assert")

type Entity = { id: number, class: number, bytes: buffer }

-- The entities as upstream's entitySnapshot has them, and where each begins.
local function snapshot(entities: { Entity }): (buffer, { number })
	local size, starts = 0, {}
	for i, one in entities do
		starts[i] = size
		size += 5 + buffer.len(one.bytes)
	end
	local data = buffer.create(size)
	for i, one in entities do
		buffer.writeu32(data, starts[i], bit32.byteswap(one.id))
		buffer.writeu8(data, starts[i] + 4, one.class)
		buffer.copy(data, starts[i] + 5, one.bytes)
	end
	return data, starts
end

local function source(sync: number, entities: { Entity }): EntityDeltas.Source
	return EntityDeltas.source(sync, snapshot(entities))
end

local function texts(entities: { Entity }, from: number, to: number): string
	return buffer.tostring((snapshot(table.move(entities, from, to, 1, {}))))
end

local function said(writer: EntityDeltas.Writer, reader: EntityDeltas.Reader)
	local ranges = reader:received()
	for i = 1, #ranges, 2 do
		for n = 0, (ranges[i + 1] - ranges[i]) % 65536 do
			writer:received((ranges[i] + n) % 65536)
		end
	end
end

local function random(rand: any, size: number): buffer
	local bytes = buffer.create(size)
	for i = 0, size - 1 do
		buffer.writeu8(bytes, i, rand:randomInt(255))
	end
	return bytes
end

-- One entity of `size` bytes, sent and confirmed, then with `change` made to it: the second packet's length.
local function second(size: number, change: (bytes: buffer) -> buffer): number
	local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
	local one = { id = 70000, class = 3, bytes = random(Rand.new(size), size) }
	assert.equal(buffer.tostring(reader:read(writer:write(source(1, { one }))[1]) :: buffer), texts({ one }, 1, 1))
	said(writer, reader)
	local changed = { id = 70000, class = 3, bytes = change(one.bytes) }
	local packets = writer:write(source(2, { changed }))
	assert.equal(#packets, 1)
	local bytes, amount = reader:read(packets[1])
	assert.equal(amount, 1)
	assert.equal(buffer.tostring(bytes :: buffer), texts({ changed }, 1, 1), `{size}`)
	return buffer.len(packets[1])
end

local function copyOf(bytes: buffer, size: number?): buffer
	local out = buffer.create(size or buffer.len(bytes))
	buffer.copy(out, 0, bytes, 0, math.min(buffer.len(out), buffer.len(bytes)))
	return out
end

return {
	["no packet of upstream's begins as one of these does"] = function()
		assert.truthy(#PacketCodec.names() <= EntityDeltas.PACKET, "names() begins with id 0")
	end,

	["what hasn't changed isn't sent, and each byte that has is found"] = function()
		-- 5 of the packet, 3 of the id, 1 for the snapshot it is against, and a bit for each 64 bytes
		assert.equal(second(100, copyOf), 11)
		assert.equal(second(64, copyOf), 10)
		for _, size in { 2, 7, 8, 9, 63, 64, 65, 100 } do
			for at = 0, size - 1 do
				second(size, function(bytes)
					local out = copyOf(bytes)
					buffer.writeu8(out, at, bit32.bxor(buffer.readu8(out, at), 128))
					return out
				end)
			end
		end
		-- Two bytes of it: a group's mask, and them.
		assert.equal(
			second(100, function(bytes)
				local out = copyOf(bytes)
				buffer.writeu16(out, 40, bit32.bxor(buffer.readu16(out, 40), 0xffff))
				return out
			end),
			14
		)
	end,

	["an entity whose bytes are more or fewer than before is a difference too"] = function()
		assert.truthy(second(100, function(bytes)
			return copyOf(bytes, 120)
		end) <= 13)
		assert.truthy(second(100, function(bytes)
			return copyOf(bytes, 60)
		end) <= 12)
		second(100, function(bytes)
			local out = copyOf(bytes, 131)
			buffer.fill(out, 100, 7)
			return out
		end)
		second(9, function()
			return buffer.create(0)
		end)
	end,

	["one that is all new is sent whole, and takes no more than its head besides"] = function()
		assert.equal(
			second(300, function(bytes)
				local out = copyOf(bytes)
				for i = 0, 299 do
					buffer.writeu8(out, i, bit32.bxor(buffer.readu8(out, i), 255))
				end
				return out
			end),
			-- the packet's 5, the id's 3, 0, the class, and the length's 2
			5 + 3 + 1 + 1 + 2 + 300
		)
	end,

	["a difference that is no shorter isn't sent"] = function()
		-- As one it would be a byte for the groups, one for each of the three, and all 20.
		assert.equal(
			second(20, function(bytes)
				local out = copyOf(bytes)
				for i = 0, 19 do
					buffer.writeu8(out, i, bit32.bxor(buffer.readu8(out, i), 255))
				end
				return out
			end),
			5 + 3 + 1 + 1 + 1 + 20
		)
	end,

	["an entity of another class is whole, by the same id and bytes"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local bytes = random(Rand.new(1), 90)
		reader:read(writer:write(source(1, { { id = 5, class = 3, bytes = bytes } }))[1])
		said(writer, reader)
		local other = { id = 5, class = 4, bytes = bytes }
		local read = reader:read(writer:write(source(2, { other }))[1])
		assert.equal(buffer.tostring(read :: buffer) == texts({ other }, 1, 1), true)
	end,

	["where units are passed over, a late packet has no entity that newer bytes have come of"] = function()
		for _, spacing in { false, 200 } :: { number | false } do
			local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
			local function packet(sync: number, ids: { number }): buffer
				local entities = {}
				for i, id in ids do
					entities[i] = { id = id, class = 3, bytes = random(Rand.new(sync * 10 + id), 40) }
				end
				local from = source(sync, entities)
				from.spacing = if spacing then spacing else nil
				return writer:write(from)[1]
			end
			local first, late, last = packet(1, { 5, 6, 7 }), packet(2, { 5, 6, 7 }), packet(3, { 5 })
			local function read(data: buffer): ({ number }, number, number?)
				local bytes, count, told = reader:read(data)
				local ids = {}
				for at = 0, buffer.len(bytes :: buffer) - 1, 45 do
					table.insert(ids, bit32.byteswap(buffer.readu32(bytes :: buffer, at)))
				end
				return ids, count, told
			end
			local told = if spacing then spacing else nil
			assert.equal({ read(first) } :: any, { { 5, 6, 7 }, 3, told } :: any)
			assert.equal({ read(last) } :: any, { { 5 }, 1, told } :: any)
			-- 5 was told of since. The others weren't, and what is late is the newest of them.
			assert.equal(
				{ read(late) } :: any,
				{ if spacing then { 6, 7 } else { 5, 6, 7 }, if spacing then 2 else 3, told } :: any
			)
		end
	end,

	["the packet with the player's own unit goes first, and each is told of as itself"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local entities = {}
		for id = 1, 60 do
			entities[id] = { id = id, class = 3, bytes = random(Rand.new(id), 60) }
		end
		local own = 40
		local function first(from: EntityDeltas.Source, unit: number?): boolean
			local packets = writer:write(from, nil, unit)
			assert.truthy(#packets > 2, `{#packets}`)
			local bytes = reader:read(packets[1]) :: buffer
			said(writer, reader)
			return string.find(buffer.tostring(bytes), buffer.tostring(entities[own].bytes), 1, true) ~= nil
		end
		local from = source(1, entities)
		assert.equal(first(from, own), true)
		-- What is made once for all players is as it was for the next.
		assert.equal(first(from), false)
		-- Those that were in the packets that came, the own one's and the first, are not sent again, and all others are.
		local all = 0
		for _, packet in writer:write(source(2, entities)) do
			all += select(2, reader:read(packet)) :: number
		end
		assert.equal(all, 60)
	end,

	["with fresh, one that is read after a newer one has only what the newer hasn't"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local function packet(sync: number, ids: { number }): buffer
			local entities = {}
			for i, id in ids do
				entities[i] = { id = id, class = 3, bytes = random(Rand.new(sync * 10 + id), 40) }
			end
			return writer:write(source(sync, entities))[1]
		end
		local older, newer = packet(1, { 5, 6, 7 }), packet(2, { 5, 7 })
		assert.equal(select(2, reader:read(newer, true)), 2)
		local bytes, count = reader:read(older, true)
		assert.equal({ count, bit32.byteswap(buffer.readu32(bytes :: buffer, 0)) }, { 1, 6 })
	end,

	["what came late is kept by its age, not by when it came"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local packets = {}
		for sync = 1, 4 do
			packets[sync] = writer:write(source(sync, { { id = 5, class = 3, bytes = random(Rand.new(sync), 90) } }))[1]
		end
		for _, i in { 1, 4, 2, 3, 2 } do
			reader:read(packets[i])
		end
		local kept = {}
		for i, version in reader.versions[5] do
			kept[i] = version.sync
		end
		assert.equal(kept, { 1, 2, 3, 4 })
	end,

	["entities that are gone are forgotten, on both ends"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local rand = Rand.new(1)
		local stays = { id = 1, class = 3, bytes = random(rand, 40) }
		for sync = 1, 2000 do
			local passes = { id = 1 + sync, class = 3, bytes = random(rand, 40) }
			for _, packet in writer:write(source(sync, { stays, passes })) do
				assert.truthy(reader:read(packet) ~= nil)
			end
			said(writer, reader)
		end
		local known, versions = 0, 0
		for _ in writer.known do
			known += 1
		end
		for _ in reader.versions do
			versions += 1
		end
		assert.truthy(known <= 2 * EntityDeltas.KEEP + 3, `{known}`)
		assert.truthy(versions <= 256 + 4 * EntityDeltas.KEEP + 2, `{versions}`)
		assert.truthy(#writer.order <= 256 + EntityDeltas.KEEP + 2, `{#writer.order}`)
		assert.truthy(writer.known[1] ~= nil and reader.versions[1] ~= nil)
	end,

	["whatever is lost, late or twice, a client reads what was written"] = function()
		for seed = 1, 6 do
			local rand = Rand.new(seed)
			local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
			-- So that the numbers wrap around on the way.
			writer.number = 65536 - 200
			local before = 65536 - 100
			local entities: { Entity } = {}
			for i = 1, 40 do
				-- ids of a game that has gone on for long, not in order
				entities[i] =
					{ id = rand:randomInt(2000000000), class = rand:randomInt(40), bytes = random(rand, 20 + i * 3) }
			end
			local late: { { packet: buffer, text: string, sync: number, due: number } } = {}
			local written, wrote, unread, read = 0, 0, 0, 0
			for sync = 1, 400 do
				for _ = 1, 60 do
					local one = entities[rand:randomInt(1, #entities)]
					local bytes = copyOf(one.bytes)
					if rand:chance(0.05) then
						bytes = copyOf(bytes, rand:randomInt(1, 160))
					end
					buffer.writeu8(bytes, rand:randomInt(buffer.len(bytes) - 1), rand:randomInt(255))
					one.bytes = bytes
				end
				if rand:chance(0.1) then
					-- One goes, another comes; at times by the id of one that was.
					local at = rand:randomInt(1, #entities)
					local id = if rand:chance(0.5) then entities[at].id else rand:randomInt(2000000000)
					entities[at] = { id = id, class = rand:randomInt(40), bytes = random(rand, 90) }
				end
				-- As upstream does, a snapshot of 800 bytes and what goes over.
				local from = 1
				while from <= #entities do
					local to, size = from - 1, 0
					while size <= 800 and to < #entities do
						to += 1
						size += 5 + buffer.len(entities[to].bytes)
					end
					local at = from
					for _, packet in writer:write(source(before + sync, table.move(entities, from, to, 1, {}))) do
						local sent = writer.sent[writer.number]
						local all = writer.sent[buffer.readu16(packet, 1)]
						assert.truthy(sent ~= nil and all ~= nil)
						local count = all.to - all.from + 1
						local text = texts(entities, at, at + count - 1)
						at += count
						assert.truthy(buffer.len(packet) <= EntityDeltas.FULL + 16)
						written += buffer.len(packet)
						wrote += #text
						if rand:chance(0.15) then
							continue
						end
						-- Some come late, some a good deal, and some twice.
						local due = sync + (if rand:chance(0.2) then rand:randomInt(8) else 0)
						table.insert(late, { packet = packet, text = text, sync = sync, due = due })
						if rand:chance(0.05) then
							table.insert(late, { packet = packet, text = text, sync = sync, due = due + 1 })
						end
					end
					assert.equal(at, to + 1)
					from = to + 1
				end
				local left = {}
				for _, one in late do
					if one.due > sync then
						table.insert(left, one)
						continue
					end
					local bytes = reader:read(one.packet)
					if bytes == nil then
						unread += 1
						-- Only one that came after newer ones, which is of no use any more.
						assert.truthy(one.sync < sync, `seed {seed}, snapshot {sync}`)
					else
						read += 1
						assert.equal(buffer.tostring(bytes) == one.text, true, `seed {seed}, snapshot {sync}`)
					end
				end
				late = left
				-- What the client says takes a while, and at times it says nothing for long.
				if sync % 3 == 0 and (sync < 200 or sync > 260) then
					said(writer, reader)
				end
			end
			assert.truthy(read > 1000, `{read}`)
			assert.truthy(unread > 0 and unread < read / 5, `{unread} of {read}`)
			assert.truthy(written < wrote * 0.6, `{written} of {wrote}`)
			-- What both ends keep is bounded.
			local kept = 0
			for _, versions in reader.versions do
				assert.truthy(#versions <= EntityDeltas.KEEP + 1)
				kept += 1
			end
			assert.truthy(kept < 200)
			local sent = 0
			for _ in writer.sent do
				sent += 1
			end
			assert.truthy(sent <= (EntityDeltas.KEEP + 1) * 12, `{sent}`)
		end
	end,

	["buildings come as blockSnapshot has them, and of what a client knows only what changed"] = function()
		local rand = Rand.new(3)
		-- Each its position, its block and its bytes, by rows as the server has them.
		local function data(all: { { x: number, y: number, block: number, bytes: buffer } }): (buffer, { number })
			local pieces, starts, at = {}, {}, 0
			for i, one in all do
				pieces[i] = string.pack(">I2I2I2", one.x, one.y, one.block) .. buffer.tostring(one.bytes)
				starts[i] = at
				at += #pieces[i]
			end
			return buffer.fromstring(table.concat(pieces)), starts
		end
		local all = {}
		for i = 0, 29 do
			all[i + 1] = { x = i * 26 % 800, y = 799 - i // 10, block = 300 + i, bytes = random(rand, 40) }
		end
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local sizes = {}
		for round = 0, 3 do
			local bytes, starts = data(all)
			local read, count, size = "", 0, 0
			for _, packet in writer:write(EntityDeltas.blocks(1 + round * 30, bytes, starts)) do
				assert.equal(buffer.readu8(packet, 0), EntityDeltas.BLOCKS)
				local part, amount = reader:read(packet)
				read ..= buffer.tostring(part :: buffer)
				count += amount
				size += buffer.len(packet)
			end
			assert.equal(count, 30)
			assert.equal(read == buffer.tostring(bytes), true)
			sizes[round + 1] = size
			said(writer, reader)
			buffer.writeu8(all[7].bytes, 20, round)
			if round == 1 then
				-- another block in its place
				all[9].block = 12
			end
		end
		assert.truthy(sizes[1] > 30 * 42 and sizes[2] < 30 * 6 and sizes[3] < 30 * 6 and sizes[4] < 30 * 6)
		-- An entity and the state by the same id are others.
		local one = { id = all[1].y * 32768 + all[1].x, class = 0, bytes = random(rand, 42) }
		assert.equal(buffer.tostring(reader:read(writer:write(source(95, { one }))[1]) :: buffer), texts({ one }, 1, 1))
	end,

	["buildings that a client doesn't have come a few at a time, each in its turn, and none is said to have come"] = function()
		local rand = Rand.new(3)
		local parts, starts = {}, {}
		for i = 0, 199 do
			parts[i + 1] = string.pack(">I2I2I2", i, 5, 9) .. buffer.tostring(random(rand, 44))
			starts[i + 1] = i * 50
		end
		local bytes = buffer.fromstring(table.concat(parts))
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local got = 0
		for round = 1, 6 do
			local size, now = 0, {}
			for _, packet in writer:write(EntityDeltas.blocks(round * 30, bytes, starts)) do
				size += buffer.len(packet)
				assert.truthy(buffer.len(packet) <= EntityDeltas.FULL + 16)
				local part, amount = reader:read(packet)
				assert.truthy(amount > 0)
				for i = 0, amount - 1 do
					local text = buffer.readstring(part :: buffer, i * 50, 50)
					local x = string.unpack(">I2", text)
					assert.equal(text == parts[x + 1], true)
					now[x] = true
				end
			end
			said(writer, reader)
			local count = 0
			for _ in now do
				count += 1
			end
			-- All those that it had, and some more.
			assert.truthy(count == 200 or count >= got + 40, `{got} and then {count}`)
			-- With the head of each, and one that goes over.
			assert.truthy(size <= EntityDeltas.MOST_WHOLE + 46 + 44 * 4 + 20 + got * 5, `{size}`)
			got = count
		end
		assert.equal(got, 200)
	end,

	["a building is known for the rounds that it takes to be written again"] = function()
		local function size(later: number): number
			local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
			local bytes = buffer.create(60)
			reader:read(writer:write(EntityDeltas.blocks(1, bytes, { 0 }))[1])
			said(writer, reader)
			-- With others meanwhile, more than the reader has between two looks at what is gone.
			for sync = 2, later do
				for id = 1, 2 do
					reader:read(writer:write(source(sync, { { id = id, class = 1, bytes = bytes } }))[1])
				end
			end
			local packet = writer:write(EntityDeltas.blocks(1 + later, bytes, { 0 }))[1]
			assert.truthy(reader:read(packet) ~= nil)
			return buffer.len(packet)
		end
		assert.truthy(size(EntityDeltas.KEEP_BLOCKS) < 16)
		assert.truthy(size(EntityDeltas.KEEP_BLOCKS + 1) > 60)
	end,

	["the state comes as the packet it is, and only what changed of it"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local state = random(Rand.new(5), 100)
		for sync = 1, 3 do
			buffer.writeu8(state, 9, sync)
			local packet = writer:write(EntityDeltas.state(sync, copyOf(state)))[1]
			assert.equal(buffer.readu8(packet, 0), EntityDeltas.STATE)
			assert.equal(buffer.tostring((reader:read(packet)) :: buffer), buffer.tostring(state))
			assert.truthy(if sync == 1 then buffer.len(packet) > 100 else buffer.len(packet) < 14)
			said(writer, reader)
		end
		-- An entity may have its id.
		assert.truthy(buffer.len(writer:write(source(4, { { id = 0, class = 0, bytes = copyOf(state) } }))[1]) > 100)
	end,

	["a client that says nothing is sent all, always"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local one = { id = 5, class = 3, bytes = random(Rand.new(1), 90) }
		for sync = 1, 100 do
			local packet = writer:write(source(sync, { one }))[1]
			assert.equal(buffer.len(packet), 5 + 1 + 1 + 1 + 1 + 90)
			assert.truthy(reader:read(packet) ~= nil)
		end
		-- Once it does, no more. A number that was never sent, or long ago, changes nothing.
		writer:received(3)
		writer:received(4000)
		assert.equal(buffer.len(writer:write(source(101, { one }))[1]), 99)
		said(writer, reader)
		assert.truthy(buffer.len(writer:write(source(102, { one }))[1]) < 12)
	end,

	["what a client has said grows old"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local one = { id = 5, class = 3, bytes = random(Rand.new(1), 90) }
		reader:read(writer:write(source(1, { one }))[1])
		said(writer, reader)
		assert.truthy(buffer.len(writer:write(source(1 + EntityDeltas.KEEP, { one }))[1]) < 12)
		assert.equal(buffer.len(writer:write(source(2 + EntityDeltas.KEEP, { one }))[1]), 99)
	end,

	["two clients who have the same are written the same difference, made once"] = function()
		local a, b = EntityDeltas.writer(), EntityDeltas.writer()
		local bytes = random(Rand.new(1), 90)
		local first = source(1, { { id = 5, class = 3, bytes = bytes } })
		for _, writer in { a, b } do
			writer:write(first)
			writer:received(1)
		end
		local after = source(2, { { id = 5, class = 3, bytes = copyOf(bytes) } })
		assert.equal(buffer.tostring(a:write(after)[1]), buffer.tostring(b:write(after)[1]))
		assert.equal(#after.made, 1)
		-- One who has nothing yet gets their own, and changes nothing for the others.
		assert.equal(buffer.len(EntityDeltas.writer():write(after)[1]), 99)
		assert.equal(#after.made, 2)
		b:write(after)
		assert.equal(#after.made, 2)
	end,

	["an entity longer than a packet goes alone"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local rand = Rand.new(4)
		local entities = {
			{ id = 1, class = 1, bytes = random(rand, 50) },
			{ id = 2, class = 1, bytes = random(rand, 5000) },
			{ id = 3, class = 1, bytes = random(rand, 50) },
		}
		local all = ""
		local packets = writer:write(source(1, entities))
		assert.equal(#packets, 3)
		for _, packet in packets do
			all ..= buffer.tostring((reader:read(packet)) :: buffer)
		end
		assert.equal(all == texts(entities, 1, 3), true)
	end,

	["a packet can't say that it holds more than it does"] = function()
		local function packet(...: number): buffer
			-- number 9, snapshot 2, and the entity 5
			local bytes = { EntityDeltas.PACKET, 9, 0, 2, 0, 10, ... }
			local out = buffer.create(#bytes)
			for i, byte in bytes do
				buffer.writeu8(out, i - 1, byte)
			end
			return out
		end
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		reader:read(writer:write(source(1, { { id = 5, class = 3, bytes = random(Rand.new(1), 90) } }))[1])
		local longer = "an entity is longer than its packet"
		-- whole, of 2 bytes where there is 1, and of some 34,000,000
		assert.errors(function()
			reader:read(packet(0, 3, 2, 1))
		end, longer)
		assert.errors(function()
			reader:read(packet(0, 3, 255, 255, 255, 16, 1))
		end, longer)
		-- against snapshot 1, of 65 bytes with 1 for the groups, and of 34,000,000
		assert.errors(function()
			reader:read(packet(3, 65, 0))
		end, longer)
		assert.errors(function()
			reader:read(packet(3, 255, 255, 255, 16, 0))
		end, longer)
		assert.errors(function()
			reader:read(packet(0, 3, 255, 255, 255, 255, 255, 255, 255, 1))
		end, "a number is too long")
		assert.equal((reader:read(packet(3, 64, 0))) ~= nil, true)
	end,

	["a packet that is cut or wrong is an error or nil, and makes nothing large"] = function()
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		local rand = Rand.new(9)
		local one = { id = 5, class = 3, bytes = random(rand, 90) }
		local first = writer:write(source(1, { one }))[1]
		reader:read(first)
		said(writer, reader)
		local changed = copyOf(one.bytes, 95)
		buffer.writeu8(changed, 50, 1)
		for _, packet in { first, writer:write(source(2, { { id = 5, class = 3, bytes = changed } }))[1] } do
			for _ = 1, 3000 do
				local cut = copyOf(packet, rand:randomInt(3, buffer.len(packet)))
				for _ = 1, rand:randomInt(3) do
					if buffer.len(cut) > 3 then
						buffer.writeu8(cut, rand:randomInt(3, buffer.len(cut) - 1), rand:randomInt(255))
					end
				end
				local ok, bytes = pcall(reader.read, reader, cut)
				if ok and bytes ~= nil then
					assert.truthy(buffer.len(bytes :: any) <= 64 * 200)
				end
			end
		end
	end,

	["a unit that is far from the view comes with every fifth snapshot, and at once if it isn't known or comes near"] = function()
		local NAN, far = 0 / 0, EntityDeltas.FAR
		local view = { viewX = 1000, viewY = 500, viewWidth = 400, viewHeight = 200 }
		-- By id: x, y and range. The view ends at 800 and 1200, 400 and 600, and what is near 160 further.
		local places: { [number]: { number } } = {
			[1] = { 1000, 500, 0 }, -- in the middle
			[2] = { 1360, 760, 0 }, -- just near
			[3] = { 1361, 500, 0 }, -- too far to the right
			[4] = { 1000, 239, 0 }, -- too far down
			[5] = { 1361, 500, 1 }, -- could shoot at what is near
			[6] = { 9000, 9000, 0 }, -- the player's own
			[7] = { NAN, NAN, NAN }, -- no unit
			[8] = { 639, 761, 0 }, -- far in both
		}
		local function sourceOf(sync: number): (EntityDeltas.Source, { [number]: string })
			local entities: { Entity }, flat, texts_ = {}, {}, {}
			for id = 1, 8 do
				-- Little changes, so that each is written against what the client is taken to have.
				local one = { id = id, class = 1, bytes = random(Rand.new(id), 20) }
				buffer.writeu8(one.bytes, 7, sync)
				entities[id], texts_[id] = one, buffer.tostring(one.bytes)
				table.move(places[id], 1, 3, #flat + 1, flat)
			end
			return EntityDeltas.source(sync, (snapshot(entities)), select(2, snapshot(entities)) :: any, flat), texts_
		end
		-- Which came, of a snapshot that is lost or not. What comes has to be what was written.
		local function go(writer: any, reader: any, sync: number, seen: any, lost: boolean?): { number }
			local now, bytesOf = sourceOf(sync)
			local came = {}
			for _, packet in writer:write(now, seen, 6) do
				if lost then
					continue
				end
				local bytes, amount = reader:read(packet)
				assert.equal(buffer.len(bytes), amount * 25)
				for i = 0, amount - 1 do
					local id = bit32.byteswap(buffer.readu32(bytes, i * 25))
					assert.equal(buffer.readstring(bytes, i * 25 + 5, 20) == bytesOf[id], true)
					table.insert(came, id)
				end
			end
			said(writer, reader)
			return came
		end
		local all = { 1, 2, 3, 4, 5, 6, 7, 8 }
		local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
		-- Nothing is known: all come, and again after a loss.
		assert.equal(go(writer, reader, 1, view, true), {})
		assert.equal(go(writer, reader, 2, view), all)
		for sync = 3, 3 + 2 * far do
			local expected = {}
			for id = 1, 8 do
				if (id ~= 3 and id ~= 4 and id ~= 8) or (id + sync) % far == 0 then
					table.insert(expected, id)
				end
			end
			assert.equal(go(writer, reader, sync, view), expected, `snapshot {sync}`)
		end
		-- The view moves: what is in it now comes with the next snapshot, whatever its turn.
		local moved = { viewX = 9000, viewY = 9000, viewWidth = 400, viewHeight = 200 }
		for sync = 20, 24 do
			for _, id in go(writer, reader, sync, moved) do
				assert.truthy(id == 6 or id == 7 or (id + sync) % far == 0, `{id} in {sync}`)
			end
		end
		places[3] = { 9000, 9000, 0 }
		for sync = 25, 29 do
			assert.truthy(table.find(go(writer, reader, sync, moved), 3) ~= nil)
		end
		-- A client that hasn't said what it sees gets all, and so does one whose numbers are none.
		for sync = 30, 44 do
			local unsaid: any = ({
				{ viewX = 0, viewY = 0, viewWidth = 0, viewHeight = 0 },
				{ viewX = NAN, viewY = NAN, viewWidth = 400, viewHeight = 200 },
			})[sync % 3]
			assert.equal(go(writer, reader, sync, unsaid), all)
		end
	end,

	["where units are passed over, what counts as near is twice as wide"] = function()
		local view = { viewX = 1000, viewY = 500, viewWidth = 400, viewHeight = 200 }
		for _, spacing in { false, 200 } :: { number | false } do
			local writer, reader = EntityDeltas.writer(), EntityDeltas.reader()
			for sync = 1, 3 do
				local entities = {}
				for id = 1, 3 do
					entities[id] = { id = id + 7, class = 1, bytes = random(Rand.new(sync * 10 + id), 20) }
				end
				local data, starts = snapshot(entities)
				-- The view ends at 1200: near, further than the margin, and further than twice that.
				local from = EntityDeltas.source(sync, data, starts, { 1359, 500, 0, 1519, 500, 0, 1521, 500, 0 })
				from.spacing = if spacing then spacing else nil
				local _, count = reader:read(writer:write(from, view)[1])
				-- All are new in the first, and it is nobody's turn in the third.
				if sync ~= 2 then
					assert.equal(count, if sync == 1 then 3 elseif spacing then 2 else 1)
				end
				said(writer, reader)
			end
		end
	end,

	["a snapshot of which a client gets nothing makes no packet, and clients with different views get their own"] = function()
		local function sourceOf(sync: number): EntityDeltas.Source
			local one = { id = 1, class = 1, bytes = random(Rand.new(sync), 20) }
			local data, starts = snapshot({ one })
			return EntityDeltas.source(sync, data, starts, { 5000, 5000, 0 })
		end
		local here = { viewX = 5000, viewY = 5000, viewWidth = 100, viewHeight = 100 }
		local there = { viewX = 0, viewY = 0, viewWidth = 100, viewHeight = 100 }
		local writers, readers = {}, {}
		for i = 1, 2 do
			writers[i], readers[i] = EntityDeltas.writer(), EntityDeltas.reader()
		end
		local got = { 0, 0 }
		for sync = 1, 21 do
			local now = sourceOf(sync)
			for i, view in { here, there } do
				local packets = writers[i]:write(now, view)
				for _, packet in packets do
					assert.equal((select(2, readers[i]:read(packet))), 1)
					got[i] += 1
				end
				said(writers[i], readers[i])
			end
		end
		-- The first, and then those in which it is its turn: 4, 9, 14 and 19.
		assert.equal(got, { 21, 5 })
	end,

	["the packets of one snapshot of upstream's make one source"] = function()
		local rand = Rand.new(5)
		local entities: { Entity } = {}
		for i = 1, 6 do
			entities[i] = { id = 10 * i, class = i, bytes = random(rand, 30) }
		end
		local flat = {}
		for i = 1, 18 do
			flat[i] = i
		end
		local whole = EntityDeltas.source(3, (snapshot(entities)), select(2, snapshot(entities)) :: any, flat)
		local parts
		for from = 1, 5, 2 do
			local data, starts = snapshot(table.move(entities, from, from + 1, 1, {}))
			local places = table.move(flat, from * 3 - 2, from * 3 + 3, 1, {})
			if parts == nil then
				parts = EntityDeltas.source(3, data, starts, places)
			else
				EntityDeltas.add(parts, data, starts, places)
			end
		end
		assert.equal(parts.places, whole.places)
		local one, other = EntityDeltas.writer():write(whole), EntityDeltas.writer():write(parts)
		assert.equal(#other, 1)
		assert.equal(buffer.tostring(other[1]) == buffer.tostring(one[1]), true)
	end,
}
