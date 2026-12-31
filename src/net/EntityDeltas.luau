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
--            In a packet of entities n is less than 32, and from 64 on it is 64 + 2 * n + mech, for a unit: then what UnitDelta has of it follows.
-- 252 is a world's (WorldPack.PACKET). A packet STEADY is as PACKET, but for a u16 more before its entities: the milliseconds between two snapshots of a server that passes units over
-- (Steady), for EntityIO.spacing.
-- "Its bytes" are what its writeSync writes, without the id and the class before them. An entity is in a snapshot once.
--
-- Of a building, the id is y * 32768 + x, the class 0, and "its bytes" are its block's id (u16) and what its writeSync writes.
-- The state's id and class are 0, and its bytes the whole packet stateSnapshot, as PacketCodec writes it.
--
-- A unit that a client neither sees nor could be shot at by in what it sees goes to it with every FAR-th snapshot only, but at once if the
-- client doesn't know it. Its interpolation takes the time between two of them as it is (EntityIO), so such a unit goes on evenly.
--
-- But for its number, a packet is the same for all clients who have the same, and most have: it is made once for them.
local UnitDelta = require("./UnitDelta")

local EntityDeltas = {}

-- What an entity is written as, for source: any other than a unit, a unit of UnitSync's form, or one of a mech's, both with EntityIO.short on.
EntityDeltas.OTHER, EntityDeltas.UNIT, EntityDeltas.MECH = 0, 1, 2

EntityDeltas.PACKET, EntityDeltas.BLOCKS, EntityDeltas.STATE, EntityDeltas.STEADY = 255, 254, 253, 251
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

local PACKET, BLOCKS, STATE, STEADY = EntityDeltas.PACKET, EntityDeltas.BLOCKS, EntityDeltas.STATE, EntityDeltas.STEADY
-- What both ends keep a version by: its id, and this more by its kind.
local KEYS: { [number]: number } = { [PACKET] = 0, [STEADY] = 0, [BLOCKS] = 2 ^ 40, [STATE] = 2 ^ 41 }
local ROW = 32768
local MECH = EntityDeltas.MECH
-- From here on the head of an entity is a unit's: twice KEEP, and more.
local UNITS = 64

local function keepOf(key: number): number
	return if key >= 2 ^ 40 and key < 2 ^ 41 then EntityDeltas.KEEP_BLOCKS else EntityDeltas.KEEP
end

local NUMBERS = 65536
-- The bytes before the first entity. STEADY has more.
local FIRST = 5
local FIRST_STEADY = FIRST + 2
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

-- `before` with the difference at `at` of `data` put in, `size` bytes of it, and where the difference ends. Of a mask's bits, only those that are
-- set are looked at, from the lowest: most groups that differ do so in two or three of their eight bytes.
local function apply(before: buffer, size: number, data: buffer, at: number): (buffer, number)
	local out = buffer.create(size)
	buffer.copy(out, 0, before, 0, math.min(size, buffer.len(before)))
	local top = at
	at += (size + 63) // 64
	for index = 0, (size + 63) // 64 - 1 do
		local groups = buffer.readu8(data, top + index)
		while groups ~= 0 do
			local from = index * 64 + bit32.countrz(groups) * 8
			groups = bit32.band(groups, groups - 1)
			local mask = buffer.readu8(data, at)
			at += 1
			while mask ~= 0 do
				buffer.writeu8(out, from + bit32.countrz(mask), buffer.readu8(data, at))
				at += 1
				mask = bit32.band(mask, mask - 1)
			end
		end
	end
	return out, at
end

--#endregion
--#region the server's side

-- An entity as one snapshot had it, the same table for every client who got it.
type Version = { sync: number, class: number, bytes: buffer, form: number }
-- What a client has of an entity: false for nothing, SKIP if this snapshot isn't to have it for this client.
type Known = Version | false
local SKIP: Version = table.freeze({ sync = 0, class = 0, bytes = buffer.create(0), form = 0 })
-- An entity as a snapshot has it, and what it is against older versions, once that was asked for: `delta` against `before`, which nearly every
-- client has, and `others`. false if it is no shorter than the whole. `unit` says that it is UnitDelta's.
type Difference = { delta: buffer | false, unit: boolean }
export type Entry = {
	now: Version,
	before: Version?,
	delta: buffer | false,
	unit: boolean,
	others: { [Version]: Difference }?,
}
-- A packet of a source's entities, from the first of them to the last, but for those in `left`.
type Made = { from: number, to: number, left: { [number]: boolean }?, data: buffer }

