--!strict
-- Rodustry: original file (GPL-3.0).
-- One player's connection, for tools/wire: takes what the world has for them, puts it into events as roblox/server/Link does, has
-- those arrive after a while or not at all, reads them as a client would, and tells the world which came (packetsReceived).
-- What arrives reliably does so in order. Chance is a sequence of its own, the same every time.
-- hold is so many ticks whose packets come together, 0 for none.
export type Conditions = { delay: number, loss: number, hold: number }
type Tally = { packets: number, bytes: number, read: number, reliable: boolean }

local Line = {}
Line.__index = Line

export type Line = typeof(setmetatable({} :: { [string]: any }, Line))

function Line.new(world: any, id: string, load: (string) -> any, conditions: Conditions): Line
	return setmetatable({
		world = world,
		id = id,
		conditions = conditions,
		Frames = load("roblox/shared/Frames"),
		Plain = load("roblox/shared/Plain"),
		PacketCodec = load("src/net/PacketCodec"),
		reader = load("src/api").packetReader(),
		seed = 1 + #id,
		coming = {},
		going = {},
		kinds = {} :: { [string]: Tally },
		events = 0,
		lost = 0,
		up = 0,
		second = 0,
		peak = 0,
		problems = {},
	}, Line) :: any
end

function Line.reset(self: Line)
	self.kinds, self.events, self.lost, self.up, self.second, self.peak = {}, 0, 0, 0, 0, 0
end

-- From 0 to 1.
local function chance(self: Line): number
	self.seed = self.seed * 48271 % 2147483647
	return self.seed / 2147483647
end

local function count(self: Line, name: string, bytes: number, reliable: boolean, read: number)
	local tally = self.kinds[name]
	if tally == nil then
		tally = { packets = 0, bytes = 0, read = 0, reliable = reliable }
		self.kinds[name] = tally
	end
	tally.packets += 1
	tally.bytes += bytes
	tally.read += read
	self.second += bytes
end

-- Reads one packet, and gives its name and the seconds it took.
local function open(self: Line, data: buffer): (string, number)
	local began = os.clock()
	local packet = self.reader:read(data)
	if packet ~= nil and packet.handled ~= nil then
		local ok, why = pcall(packet.handled, packet)
		if not ok then
			table.insert(self.problems, `{packet.call}: {why}`)
		end
	end
	local took = os.clock() - began
	if packet == nil then
		return "entitySnapshot", took
	end
	return packet.call or packet.kind.name, took
end

-- Returns how many bytes there were of what may be lost, as roblox/server/Link's send does.
function Line.update(self: Line, tick: number): number
	local Frames, conditions = self.Frames, self.conditions
	local may: { buffer } = {}
	local loose = 0
	for _, sent in self.world:packets(self.id) do
		loose += if sent.reliable then 0 else buffer.len(sent.data)
		if sent.reliable or not Frames.fits(sent.data) then
			self.events += 1
			table.insert(
				self.coming,
				{ at = tick + conditions.delay, packets = { sent.data }, head = 4, reliable = true }
			)
		else
			table.insert(may, sent.data)
		end
	end
	for _, bundle in Frames.bundle(may) do
		self.events += 1
		if chance(self) < conditions.loss then
			self.lost += 1
			self.second += buffer.len(bundle)
		else
			table.insert(
				self.coming,
				{ at = tick + conditions.delay, packets = Frames.open(bundle), head = 2, reliable = false }
			)
		end
	end
	local left, came = {}, false
	local still = conditions.hold > 1 and tick % conditions.hold ~= 0
	for _, event in self.coming do
		if still or event.at > tick then
			table.insert(left, event)
			continue
		end
		came = true
		for _, data in event.packets do
			if self.came ~= nil then
				table.insert(self.came, { tick = tick, data = data })
			end
			local name, took = open(self, data)
			count(self, name, buffer.len(data) + event.head, event.reliable, took)
		end
	end
	self.coming = left
	if came then
		local intent = self.reader:received()
		if intent ~= nil then
			self.up += buffer.len(self.Plain.encode(intent))
			table.insert(self.going, { at = tick + conditions.delay, intent = intent })
		end
	end
	left = {}
	for _, one in self.going do
		if one.at > tick then
			table.insert(left, one)
		else
			self.world:apply(self.id, one.intent)
		end
	end
	self.going = left
	if tick % 60 == 0 then
		self.peak = math.max(self.peak, self.second)
		self.second = 0
	end
	return loose
end

function Line.print(self: Line, seconds: number)
	local names, bytes = {}, 0
	for name, tally in self.kinds do
		table.insert(names, name)
		bytes += tally.bytes
	end
	table.sort(names, function(a, b)
		return self.kinds[a].bytes > self.kinds[b].bytes
	end)
	print(
		string.format(
			"to %s: %.0f bytes a second, %d at most, in %.1f events; it answers %.0f. %d were lost",
			self.id,
			bytes / seconds,
			self.peak,
			self.events / seconds,
			self.up / seconds,
			self.lost
		)
	)
	print("  a second                         packets    bytes  ms to read one")
	for i, name in names do
		if i > 14 then
			break
		end
		local tally: Tally = self.kinds[name]
		print(
			string.format(
				"  %-32s %7.1f %8.0f %8.3f  %s",
				name,
				tally.packets / seconds,
				tally.bytes / seconds,
				tally.read / tally.packets * 1000,
				if tally.reliable then "reliable" else ""
			)
		)
	end
end

return Line
