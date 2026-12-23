--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Entity snapshots as what has changed since one that the client is known to have. Upstream sends each entity whole in
-- every snapshot, and most of its bytes are those of the last one. Here the client says which packets it got, and each
-- entity is written against the newest bytes of it that this client has, or whole if there are none. A lost packet is
-- never said to have come, so nothing is ever written against it, and nothing has to be sent again.
--
-- A packet, whose first byte no packet of PacketCodec has:
--   u8 PACKET, u16 its number (one more than the last, for this client), u16 the snapshot it is of (the server's count),
--   then until its end, for each entity:
--   varint   its id less that of the entity before, zigzag
--   varint   0: whole. Then u8 its class, varint its length, and its bytes.
--            else 2 * n + changed: against its bytes in the snapshot n before this one. Then varint its length, if
--            changed is 1, and the bytes that differ: a bit for each eight groups' worth of bytes (from the lowest), and for each
--            group that differs a byte with a bit for each of its bytes, and those bytes. What the older bytes are too
--            short for counts as 0.
-- "Its bytes" are what its writeSync writes, without the id and the class before them. An entity is in a snapshot once.
--
-- But for its number, a packet is the same for all clients who have the same, and most have: it is made once for them.
local EntityDeltas = {}

EntityDeltas.PACKET = 255
-- The length from which a packet takes no further entity. What an unreliable event of Roblox takes is some 960.
EntityDeltas.FULL = 900
-- For how many snapshots a client's version of an entity can still be written against. A reader keeps as many of each, so
-- it always has the one that is meant.
EntityDeltas.KEEP = 30

local NUMBERS = 65536
-- The bytes before the first entity.
local FIRST = 5
-- The most bytes the head of an entity takes: three varints and its class.
local HEAD = 16

--#region bytes

local function writeVarint(out: buffer, at: number, value: number): number
	while value >= 128 do
		buffer.writeu8(out, at, value % 128 + 128)
		value //= 128
		at += 1
	end
	buffer.writeu8(out, at, value)
	return at + 1
end

local function readVarint(data: buffer, at: number): (number, number)
	local value, scale = 0, 1
	while true do
		local byte = buffer.readu8(data, at)
		at += 1
		value += byte % 128 * scale
		if byte < 128 then
			return value, at
		end
		scale *= 128
		if scale > 2 ^ 35 then
			error("EntityDeltas: a number is too long", 0)
		end
	end
end

-- The bytes of `now` that aren't `before`'s. Returns nil if that is no shorter than all of them.
local function difference(before: buffer, now: buffer): buffer?
	local size, had = buffer.len(now), buffer.len(before)
	local groups = (size + 7) // 8
	local at = (groups + 7) // 8
	-- One group more than fits, so that the loop needs no check of its own.
	local out = buffer.create(at + size + 9)
	for group = 0, groups - 1 do
		local from = group * 8
		local to = math.min(from + 8, size)
		if
			to <= had
			and to - from == 8
			and buffer.readu32(before, from) == buffer.readu32(now, from)
			and buffer.readu32(before, from + 4) == buffer.readu32(now, from + 4)
		then
			continue
		end
		local mask, bit, start = 0, 1, at
		for i = from, to - 1 do
			local byte = buffer.readu8(now, i)
			if byte ~= (if i < had then buffer.readu8(before, i) else 0) then
				mask += bit
				at += 1
				buffer.writeu8(out, at, byte)
			end
			bit *= 2
		end
		if mask ~= 0 then
			buffer.writeu8(out, start, mask)
			at += 1
			local index = group // 8
			buffer.writeu8(out, index, buffer.readu8(out, index) + 2 ^ (group % 8))
			if at >= size then
				return nil
			end
		end
	end
	if at >= size then
		return nil
	end
	local exact = buffer.create(at)
	buffer.copy(exact, 0, out, 0, at)
	return exact
end

-- `before` with the difference at `at` of `data` put in, `size` bytes of it, and where the difference ends.
local function apply(before: buffer, size: number, data: buffer, at: number): (buffer, number)
	local out = buffer.create(size)
	buffer.copy(out, 0, before, 0, math.min(size, buffer.len(before)))
	local groups = (size + 7) // 8
	local top = at
	at += (groups + 7) // 8
	for group = 0, groups - 1 do
		if bit32.btest(buffer.readu8(data, top + group // 8), 2 ^ (group % 8)) then
			local mask = buffer.readu8(data, at)
			at += 1
			for i = 0, 7 do
				if bit32.btest(mask, 2 ^ i) then
					buffer.writeu8(out, group * 8 + i, buffer.readu8(data, at))
					at += 1
				end
			end
		end
	end
	return out, at
end

--#endregion
--#region the server's side

-- An entity as one snapshot had it, the same table for every client who got it.
type Version = { sync: number, class: number, bytes: buffer }
-- A packet for those who have `known` of its entities (false for none), from the first of them to the last.
type Made = { known: { Version | false }, from: number, to: number, data: buffer }

-- What the server wrote as one entity snapshot, for however many clients.
export type Source = {
	-- which of the server's snapshots it is of, counted up
	sync: number,
	ids: { number },
	versions: { Version },
	-- each entity against an older version of it, once that was asked for: false if it is no shorter
	deltas: { { [Version]: buffer | false } },
	made: { { Made } },
}

-- data is entitySnapshot's, and starts says where in it each entity begins.
function EntityDeltas.source(sync: number, data: buffer, starts: { number }): Source
	local source: Source = { sync = sync, ids = {}, versions = {}, deltas = {}, made = {} }
	for i, from in starts do
		local to = starts[i + 1] or buffer.len(data)
		local bytes = buffer.create(to - from - 5)
		buffer.copy(bytes, 0, data, from + 5, to - from - 5)
		source.ids[i] = bit32.byteswap(buffer.readu32(data, from))
		source.versions[i] = { sync = sync, class = buffer.readu8(data, from + 4), bytes = bytes }
		source.deltas[i] = {}
	end
	return source
end

local Writer = {}
Writer.__index = Writer

export type Writer = typeof(setmetatable(
	{} :: {
		-- the number of the last packet
		number: number,
		-- the packets that may still be said to have come, and the numbers of those, from the oldest
		sent: { [number]: { source: Source, from: number, to: number } },
		order: { number },
		oldest: number,
		-- the newest that the client has, by the entity's id
		known: { [number]: Version },
		swept: number,
	},
	Writer
))

function EntityDeltas.writer(): Writer
	return setmetatable({
		number = 0,
		sent = {},
		order = {},
		oldest = 1,
		known = {},
		swept = 0,
	}, Writer) :: any
end

-- How much later the second of two numbers is than the first, both of which begin again at NUMBERS.
local function after(first: number, second: number): number
	return (second - first) % NUMBERS
end

-- Forgets what is too old to be written against.
local function sweep(self: Writer, sync: number)
	if sync == self.swept then
		return
	end
	self.swept = sync
	local order = self.order
	while self.oldest <= #order and self.sent[order[self.oldest]].source.sync < sync - EntityDeltas.KEEP do
		self.sent[order[self.oldest]] = nil
		self.oldest += 1
	end
	if self.oldest > 256 then
		self.order = table.move(order, self.oldest, #order, 1, {})
		self.oldest = 1
	end
	if sync % EntityDeltas.KEEP == 0 then
		for id, version in self.known do
			if version.sync < sync - EntityDeltas.KEEP then
				self.known[id] = nil
			end
		end
	end
end

-- What the client has of the snapshot's entities that they can be written against, into `known`.
local function versionsOf(self: Writer, source: Source, known: { Version | false })
	local oldest = source.sync - EntityDeltas.KEEP
	local versions = source.versions
	for i, id in source.ids do
		local version = self.known[id]
		known[i] = if version ~= nil
				and version.sync >= oldest
				and version.class == versions[i].class
			then version
			else false
	end
end

local function make(source: Source, known: { Version | false }): { Made }
	local all: { Made } = {}
	local count = #source.ids
	local from = 1
	while from <= count do
		local out = buffer.create(EntityDeltas.FULL + HEAD)
		buffer.writeu8(out, 0, EntityDeltas.PACKET)
		buffer.writeu16(out, 3, source.sync % NUMBERS)
		local at, last, i = FIRST, 0, from
		while i <= count do
			local id, now = source.ids[i], source.versions[i]
			local version: Version? = (known[i] or nil) :: any
			local delta: any = false
			if version ~= nil then
				delta = source.deltas[i][version]
				if delta == nil then
					delta = difference(version.bytes, now.bytes) or false
					source.deltas[i][version] = delta
				end
			end
			local body: buffer = delta or now.bytes
			if at + buffer.len(body) > EntityDeltas.FULL then
				if i > from then
					break
				end
				-- One that is longer than a packet should be, alone.
				local longer = buffer.create(at + HEAD + buffer.len(body))
				buffer.copy(longer, 0, out, 0, at)
				out = longer
			end
			local step = id - last
			at = writeVarint(out, at, if step >= 0 then step * 2 else -step * 2 - 1)
			local size = buffer.len(now.bytes)
			if version ~= nil and delta then
				local changed = buffer.len(version.bytes) ~= size
				at = writeVarint(out, at, (source.sync - version.sync) * 2 + (if changed then 1 else 0))
				if changed then
					at = writeVarint(out, at, size)
				end
			else
				at = writeVarint(out, at, 0)
				buffer.writeu8(out, at, now.class)
				at = writeVarint(out, at + 1, size)
			end
			buffer.copy(out, at, body)
			at += buffer.len(body)
			last = id
			i += 1
		end
		local data = buffer.create(at)
		buffer.copy(data, 0, out, 0, at)
		table.insert(all, { known = known, from = from, to = i - 1, data = data })
		from = i
	end
	return all
end

local function same(a: { Version | false }, b: { Version | false }): boolean
	for i, version in a do
		if version ~= b[i] then
			return false
		end
	end
	return true
end

local scratch: { Version | false } = {}

-- The packets that bring this client the snapshot: one, or two where what is whole takes more room than it did.
function Writer.write(self: Writer, source: Source): { buffer }
	sweep(self, source.sync)
	table.clear(scratch)
	versionsOf(self, source, scratch)
	local all: { Made }? = nil
	for _, made in source.made do
		if same(scratch, made[1].known) then
			all = made
			break
		end
	end
	if all == nil then
		all = make(source, table.clone(scratch))
		table.insert(source.made, all :: { Made })
	end
	local packets: { buffer } = {}
	for i, made in all :: { Made } do
		self.number = after(0, self.number + 1)
		local packet = buffer.create(buffer.len(made.data))
		buffer.copy(packet, 0, made.data)
		buffer.writeu16(packet, 1, self.number)
		packets[i] = packet
		self.sent[self.number] = { source = source, from = made.from, to = made.to }
		table.insert(self.order, self.number)
	end
	return packets
end

-- The client has got this packet. A number that wasn't sent, or long ago, says nothing.
function Writer.received(self: Writer, number: number)
	local packet = self.sent[number]
	if packet == nil then
		return
	end
	local source = packet.source
	for i = packet.from, packet.to do
		local id = source.ids[i]
		local known = self.known[id]
		if known == nil or known.sync < source.sync then
			self.known[id] = source.versions[i]
		end
	end
end

--#endregion
--#region the client's side

type Kept = { sync: number, class: number, bytes: buffer }

local Reader = {}
Reader.__index = Reader

export type Reader = typeof(setmetatable(
	{} :: {
		-- what came of each entity, by its id, from the oldest snapshot: KEEP + 1 at most
		versions: { [number]: { Kept } },
		-- the newest snapshot, or nil before the first
		newest: number?,
		-- those that came since received() was called
		came: { number },
		reads: number,
	},
	Reader
))

function EntityDeltas.reader(): Reader
	return setmetatable({
		versions = {},
		newest = nil :: number?,
		came = {},
		reads = 0,
	}, Reader) :: any
end

-- The entities' bytes as upstream's entitySnapshot has them, and how many entities, or nil if the packet can't be read:
-- one that came so late that what it is written against is gone. Newer ones have come then.
function Reader.read(self: Reader, data: buffer): (buffer?, number)
	local number, sync = buffer.readu16(data, 1), buffer.readu16(data, 3)
	local got: { { id: number, kept: Kept, base: number? } } = {}
	local at, id, size = FIRST, 0, 0
	while at < buffer.len(data) do
		local step, head
		step, at = readVarint(data, at)
		id += if step % 2 == 0 then step // 2 else -(step + 1) // 2
		head, at = readVarint(data, at)
		local class, length, bytes, base
		if head == 0 then
			class = buffer.readu8(data, at)
			length, at = readVarint(data, at + 1)
			-- before it is made: the length is only what the packet says
			if length > buffer.len(data) - at then
				error("EntityDeltas: an entity is longer than its packet", 0)
			end
			bytes = buffer.create(length)
			buffer.copy(bytes, 0, data, at, length)
			at += length
		else
			base = after(head // 2, sync)
			local from: Kept? = nil
			for _, kept in (self.versions[id] or {}) :: { Kept } do
				if kept.sync == base then
					from = kept
				end
			end
			if from == nil then
				return nil, 0
			end
			class, length = from.class, buffer.len(from.bytes)
			if head % 2 == 1 then
				length, at = readVarint(data, at)
				-- A difference takes a bit of its first bytes for every 64.
				if length > (buffer.len(data) - at) * 64 then
					error("EntityDeltas: an entity is longer than its packet", 0)
				end
			end
			bytes, at = apply(from.bytes, length, data, at)
		end
		size += 5 + length
		table.insert(got, { id = id, kept = { sync = sync, class = class, bytes = bytes }, base = base })
	end

	local out = buffer.create(size)
	at = 0
	for _, one in got do
		local kept = one.kept
		buffer.writeu32(out, at, bit32.byteswap(one.id))
		buffer.writeu8(out, at + 4, kept.class)
		buffer.copy(out, at + 5, kept.bytes)
		at += 5 + buffer.len(kept.bytes)
		-- The server writes against what it was written against or newer from here on. This one goes where its snapshot
		-- has it, and once: it may have come late, or twice.
		local left: { Kept } = {}
		local place = 1
		for _, other in (self.versions[one.id] or {}) :: { Kept } do
			if other.sync ~= sync and (one.base == nil or after(one.base, other.sync) < NUMBERS / 2) then
				table.insert(left, other)
				if after(other.sync, sync) < NUMBERS / 2 then
					place = #left + 1
				end
			end
		end
		table.insert(left, place, kept)
		if #left > EntityDeltas.KEEP + 1 then
			table.remove(left, 1)
		end
		self.versions[one.id] = left
	end
	table.insert(self.came, number)
	if self.newest == nil or after(self.newest, sync) < NUMBERS / 2 then
		self.newest = sync
	end
	self.reads += 1
	if self.reads % 256 == 0 then
		-- Entities that are gone: the server writes against nothing that old.
		for old, kept in self.versions do
			local age = after(kept[#kept].sync, self.newest :: number)
			if age > 4 * EntityDeltas.KEEP and age < NUMBERS / 2 then
				self.versions[old] = nil
			end
		end
	end
	return out, #got
end

-- The packets that came since this was last called, for the server: the first and the last of each run of them.
function Reader.received(self: Reader): { number }
	local came = self.came
	self.came = {}
	local ranges: { number } = {}
	for _, number in came do
		if #ranges > 0 and after(ranges[#ranges], number) == 1 then
			ranges[#ranges] = number
		else
			table.insert(ranges, number)
			table.insert(ranges, number)
		end
	end
	return ranges
end

--#endregion

return table.freeze(EntityDeltas)