-- What the server wrote as one entity snapshot, for however many clients.
export type Source = {
	kind: number,
	-- which of the server's snapshots it is of, counted up
	sync: number,
	ids: { number },
	versions: { Version },
	-- the same, with what each is against older ones. Sources of one snapshot can share them (put)
	entries: { Entry },
	-- where each unit is and its range, three numbers for each entity. NaN for what isn't a unit, and nil if nothing is
	places: { number }?,
	-- of a server that passes units over, the milliseconds between two of its snapshots
	spacing: number?,
	-- its packets, for those who have `known` of its entities (false for none)
	made: { { known: { Known }, packets: { Made } } },
}

-- What a client sees, as NetConnection has it: the middle of its view and its size, which is 0 until it says one.
export type View = { viewX: number, viewY: number, viewWidth: number, viewHeight: number }

local function entry(now: Version): Entry
	return { now = now, before = nil, delta = false, unit = false, others = nil }
end

-- A source without entities, for who puts them in one by one.
function EntityDeltas.open(sync: number): Source
	return { kind = PACKET, sync = sync, ids = {}, versions = {}, entries = {}, places = {}, made = {} }
end

-- An entity's bytes in this snapshot: size of them, from `at` of data. form is what they are written as.
function EntityDeltas.entry(sync: number, class: number, data: buffer, at: number, size: number, form: number): Entry
	local bytes = buffer.create(size)
	buffer.copy(bytes, 0, data, at, size)
	return entry({ sync = sync, class = class, bytes = bytes, form = form })
end

-- One more entity, before any packet is made. x, y and range are as places has them. The same entry may be in several sources of
-- one snapshot, as where each team is told of what it sees: what it is against an older one is then worked out once.
function EntityDeltas.put(source: Source, id: number, one: Entry, x: number, y: number, range: number)
	local count = #source.ids + 1
	source.ids[count], source.versions[count], source.entries[count] = id, one.now, one
	local places = source.places :: { number }
	places[count * 3 - 2], places[count * 3 - 1], places[count * 3] = x, y, range
end

-- data is entitySnapshot's, and starts says where in it each entity begins. forms has what each is written as, or is nil: all are OTHER.
function EntityDeltas.source(
	sync: number,
	data: buffer,
	starts: { number },
	places: { number }?,
	forms: { number }?
): Source
	local source = EntityDeltas.open(sync)
	EntityDeltas.add(source, data, starts, places, forms)
	return source
end

