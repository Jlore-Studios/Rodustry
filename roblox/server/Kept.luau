--!strict
-- Rodustry: original file (GPL-3.0).
-- The files that the place's players keep (settings, saves, maps, schematics): handed to their machine when it asks, and
-- what they change there saved in a Store, now and then and when they leave.
--
--   local kept = Kept.new({ store = Store.new(game.JobId, task.wait), clock = os.clock, wait = task.wait,
--     spawn = task.spawn, refused = function(player, name) end })
--   kept:serve()
--   kept:update()          every few seconds
--   kept:remove(player)    lets go of a player's files; yields until they are saved
--   kept:leave(player)     the same for one who leaves the place, and nothing of theirs is loaded any more
--   kept:close()           the server closes; yields until everyone's are
--
-- When a player's files can't be loaded, they play with none, and nothing of theirs is saved in this visit: that would
-- write over what is there. Without a store nobody's are kept, and their machine knows that it isn't for a fault.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Frames = require(shared:WaitForChild("Frames")) :: any
local KeptFiles = require(shared:WaitForChild("KeptFiles")) :: any
local RateLimit = require(shared:WaitForChild("RateLimit")) :: any
local Store = require("./Store")

local Kept = {}
Kept.__index = Kept

-- A data store takes 4,194,304 characters for a key, and as many a minute.
Kept.MOST = 4000000
Kept.PER_SECOND = 4000000 / 60
Kept.MOST_FILES = 1000
-- The least time between two saves of one player's files, in seconds. Large ones wait longer, so that the last one, as
-- they leave, still goes in.
Kept.SECONDS = 30
-- How often the last save is tried, and the seconds before the next try, twice as many each time. The server has 30
-- seconds to close.
Kept.TRIES, Kept.WAIT = 4, 1
-- What a player may send of their changes: a burst of bytes, and how many more each second.
Kept.BYTES, Kept.BYTES_PER_SECOND = 8000000, 200000
-- The longest change: a file that takes all there is, and its name.
local MOST_CHANGE = 3000000 + 1000
-- How many chunks a player may ask for: a burst that is all of them twice, and how many more each second.
local CHUNKS = 200

type Shelf = {
	files: Store.Files,
	count: number,
	size: number,
	-- What the player's machine is still to get.
	chunks: { buffer },
	reader: any,
	-- Whether this server has loaded them and may save them.
	held: boolean,
	changed: boolean,
	saved: number,
	busy: boolean,
	leaving: boolean,
}

export type Options = {
	store: Store.Interface?,
	clock: () -> number,
	wait: (seconds: number) -> (),
	spawn: (run: () -> ()) -> (),
	-- Hears of a file that isn't kept, for the player has no room for it. No name: nothing that they change is kept from
	-- now on in this visit, for their machine sent too much or what makes no sense.
	refused: (player: Player, name: string?) -> (),
}

export type Kept = typeof(setmetatable(
	{} :: {
		options: Options,
		shelves: { [Player]: Shelf },
		-- The players who have left: their machine's last question may still come, and would have their files held for good.
		gone: { [Player]: boolean },
		bytes: any,
		asks: any,
		-- How many players' last save is still under way, and whether the server closes: nobody's files are loaded then.
		closing: number,
		closed: boolean,
	},
	Kept
))

function Kept.new(options: Options): Kept
	return setmetatable({
		options = options,
		shelves = {},
		gone = setmetatable({}, { __mode = "k" }) :: any,
		bytes = RateLimit.new(Kept.BYTES, Kept.BYTES_PER_SECOND),
		asks = RateLimit.new(CHUNKS, 1),
		closing = 0,
		closed = false,
	}, Kept)
end

-- Saves a player's files. Returns whether that is done with, one way or the other.
local function save(self: Kept, player: Player, shelf: Shelf, leaving: boolean): boolean
	local store = self.options.store :: Store.Interface
	shelf.busy, shelf.changed = true, false
	local ok, ours: any = pcall(function(): any
		return store:save(player.UserId, shelf.files, leaving)
	end)
	shelf.busy = false
	shelf.saved = self.options.clock()
	if not ok then
		shelf.changed = true
		warn(`Rodustry: {player.Name}'s files weren't saved: {ours}`)
	elseif not ours then
		shelf.held = false
		warn(`Rodustry: another server has {player.Name}'s files, and this one saves them no more`)
	end
	return ok
end

-- The last save, which lets go of the files.
local function finish(self: Kept, player: Player, shelf: Shelf)
	self.closing += 1
	while shelf.busy do
		self.options.wait(0.1)
	end
	local seconds = Kept.WAIT
	for try = 1, Kept.TRIES do
		if not shelf.held or save(self, player, shelf, true) then
			break
		elseif try < Kept.TRIES then
			self.options.wait(seconds)
			seconds *= 2
		end
	end
	self.closing -= 1
end

local function isLeaving(self: Kept, userId: number): boolean
	for player, shelf in self.shelves do
		if shelf.leaving and player.UserId == userId then
			return true
		end
	end
	return false
end

