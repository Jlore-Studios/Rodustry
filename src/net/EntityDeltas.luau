--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Snapshots as what has changed since one that the client is known to have. Upstream sends each entity whole in
-- every snapshot, and most of its bytes are those of the last one. Here the client says which packets it got, and each
-- entity is written against the newest bytes of it that this client has, or whole if there are none. A lost packet is
-- never said to have come, so nothing is ever written against it, and nothing has to be sent again.
--
-- The snapshots of buildings and of the game's state go the same way, each as an "entity" of their own kind of packet. A client
-- then has upstream's bytes of every one of them, also of a building that is as it was: what a client makes of it meanwhile is
-- put right by each snapshot, as upstream's is.
--
-- A packet, whose first byte no packet of PacketCodec has:
--   u8 PACKET, BLOCKS or STATE, u16 its number (one more than the last, for this client), u16 the snapshot it is of (the server's count),
--   then until its end, for each entity:
--   varint   its id less that of the entity before, zigzag
--   varint   0: whole. Then u8 its class, varint its length, and its bytes.
--            else 2 * n + changed: against its bytes in the snapshot n before this one. Then varint its length, if
--            changed is 1, and the bytes that differ: a bit for each eight groups' worth of bytes (from the lowest), and for each
--            group that differs a byte with a bit for each of its bytes, and those bytes. What the older bytes are too
--            short for counts as 0.
-- "Its bytes" are what its writeSync writes, without the id and the class before them. An entity is in a snapshot once.
--
-- Of a building, the id is y * 32768 + x, the class 0, and "its bytes" are its block's id (u16) and what its writeSync writes.
-- The state's id and class are 0, and its bytes the whole packet stateSnapshot, as PacketCodec writes it.
--
-- A unit that a client neither sees nor could be shot at by in what it sees goes to it with every FAR-th snapshot only, but at once if the
-- client doesn't know it. Its interpolation takes the time between two of them as it is (EntityIO), so such a unit goes on evenly.
--
-- But for its number, a packet is the same for all clients who have the same, and most have: it is made once for them.
local EntityDeltas = {}

EntityDeltas.PACKET, EntityDeltas.BLOCKS, EntityDeltas.STATE = 255, 254, 253
-- The length from which a packet takes no further entity. What an unreliable event of Roblox takes is some 960.
EntityDeltas.FULL = 900
-- For how many snapshots a client's version of an entity can still be written against. A reader keeps as many of each, so
-- it always has the one that is meant.
EntityDeltas.KEEP = 30
-- The same for a building, which is in one of some thirty snapshots.
EntityDeltas.KEEP_BLOCKS = 150
-- From how many bytes on no further building goes whole, of those that a source has: a client who has just joined has them all from
-- the world it was sent, and a large base would fill its connection. The rest go the next times.
EntityDeltas.MOST_WHOLE = 2000

-- With which of the snapshots a unit goes that is far from what the client sees: every fifth is one a second.
EntityDeltas.FAR = 5
-- How much further than its range a unit has to be from what a client sees to count as far: twenty tiles. The fastest go
-- some that far in a second, as does a camera.
EntityDeltas.MARGIN = 160

local PACKET, BLOCKS, STATE = EntityDeltas.PACKET, EntityDeltas.BLOCKS, EntityDeltas.STATE
-- What both ends keep a version by: its id, and this more by its kind.
local KEYS: { [number]: number } = { [PACKET] = 0, [BLOCKS] = 2 ^ 40, [STATE] = 2 ^ 41 }
local ROW = 32768

local function keepOf(key: number): number
	return if key >= 2 ^ 40 and key < 2 ^ 41 then EntityDeltas.KEEP_BLOCKS else EntityDeltas.KEEP
end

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
-- What a client has of an entity: false for nothing, SKIP if this snapshot isn't to have it for this client.
type Known = Version | false
local SKIP: Version = table.freeze({ sync = 0, class = 0, bytes = buffer.create(0) })
-- A packet of a source's entities, from the first of them to the last, but for those in `left`.
type Made = { from: number, to: number, left: { [number]: boolean }?, data: buffer }

-- What the server wrote as one entity snapshot, for however many clients.
export type Source = {
	kind: number,
	-- which of the server's snapshots it is of, counted up
	sync: number,
	ids: { number },
	versions: { Version },
	-- each entity against an older version of it, once that was asked for: false if it is no shorter
	deltas: { { [Version]: buffer | false } },
	-- where each unit is and its range, three numbers for each entity. NaN for what isn't a unit, and nil if nothing is
	places: { number }?,
	-- its packets, for those who have `known` of its entities (false for none)
	made: { { known: { Known }, packets: { Made } } },
}

-- What a client sees, as NetConnection has it: the middle of its view and its size, which is 0 until it says one.
export type View = { viewX: number, viewY: number, viewWidth: number, viewHeight: number }

-- data is entitySnapshot's, and starts says where in it each entity begins.
function EntityDeltas.source(sync: number, data: buffer, starts: { number }, places: { number }?): Source
	local source: Source = { kind = PACKET, sync = sync, ids = {}, versions = {}, deltas = {}, made = {} }
	EntityDeltas.add(source, data, starts, places)
	return source
end

-- The entities of another entitySnapshot that belongs to the same: before any packet is made of it. Both have places, or neither.
function EntityDeltas.add(source: Source, data: buffer, starts: { number }, places: { number }?)
	local count = #source.ids
	for i, from in starts do
		local to = starts[i + 1] or buffer.len(data)
		local bytes = buffer.create(to - from - 5)
		buffer.copy(bytes, 0, data, from + 5, to - from - 5)
		source.ids[count + i] = bit32.byteswap(buffer.readu32(data, from))
		source.versions[count + i] = { sync = source.sync, class = buffer.readu8(data, from + 4), bytes = bytes }
		source.deltas[count + i] = {}
	end
	if places ~= nil then
		source.places = table.move(places, 1, #starts * 3, count * 3 + 1, source.places or {})
	end
end

-- Buildings, which data has as blockSnapshot does: each its position, its block and its bytes, from where starts says.
function EntityDeltas.blocks(sync: number, data: buffer, starts: { number }): Source
	local source: Source = { kind = BLOCKS, sync = sync, ids = {}, versions = {}, deltas = {}, made = {} }
	for i, from in starts do
		local to = starts[i + 1] or buffer.len(data)
		local bytes = buffer.create(to - from - 4)
		buffer.copy(bytes, 0, data, from + 4, to - from - 4)
		source.ids[i] = bit32.byteswap(buffer.readu16(data, from + 2)) // 65536 * ROW
			+ bit32.byteswap(buffer.readu16(data, from)) // 65536
		source.versions[i] = { sync = sync, class = 0, bytes = bytes }
		source.deltas[i] = {}
	end
	return source
end

-- The packet stateSnapshot, as its bytes.
function EntityDeltas.state(sync: number, data: buffer): Source
	local version: Version = { sync = sync, class = 0, bytes = data }
	return { kind = STATE, sync = sync, ids = { 0 }, versions = { version }, deltas = { {} }, made = {} }
end

local Writer = {}
Writer.__index = Writer

export type Writer = typeof(setmetatable(
	{} :: {
		-- the number of the last packet
		number: number,
		-- the packets that may still be said to have come, and the numbers of those, from the oldest
		sent: { [number]: { source: Source, from: number, to: number, left: { [number]: boolean }? } },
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
		for key, version in self.known do
			if version.sync < sync - keepOf(key) then
				self.known[key] = nil
			end
		end
	end
end

-- Whether the snapshot's i-th entity is a unit that is far from the view. All comparisons with NaN are false: what has no place isn't.
local function isFar(places: { number }, i: number, view: View): boolean
	local reach = places[i * 3] + EntityDeltas.MARGIN
	return math.abs(places[i * 3 - 2] - view.viewX) > view.viewWidth / 2 + reach
		or math.abs(places[i * 3 - 1] - view.viewY) > view.viewHeight / 2 + reach
end

-- What the client has of the snapshot's entities that they can be written against, into `known`.
local function versionsOf(self: Writer, source: Source, known: { Known }, view: View?, own: number?)
	local more = KEYS[source.kind]
	local oldest = source.sync - keepOf(more)
	local versions = source.versions
	for i, id in source.ids do
		local version = self.known[more + id]
		known[i] = if version ~= nil
				and version.sync >= oldest
				and version.class == versions[i].class
			then version
			else false
	end
	local places = source.places
	if places == nil or view == nil or view.viewWidth <= 0 or view.viewHeight <= 0 then
		return
	end
	for i, id in source.ids do
		if
			known[i] ~= false
			and id ~= own
			-- By its id, so that each snapshot has some of them.
			and (id + source.sync) % EntityDeltas.FAR ~= 0
			and isFar(places, i, view)
		then
			known[i] = SKIP
		end
	end
end

local function make(source: Source, known: { Known }): { Made }
	local all: { Made } = {}
	local count = #source.ids
	local from = 1
	local whole = 0
	while from <= count do
		local out = buffer.create(EntityDeltas.FULL + HEAD)
		buffer.writeu8(out, 0, source.kind)
		buffer.writeu16(out, 3, source.sync % NUMBERS)
		local at, last, i = FIRST, 0, from
		local left: { [number]: boolean }? = nil
		while i <= count do
			local id, now = source.ids[i], source.versions[i]
			local version: Version? = (known[i] or nil) :: any
			if version == SKIP then
				left = left or {}
				(left :: any)[i] = true
				i += 1
				continue
			end
			local delta: any = false
			if version ~= nil then
				delta = source.deltas[i][version]
				if delta == nil then
					delta = difference(version.bytes, now.bytes) or false
					source.deltas[i][version] = delta
				end
			end
			local body: buffer = delta or now.bytes
			if source.kind == BLOCKS and version == nil then
				if whole >= EntityDeltas.MOST_WHOLE then
					left = left or {}
					(left :: any)[i] = true
					i += 1
					continue
				end
			end
			if at + buffer.len(body) > EntityDeltas.FULL then
				if at > FIRST then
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
				whole += size
				at = writeVarint(out, at, 0)
				buffer.writeu8(out, at, now.class)
				at = writeVarint(out, at + 1, size)
			end
			buffer.copy(out, at, body)
			at += buffer.len(body)
			last = id
			i += 1
		end
		if at > FIRST then
			local data = buffer.create(at)
			buffer.copy(data, 0, out, 0, at)
			table.insert(all, { from = from, to = i - 1, left = left, data = data })
		end
		from = i
	end
	return all
end

local function same(a: { Known }, b: { Known }): boolean
	for i, version in a do
		if version ~= b[i] then
			return false
		end
	end
	return true
end

local scratch: { Known } = {}

-- The packets that bring this client the snapshot: one, or two where what is whole takes more room than it did, or none where all of it
-- is far from its view. Its own unit, `own`, never is.
function Writer.write(self: Writer, source: Source, view: View?, own: number?): { buffer }
	sweep(self, source.sync)
	table.clear(scratch)
	versionsOf(self, source, scratch, view, own)
	local all: { Made }? = nil
	for _, made in source.made do
		if same(scratch, made.known) then
			all = made.packets
			break
		end
	end
	if all == nil then
		local known = table.clone(scratch)
		all = make(source, known)
		table.insert(source.made, { known = known, packets = all :: { Made } })
	end
	local packets: { buffer } = {}
	for i, made in all :: { Made } do
		self.number = after(0, self.number + 1)
		local packet = buffer.create(buffer.len(made.data))
		buffer.copy(packet, 0, made.data)
		buffer.writeu16(packet, 1, self.number)
		packets[i] = packet
		self.sent[self.number] = { source = source, from = made.from, to = made.to, left = made.left }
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
	local source, left = packet.source, packet.left
	local more = KEYS[source.kind]
	for i = packet.from, packet.to do
		if left ~= nil and left[i] then
			continue
		end
		local key = more + source.ids[i]
		local known = self.known[key]
		if known == nil or known.sync < source.sync then
			self.known[key] = source.versions[i]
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
		-- The last packet's number, the last snapshot of entities, and how many just before that didn't come, or not all of them.
		last: number?,
		entities: number?,
		lost: number,
		-- Whether a packet is missing since the last one of entities.
		gap: boolean,
	},
	Reader
))

function EntityDeltas.reader(): Reader
	return setmetatable({
		versions = {},
		newest = nil :: number?,
		came = {},
		reads = 0,
		last = nil :: number?,
		entities = nil :: number?,
		lost = 0,
		gap = false,
	}, Reader) :: any
end

-- Whether a packet is one of these, and not PacketCodec's.
function EntityDeltas.is(data: buffer): boolean
	return buffer.len(data) > 0 and KEYS[buffer.readu8(data, 0)] ~= nil
end

-- Counts what didn't come, for those who are to go on evenly without it (EntityIO.lost).
local function notice(self: Reader, kind: number, number: number, sync: number)
	local last, before = self.last, self.entities
	-- One that came late was counted as lost, and is.
	local gap = if last ~= nil then after(last, number) - 1 else 0
	if gap >= NUMBERS / 2 then
		return
	end
	self.last = number
	self.gap = self.gap or gap > 0
	if kind ~= PACKET then
		return
	end
	if before ~= sync then
		-- Which of the two snapshots the missing packets were of isn't known. Of none is the entity that says it was here a moment ago.
		self.lost = (if before ~= nil then after(before, sync) - 1 else 0) + (if self.gap then 1 else 0)
		self.entities = sync
	end
	self.gap = false
end

-- The entities' bytes as upstream's entitySnapshot has them, the buildings' as blockSnapshot has them, or the packet stateSnapshot,
-- by the packet's first byte, and how many entities. nil if the packet can't be read:
-- one that came so late that what it is written against is gone. Newer ones have come then.
-- fresh leaves out each entity whose newer bytes were read already, since this packet came late: a unit would go back to where it was.
-- With none left there are no bytes, and 0 entities.
function Reader.read(self: Reader, data: buffer, fresh: boolean?): (buffer?, number)
	local kind = buffer.readu8(data, 0)
	local more = KEYS[kind]
	local number, sync = buffer.readu16(data, 1), buffer.readu16(data, 3)
	-- What stands before each one's bytes.
	local lead = if kind == PACKET then 5 elseif kind == BLOCKS then 4 else 0
	local got: { { id: number, kept: Kept, base: number?, stale: boolean? } } = {}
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
			for _, kept in (self.versions[more + id] or {}) :: { Kept } do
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
		size += lead + length
		table.insert(got, { id = id, kept = { sync = sync, class = class, bytes = bytes }, base = base })
	end

	local count = #got
	if fresh then
		-- The versions of each are in the order of their snapshots.
		for _, one in got do
			local versions = self.versions[more + one.id]
			local since = if versions ~= nil then after(sync, versions[#versions].sync) else 0
			if since > 0 and since < NUMBERS / 2 then
				one.stale = true
				count -= 1
				size -= lead + buffer.len(one.kept.bytes)
			end
		end
	end

	local out = buffer.create(size)
	at = 0
	for _, one in got do
		local kept = one.kept
		if not one.stale then
			if kind == PACKET then
				buffer.writeu32(out, at, bit32.byteswap(one.id))
				buffer.writeu8(out, at + 4, kept.class)
			elseif kind == BLOCKS then
				buffer.writeu32(out, at, bit32.byteswap(one.id % ROW * 65536 + one.id // ROW))
			end
			buffer.copy(out, at + lead, kept.bytes)
			at += lead + buffer.len(kept.bytes)
		end
		local key = more + one.id
		-- The server writes against what it was written against or newer from here on. This one goes where its snapshot
		-- has it, and once: it may have come late, or twice.
		local left: { Kept } = {}
		local place = 1
		for _, other in (self.versions[key] or {}) :: { Kept } do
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
		self.versions[key] = left
	end
	table.insert(self.came, number)
	notice(self, kind, number, sync)
	if self.newest == nil or after(self.newest, sync) < NUMBERS / 2 then
		self.newest = sync
	end
	self.reads += 1
	if self.reads % 256 == 0 then
		-- Entities that are gone: the server writes against nothing that old.
		for old, kept in self.versions do
			local age = after(kept[#kept].sync, self.newest :: number)
			if age > 4 * keepOf(old) and age < NUMBERS / 2 then
				self.versions[old] = nil
			end
		end
	end
	return out, count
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