-- The entities of another entitySnapshot that belongs to the same: before any packet is made of it. Both have places, or neither.
function EntityDeltas.add(source: Source, data: buffer, starts: { number }, places: { number }?, forms: { number }?)
	local count = #source.ids
	for i, from in starts do
		local to = starts[i + 1] or buffer.len(data)
		local class, form = buffer.readu8(data, from + 4), if forms ~= nil then forms[i] else 0
		local one = EntityDeltas.entry(source.sync, class, data, from + 5, to - from - 5, form)
		source.ids[count + i] = bit32.byteswap(buffer.readu32(data, from))
		source.versions[count + i], source.entries[count + i] = one.now, one
	end
	if places ~= nil then
		source.places = table.move(places, 1, #starts * 3, count * 3 + 1, source.places or {})
	else
		source.places = nil
	end
end

-- Buildings, which data has as blockSnapshot does: each its position, its block and its bytes, from where starts says.
function EntityDeltas.blocks(sync: number, data: buffer, starts: { number }): Source
	local source: Source = { kind = BLOCKS, sync = sync, ids = {}, versions = {}, entries = {}, made = {} }
	for i, from in starts do
		local to = starts[i + 1] or buffer.len(data)
		source.ids[i] = bit32.byteswap(buffer.readu16(data, from + 2)) // 65536 * ROW
			+ bit32.byteswap(buffer.readu16(data, from)) // 65536
		local one = EntityDeltas.entry(sync, 0, data, from + 4, to - from - 4, 0)
		source.versions[i], source.entries[i] = one.now, one
	end
	return source
end

-- The packet stateSnapshot, as its bytes.
function EntityDeltas.state(sync: number, data: buffer): Source
	local version: Version = { sync = sync, class = 0, bytes = data, form = 0 }
	return { kind = STATE, sync = sync, ids = { 0 }, versions = { version }, entries = { entry(version) }, made = {} }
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

-- Whether a unit at x, y is farther than its range and the margin from the view. All comparisons with NaN are false: what has no place isn't.
local function isFar(x: number, y: number, range: number, view: View, margin: number): boolean
	local reach = range + margin
	return math.abs(x - view.viewX) > view.viewWidth / 2 + reach
		or math.abs(y - view.viewY) > view.viewHeight / 2 + reach
end
EntityDeltas.isFar = isFar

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
	-- Where units are passed over, one that comes near may not be written for a second.
	local margin = if source.spacing ~= nil then 2 * EntityDeltas.MARGIN else EntityDeltas.MARGIN
	for i, id in source.ids do
		if
			known[i] ~= false
			and id ~= own
			-- By its id, so that each snapshot has some of them.
			and (id + source.sync) % EntityDeltas.FAR ~= 0
			and isFar(places[i * 3 - 2], places[i * 3 - 1], places[i * 3], view, margin)
		then
			known[i] = SKIP
		end
	end
end

-- An entity against an older version of it, or false, and whether that is UnitDelta's.
local function against(one: Entry, version: Version): (buffer | false, boolean)
	if one.before == version then
		return one.delta, one.unit
	end
	local others = one.others
	local known = if others ~= nil then others[version] else nil
	if known ~= nil then
		return known.delta, known.unit
	end
	local now = one.now
	local delta: buffer?, unit = nil, false
	if now.form ~= 0 and version.form == now.form then
		delta = UnitDelta.write(version.bytes, now.bytes, now.form == MECH)
		unit = delta ~= nil
	end
	local found: buffer | false = delta or difference(version.bytes, now.bytes) or false
	if one.before == nil then
		one.before, one.delta, one.unit = version, found, unit
	else
		if others == nil then
			others = {}
			one.others = others
		end
		(others :: any)[version] = { delta = found, unit = unit }
	end
	return found, unit
end

local function make(source: Source, known: { Known }): { Made }
	local all: { Made } = {}
	local count = #source.ids
	local from = 1
	local whole = 0
	local spacing = source.spacing
	local first = if spacing ~= nil then FIRST_STEADY else FIRST
	while from <= count do
		local out = buffer.create(EntityDeltas.FULL + HEAD)
		buffer.writeu8(out, 0, if spacing ~= nil then STEADY else source.kind)
		buffer.writeu16(out, 3, source.sync % NUMBERS)
		if spacing ~= nil then
			buffer.writeu16(out, FIRST, spacing)
		end
		local at, last, i = first, 0, from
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
			local delta: any, unit = false, false
			if version ~= nil then
				delta, unit = against(source.entries[i], version)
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
				if at > first then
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
				local changed = not unit and buffer.len(version.bytes) ~= size
				local how = if unit then UNITS + (if now.form == MECH then 1 else 0) elseif changed then 1 else 0
				at = writeVarint(out, at, (source.sync - version.sync) * 2 + how)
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
		if at > first then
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
-- is far from its view. Its own unit, `own`, never is, and its packet is the first: a client reads a long snapshot over some frames (Intake).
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
	local made = all :: { Made }
	local place = if own ~= nil and #made > 1 then table.find(source.ids, own) else nil
	if place ~= nil then
		for i = 2, #made do
			if made[i].from <= place and place <= made[i].to then
				made = table.clone(made)
				table.insert(made, 1, table.remove(made, i) :: Made)
				break
			end
		end
	end
	for i, one in made do
		self.number = after(0, self.number + 1)
		local packet = buffer.create(buffer.len(one.data))
		buffer.copy(packet, 0, one.data)
		buffer.writeu16(packet, 1, self.number)
		packets[i] = packet
		self.sent[self.number] = { source = source, from = one.from, to = one.to, left = one.left }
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

-- Whether a packet is one of these, and not PacketCodec's.
function EntityDeltas.is(data: buffer): boolean
	return buffer.len(data) > 0 and KEYS[buffer.readu8(data, 0)] ~= nil
end

-- Whether such a packet is one of a snapshot of entities.
function EntityDeltas.ofEntities(data: buffer): boolean
	return KEYS[buffer.readu8(data, 0)] == 0
end

-- Puts what came of an entity into its versions, which are in the order of their snapshots. The server writes against what it was written against or
-- newer from here on.
local function keep(versions: { [number]: { Kept } }, key: number, kept: Kept, base: number | false)
	local had, sync = versions[key], kept.sync
	if had == nil then
		versions[key] = { kept }
		return
	end
	local count = #had
	local late = after(had[count].sync, sync)
	if base and count <= EntityDeltas.KEEP and late > 0 and late < NUMBERS / 2 then
		-- It is the newest, as nearly all are.
		local gone = 0
		while gone < count and after(base, had[gone + 1].sync) >= NUMBERS / 2 do
			gone += 1
		end
		if gone > 0 then
			table.move(had, gone + 1, count, 1)
		end
		had[count - gone + 1] = kept
		for i = count - gone + 2, count do
			had[i] = nil
		end
		return
	end
	-- It goes where its snapshot has it, and once: it may have come late, or twice.
	local left: { Kept } = {}
	local place = 1
	for _, other in had do
		if other.sync ~= sync and (not base or after(base, other.sync) < NUMBERS / 2) then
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
	versions[key] = left
end

-- The entities' bytes as upstream's entitySnapshot has them, the buildings' as blockSnapshot has them, or the packet stateSnapshot,
-- by the packet's first byte, and how many entities. nil if the packet can't be read:
-- one that came so late that what it is written against is gone. Newer ones have come then. Then the spacing of a STEADY one.
-- With `fresh`, and always from a STEADY one, those are left out of which newer bytes have come.
function Reader.read(self: Reader, data: buffer, fresh: boolean?): (buffer?, number, number?)
	local kind = buffer.readu8(data, 0)
	local spacing: number? = nil
	if kind == STEADY then
		kind, spacing = PACKET, buffer.readu16(data, FIRST)
	end
	local more = KEYS[kind]
	local number, sync = buffer.readu16(data, 1), buffer.readu16(data, 3)
	-- What stands before each one's bytes.
	local lead = if kind == PACKET then 5 elseif kind == BLOCKS then 4 else 0
	-- Of each entity its id, what came of it, and what that was written against: false for nothing.
	local ids: { number }, got: { Kept }, bases: { number | false } = {}, {}, {}
	local at, id, size = if spacing ~= nil then FIRST_STEADY else FIRST, 0, 0
	while at < buffer.len(data) do
		local step, head
		step, at = readVarint(data, at)
		id += if step % 2 == 0 then step // 2 else -(step + 1) // 2
		head, at = readVarint(data, at)
		local class, length, bytes
		local base: number | false = false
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
			local unit = kind == PACKET and head >= UNITS
			if unit then
				head -= UNITS
			end
			base = after(head // 2, sync)
			local from: Kept? = nil
			for _, kept in (self.versions[more + id] or {}) :: { Kept } do
				if kept.sync == base then
					from = kept
					break
				end
			end
			if from == nil then
				return nil, 0
			end
			class, length = from.class, buffer.len(from.bytes)
			if unit then
				bytes, at = UnitDelta.read(from.bytes, data, at, head % 2 == 1)
				length = buffer.len(bytes)
			else
				if head % 2 == 1 then
					length, at = readVarint(data, at)
					-- A difference takes a bit of its first bytes for every 64.
					if length > (buffer.len(data) - at) * 64 then
						error("EntityDeltas: an entity is longer than its packet", 0)
					end
				end
				bytes, at = apply(from.bytes, length, data, at)
			end
		end
		size += lead + length
		local n = #got + 1
		ids[n], got[n], bases[n] = id, { sync = sync, class = class, bytes = bytes }, base
	end

	local count = #got
	local stale: { [number]: boolean }? = nil
	if spacing ~= nil or fresh then
		-- What came late, after newer bytes of the same unit, would send it off the way it went then until it is written again.
		for i, kept in got do
			local versions = self.versions[more + ids[i]]
			local since = if versions ~= nil then after(sync, versions[#versions].sync) else 0
			if since > 0 and since < NUMBERS / 2 then
				stale = stale or {}
				(stale :: any)[i] = true
				count -= 1
				size -= lead + buffer.len(kept.bytes)
			end
		end
	end

	local out = buffer.create(size)
	at = 0
	for i, kept in got do
		id = ids[i]
		if stale == nil or not stale[i] then
			if kind == PACKET then
				buffer.writeu32(out, at, bit32.byteswap(id))
				buffer.writeu8(out, at + 4, kept.class)
			elseif kind == BLOCKS then
				buffer.writeu32(out, at, bit32.byteswap(id % ROW * 65536 + id // ROW))
			end
			buffer.copy(out, at + lead, kept.bytes)
			at += lead + buffer.len(kept.bytes)
		end
		keep(self.versions, more + id, kept, bases[i])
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
			if age > 4 * keepOf(old) and age < NUMBERS / 2 then
				self.versions[old] = nil
			end
		end
	end
	return out, count, spacing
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