local function load(self: Kept, player: Player): Shelf
	local store = if self.closed then nil else self.options.store
	local shelf: Shelf = {
		files = {},
		count = 0,
		size = 0,
		chunks = {},
		reader = Frames.Reader.new(MOST_CHANGE),
		held = false,
		changed = false,
		saved = self.options.clock(),
		busy = store ~= nil,
		leaving = false,
	}
	self.shelves[player] = shelf
	if store == nil then
		return shelf
	end
	-- One who left this server and is back already: their last save comes first.
	while isLeaving(self, player.UserId) do
		self.options.wait(0.1)
	end
	local ok, files: any = pcall(function(): any
		return store:load(player.UserId)
	end)
	shelf.busy = false
	if ok then
		shelf.files, shelf.held = files, true
		for name, bytes in files do
			shelf.count += 1
			shelf.size += Store.sizeOf(name, bytes)
		end
	else
		warn(`Rodustry: {player.Name}'s files weren't loaded: {files}`)
	end
	return shelf
end

-- What a player's machine asks for: the chunk of this number, how many there are, whether what they change is kept, and
-- whether nobody's is, for the place has no store.
-- The first one yields until the files are loaded, and the rest are as they were then. They are asked for in order.
function Kept.get(self: Kept, player: Player, number: any): (buffer?, number, boolean, boolean?)
	local none = if self.options.store == nil then true else nil
	if self.gone[player] or type(number) ~= "number" or not self.asks:take(player.UserId, 1, self.options.clock()) then
		return nil, 0, false, none
	end
	local shelf = self.shelves[player] or load(self, player)
	if number == 1 and not shelf.busy then
		shelf.chunks = KeptFiles.pack(shelf.files)
	end
	local count = #shelf.chunks
	local chunk = shelf.chunks[number]
	if number == count then
		shelf.chunks = {}
	end
	return chunk, count, shelf.held, none
end

-- Takes a chunk of what a player's machine has changed.
function Kept.take(self: Kept, player: Player, chunk: any)
	local shelf = self.shelves[player]
	if shelf == nil or not shelf.held or shelf.leaving or type(chunk) ~= "buffer" then
		return
	end
	local broken = shelf.reader.broken
	if not self.bytes:take(player.UserId, buffer.len(chunk), self.options.clock()) then
		-- What follows makes no sense without it.
		shelf.reader.broken = true
	end
	local packets = shelf.reader:read(chunk)
	if shelf.reader.broken and not broken then
		self.options.refused(player, nil)
	end
	for _, packet in packets do
		local change = KeptFiles.change(packet)
		if change == nil then
			continue
		end
		local name, bytes, old = change.name, change.bytes, shelf.files[change.name]
		local count = shelf.count + (if bytes ~= nil then 1 else 0) - (if old ~= nil then 1 else 0)
		local size = shelf.size
			+ (if bytes ~= nil then Store.sizeOf(name, bytes) else 0)
			- (if old ~= nil then Store.sizeOf(name, old) else 0)
		-- A file may always get smaller.
		if (size > Kept.MOST and size > shelf.size) or (count > Kept.MOST_FILES and count > shelf.count) then
			self.options.refused(player, name)
			continue
		end
		-- A copy, since a save that is under way has the old one.
		local files = table.clone(shelf.files)
		files[name] = bytes :: any
		shelf.files, shelf.count, shelf.size, shelf.changed = files, count, size, true
	end
end

-- Saves what has changed and hasn't been saved for a while.
function Kept.update(self: Kept)
	local now = self.options.clock()
	for player, shelf in table.clone(self.shelves) do
		local seconds = math.max(Kept.SECONDS, 2 * shelf.size / Kept.PER_SECOND)
		if shelf.held and shelf.changed and not shelf.busy and not shelf.leaving and now - shelf.saved >= seconds then
			self.options.spawn(function()
				save(self, player, shelf, false)
			end)
		end
	end
end

-- Saves a leaving player's files and lets go of them. Yields.
function Kept.remove(self: Kept, player: Player)
	local shelf = self.shelves[player]
	if shelf == nil or shelf.leaving then
		return
	end
	shelf.leaving = true
	finish(self, player, shelf)
	if self.shelves[player] == shelf then
		self.shelves[player] = nil
	end
end

-- A player leaves the place. Theirs is another Player if they come back.
function Kept.leave(self: Kept, player: Player)
	self.gone[player] = true
	self:remove(player)
end

-- Everyone's, as the server closes. Yields until they are saved.
function Kept.close(self: Kept)
	self.closed = true
	for player in table.clone(self.shelves) do
		self.options.spawn(function()
			self:remove(player)
		end)
	end
	while self.closing > 0 do
		self.options.wait(0.1)
	end
end

function Kept.serve(self: Kept)
	local get = Instance.new("RemoteFunction")
	get.Name = KeptFiles.GET
	get.OnServerInvoke = function(player: Player, number: unknown): (buffer?, number, boolean, boolean?)
		return self:get(player, number)
	end
	local keep = Instance.new("RemoteEvent")
	keep.Name = KeptFiles.KEEP
	keep.OnServerEvent:Connect(function(player: Player, chunk: unknown)
		self:take(player, chunk)
	end)
	keep.Parent = ReplicatedStorage
	-- Last, so that a client that finds this one finds both.
	get.Parent = ReplicatedStorage
end

return Kept
