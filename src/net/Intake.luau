--!strict
-- Rodustry: original file (GPL-3.0).
-- The snapshots of entities that a client has got and not yet read. One of a crowd is a dozen packets that come in one frame, and
-- reading all of them there takes longer than the frame has. So a few are read in each:
--
--   local intake = Intake.new(clock)        clock() gives seconds, and says only how long reading takes
--   intake:put(data, 6)                     a packet (EntityDeltas), of a snapshot that is to be read within six frames
--   intake:run(read)                        once a frame: read(data, hurried) for some of them
--   intake:flush(read)                      all that is left of the newest snapshot, now. The older ones go unread
--   intake:clear()                          all of them go unread
--   intake:busy(), intake:empty()           whether some of the newest is left, and whether nothing is
--
-- The newest snapshot is read first, and its packets in the order in which they came: the server has the player's own unit in the
-- first. When a connection stood still, several snapshots come at once. Then `hurried` is true for the newest, and the older ones are
-- read once there is time. They still have units that no newer one has, and of the others the reader knows newer bytes. A packet that is
-- never read is one that was lost to the server, since the client doesn't say that it came.
local Intake = {}
Intake.__index = Intake

-- The seconds of a frame after which no more is read, but for what the newest snapshot has to have read by then.
Intake.SECONDS = 0.001
-- How many snapshots wait at most. A unit that is far from the view is in every fifth (EntityDeltas.FAR).
Intake.MOST = 6

local NUMBERS = 65536

type Group = {
	sync: number,
	items: { buffer },
	-- the next of them
	at: number,
	-- the frames that it may still take
	frames: number,
	hurried: boolean,
	-- whether no newer one has come
	newest: boolean,
	-- the frame that it began to come in
	since: number,
}

export type Intake = typeof(setmetatable({} :: { clock: () -> number, groups: { Group }, frame: number }, Intake))
export type Read = (data: buffer, hurried: boolean) -> ()

function Intake.new(clock: () -> number): Intake
	return setmetatable({ clock = clock, groups = {}, frame = 0 }, Intake) :: any
end

local function left(group: Group): number
	return #group.items - group.at + 1
end

-- data is 5 bytes at least, which EntityDeltas has before the first entity.
function Intake.put(self: Intake, data: buffer, frames: number)
	local sync, groups = buffer.readu16(data, 3), self.groups
	local place = #groups + 1
	while place > 1 do
		local later = (sync - groups[place - 1].sync) % NUMBERS
		if later == 0 then
			table.insert(groups[place - 1].items, data)
			return
		elseif later < NUMBERS / 2 then
			break
		end
		place -= 1
	end
	local before = groups[place - 1]
	local newest = place > #groups
	if before ~= nil and newest then
		before.newest = false
	end
	local group: Group = {
		sync = sync,
		items = { data },
		at = 1,
		frames = math.max(1, frames),
		hurried = before ~= nil and before.since == self.frame,
		newest = newest,
		since = self.frame,
	}
	table.insert(groups, place, group)
	if #groups > Intake.MOST then
		table.remove(groups, 1)
	end
end

function Intake.busy(self: Intake): boolean
	local newest = self.groups[#self.groups]
	return newest ~= nil and newest.newest
end

function Intake.empty(self: Intake): boolean
	return #self.groups == 0
end

-- The next one of a group, which goes once it has none.
local function take(self: Intake, group: Group, read: Read)
	local item = group.items[group.at]
	group.at += 1
	if left(group) == 0 then
		table.remove(self.groups, table.find(self.groups, group))
	end
	read(item, group.hurried)
end

function Intake.run(self: Intake, read: Read)
	local clock, groups = self.clock, self.groups
	local began = clock()
	self.frame += 1
	local newest = groups[#groups]
	if newest ~= nil then
		-- Of the older ones, one in a frame whatever the time.
		local count = if newest.newest then math.ceil(left(newest) / newest.frames) else 1
		newest.frames = math.max(1, newest.frames - 1)
		for _ = 1, count do
			-- What is read may end the connection or begin another world (clear).
			if groups[#groups] == newest then
				take(self, newest, read)
			end
		end
	end
	while #groups > 0 and clock() - began < Intake.SECONDS do
		take(self, groups[#groups], read)
	end
end

function Intake.flush(self: Intake, read: Read)
	local newest = self.groups[#self.groups]
	if newest == nil then
		return
	end
	local groups = { newest }
	self.groups = groups
	while groups[1] == newest do
		take(self, newest, read)
	end
end

function Intake.clear(self: Intake)
	table.clear(self.groups)
end

return Intake
