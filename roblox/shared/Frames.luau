--!strict
-- Rodustry: original file (GPL-3.0).
-- The server's packets as what a remote event carries. Those that must arrive, in order, are one long stream (each its
-- length, u32, and its bytes) cut into chunks: a world to load is far larger than one event should be, and most others are
-- a few bytes. Those that may be lost go in bundles (each its length, u16, and its bytes), so that what is lost with a
-- bundle is whole packets.
local Frames = {}

-- The most bytes of the stream one event takes. Roblox gives no limit for a RemoteEvent.
Frames.CHUNK = 60000
-- Roblox drops an unreliable event over 1,000 bytes, its other arguments included: the session's number, and a few bytes
-- that say what each argument is. Most of the world's snapshots are 800 to 900 bytes and one in ten is longer, up to some
-- 970: less room here would send those on the stream, where they come late and set back what newer ones moved.
Frames.BUNDLE = 960

local LONG, SHORT = 4, 2

-- The chunks that carry these packets, in order: none for none.
function Frames.stream(packets: { buffer }): { buffer }
	local size = 0
	for _, packet in packets do
		size += LONG + buffer.len(packet)
	end
	local whole = buffer.create(size)
	local at = 0
	for _, packet in packets do
		buffer.writeu32(whole, at, buffer.len(packet))
		buffer.copy(whole, at + LONG, packet)
		at += LONG + buffer.len(packet)
	end
	if size == 0 then
		return {}
	elseif size <= Frames.CHUNK then
		return { whole }
	end
	local chunks = {}
	for from = 0, size - 1, Frames.CHUNK do
		local chunk = buffer.create(math.min(Frames.CHUNK, size - from))
		buffer.copy(chunk, 0, whole, from, buffer.len(chunk))
		table.insert(chunks, chunk)
	end
	return chunks
end

local Reader = {}
Reader.__index = Reader
Frames.Reader = Reader

export type Reader = typeof(setmetatable(
	{} :: {
		-- What has come of a packet, and how much of it, its length first. nil between two packets.
		packet: buffer?,
		head: buffer,
		have: number,
		most: number,
		-- Whether a packet longer than that was to come. Nothing more is read then.
		broken: boolean,
	},
	Reader
))

-- most is the longest packet that may come, where the stream is a stranger's.
function Reader.new(most: number?): Reader
	return setmetatable({
		packet = nil :: buffer?,
		head = buffer.create(LONG),
		have = 0,
		most = most or math.huge,
		broken = false,
	}, Reader)
end

-- The packets that this chunk, the next of the stream, makes whole.
function Reader.read(self: Reader, chunk: buffer): { buffer }
	local out = {}
	local at, length = 0, buffer.len(chunk)
	while not self.broken do
		local packet = self.packet
		local into = packet or self.head
		local count = math.min(buffer.len(into) - self.have, length - at)
		buffer.copy(into, self.have, chunk, at, count)
		self.have += count
		at += count
		if self.have < buffer.len(into) then
			return out
		end
		self.have = 0
		if packet == nil then
			local size = buffer.readu32(self.head, 0)
			if size > self.most then
				self.broken = true
			else
				self.packet = buffer.create(size)
			end
		else
			self.packet = nil
			table.insert(out, packet)
		end
	end
	return out
end

-- Whether a packet fits in a bundle.
function Frames.fits(packet: buffer): boolean
	return SHORT + buffer.len(packet) <= Frames.BUNDLE
end

-- The bundles that carry these packets, each of which fits in one, in order.
function Frames.bundle(packets: { buffer }): { buffer }
	local bundles = {}
	local from = 1
	while from <= #packets do
		local to, size = from, SHORT + buffer.len(packets[from])
		while to < #packets and size + SHORT + buffer.len(packets[to + 1]) <= Frames.BUNDLE do
			to += 1
			size += SHORT + buffer.len(packets[to])
		end
		local bundle = buffer.create(size)
		local at = 0
		for i = from, to do
			buffer.writeu16(bundle, at, buffer.len(packets[i]))
			buffer.copy(bundle, at + SHORT, packets[i])
			at += SHORT + buffer.len(packets[i])
		end
		table.insert(bundles, bundle)
		from = to + 1
	end
	return bundles
end

-- The packets in a bundle.
function Frames.open(bundle: buffer): { buffer }
	local packets = {}
	local at = 0
	while at < buffer.len(bundle) do
		local packet = buffer.create(buffer.readu16(bundle, at))
		buffer.copy(packet, 0, bundle, at + SHORT, buffer.len(packet))
		at += SHORT + buffer.len(packet)
		table.insert(packets, packet)
	end
	return packets
end

return Frames
