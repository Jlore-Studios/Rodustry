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
--
-- A place can say how many schematics a player may keep (mostSchematics). It is asked as their files are loaded, and again
-- each time they want more than it said last. Its answer may take a while: until then the changes of schematics wait, in
-- their order, and nothing else does. Whoever has more than they may keeps them all, but adds and changes none.
--
-- A place can have the schematics in a store of its own (SchematicStore, the option `schematics`). Then those of the other store
-- are neither handed out nor touched, and what the place refuses goes back to the player's machine as it was.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Frames = require(shared:WaitForChild("Frames")) :: any
local Guard = require("./Guard")
local KeptFiles = require(shared:WaitForChild("KeptFiles")) :: any
local RateLimit = require(shared:WaitForChild("RateLimit")) :: any
local SchematicStore = require("./SchematicStore")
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
-- What each change takes of that besides its bytes. The smallest is a few bytes, and as much work as any other.
Kept.CHANGE = 1000
-- The longest change: a file that takes all there is, and its name.
local MOST_CHANGE = 3000000 + 1000
-- How many chunks a player may ask for: a burst that is all of them twice, and how many more each second.
local CHUNKS = 200
-- How long anyone waits for how many schematics a player may keep, in seconds. After that the last answer counts.
Kept.ANSWER = 5
-- How often a player's wish for more has the place asked: a burst, and how many more each second.
Kept.ASKS, Kept.ASKS_PER_SECOND = 10, 0.2

type Change = { name: string, bytes: buffer? }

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
	-- How many of the files are schematics, how many may be (KeptFiles.Most), what the player's machine was told of that, and
	-- whether it was told anything.
	schematics: number,
	most: number | false | nil,
	told: number | false | nil,
	heard: boolean,
	-- How often the place was asked for that, when last, and which of the questions was the last to be answered.
	asked: number,
	askedAt: number,
	answered: number,
	-- The changes of schematics that are still to be decided on, and whether something is at it.
	waiting: { Change },
	deciding: boolean,
	-- The schematics of a place that has them itself. Then files has those of the other store, which nobody is told of.
	own: SchematicStore.Own?,
}

export type Options = {
	store: Store.Interface?,
	clock: () -> number,
	wait: (seconds: number) -> (),
	spawn: (run: () -> ()) -> (),
	-- Hears of a file that isn't kept, for the player has no room for it. No name: nothing that they change is kept from
	-- now on in this visit, for their machine sent too much or what makes no sense.
	-- most: it is a schematic, and they may keep no more than so many.
	refused: (player: Player, name: string?, most: number?) -> (),
	-- The place's: how many schematics a player may keep, a whole number, or nil for no limit. It may yield and fail.
	mostSchematics: ((player: Player) -> number?)?,
	-- Hears each time that this is another number than the player's machine knows of, once that has asked for the files.
	may: ((player: Player, most: number | false | nil) -> ())?,
	-- Hears of a player who wanted more schematics than they may keep, and how many they have.
	full: ((player: Player, count: number, most: number) -> ())?,
	-- The place's own store of schematics, if it has one, and what hears of those that it wouldn't change: each as it is there, and
	-- why, in words, or that there is no room for more than `most`.
	schematics: SchematicStore.SchematicStore?,
	back: ((player: Player, files: { Change }, why: string?, most: number?) -> ())?,
}

export type Kept = typeof(setmetatable(
	{} :: {
		options: Options,
		shelves: { [Player]: Shelf },
		-- The players who have left: their machine's last question may still come, and would have their files held for good.
		gone: { [Player]: boolean },
		bytes: any,
		asks: any,
		wishes: any,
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
		wishes = RateLimit.new(Kept.ASKS, Kept.ASKS_PER_SECOND),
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
	while shelf.busy or (shelf.deciding and shelf.own == nil) do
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
	-- Not before: a place that takes long over a schematic holds up none of the other files.
	while shelf.deciding do
		self.options.wait(0.1)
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

-- Asks the place how many schematics a player may keep. An answer that can't be is none, as one that fails: the last one
-- counts then, for a fault of the place's is no reason to take room from anybody.
local function ask(self: Kept, player: Player, shelf: Shelf)
	shelf.asked += 1
	shelf.askedAt = self.options.clock()
	local number = shelf.asked
	Guard.ask("mostSchematics", self.options.mostSchematics :: any, function(ok: boolean, most: any)
		if number <= shelf.answered then
			-- A later question has its answer already.
			return
		end
		shelf.answered = number
		if ok and most ~= nil and (type(most) ~= "number" or most < 0 or most % 1 ~= 0) then
			warn(`Rodustry: the place's mostSchematics returns a whole number or nil, not {most}`)
		elseif ok then
			shelf.most = most
		end
		if shelf.heard and shelf.most ~= shelf.told and self.shelves[player] == shelf and not shelf.leaving then
			shelf.told = shelf.most
			if self.options.may ~= nil then
				self.options.may(player, shelf.most)
			end
		end
	end, player)
end

-- The same for a player who wants more, and waits for the answer, but not for long. Returns whether the place was asked:
-- it isn't when they want more too often.
local function askNow(self: Kept, player: Player, shelf: Shelf): boolean
	local clock = self.options.clock
	-- A question that is on its way is as good, if it isn't one that never comes back.
	if shelf.answered == shelf.asked or clock() - shelf.askedAt >= Kept.ANSWER then
		if not self.wishes:take(player.UserId, 1, clock()) then
			return false
		end
		ask(self, player, shelf)
	end
	local number, till = shelf.asked, shelf.askedAt + Kept.ANSWER
	while shelf.answered < number and clock() < till do
		self.options.wait(0.1)
	end
	return true
end

-- What the place has of a player's schematics, in place of those of the store.
local function loadOwn(self: Kept, player: Player, shelf: Shelf)
	local own = (self.options.schematics :: SchematicStore.SchematicStore):list(player)
	shelf.own, shelf.schematics = own, 0
	for _ in own.files do
		shelf.schematics += 1
	end
	if own.held and self.options.mostSchematics ~= nil then
		shelf.most = false
		ask(self, player, shelf)
	end
end

local function load(self: Kept, player: Player): Shelf
	local store = if self.closed then nil else self.options.store
	local has = self.options.schematics ~= nil and not self.closed
	local shelf: Shelf = {
		files = {},
		count = 0,
		size = 0,
		chunks = {},
		reader = Frames.Reader.new(MOST_CHANGE),
		held = false,
		changed = false,
		saved = self.options.clock(),
		busy = store ~= nil or has,
		leaving = false,
		schematics = 0,
		most = nil,
		told = nil,
		heard = false,
		asked = 0,
		askedAt = 0,
		answered = 0,
		waiting = {},
		deciding = false,
		own = if has then { files = {}, ids = {}, size = 0, held = false } else nil,
	}
	self.shelves[player] = shelf
	if store == nil and not has then
		return shelf
	end
	-- One who left this server and is back already: their last save comes first.
	while isLeaving(self, player.UserId) do
		self.options.wait(0.1)
	end
	local ok, files: any = pcall(function(): any
		return if store ~= nil then store:load(player.UserId) else {}
	end)
	if ok and store ~= nil then
		shelf.files, shelf.held = files, true
		for name, bytes in files do
			shelf.count += 1
			shelf.size += Store.sizeOf(name, bytes)
			shelf.schematics += if KeptFiles.isSchematic(name) then 1 else 0
		end
		if self.options.mostSchematics ~= nil and not has then
			shelf.most = false
			ask(self, player, shelf)
		end
	elseif not ok then
		warn(`Rodustry: {player.Name}'s files weren't loaded: {files}`)
	end
	if has then
		loadOwn(self, player, shelf)
	end
	shelf.busy = false
	return shelf
end

-- Whether a player's schematics were loaded and may be changed.
local function hasSchematics(shelf: Shelf): boolean
	return if shelf.own ~= nil then shelf.own.held else shelf.held
end

-- What a player's machine gets: with the schematics of the place's own store, if it has one.
local function handedOut(shelf: Shelf): { [string]: buffer }
	local own = shelf.own
	if own == nil then
		return shelf.files
	end
	local files = table.clone(own.files)
	for name, bytes in shelf.files do
		if not KeptFiles.isSchematic(name) then
			files[name] = bytes
		end
	end
	return files
end

-- What a player's machine asks for: the chunk of this number, how many there are, whether what they change is kept,
-- whether nobody's is, for the place has no store, and how many schematics they may keep. And, where the place has those itself,
-- whether they were loaded.
-- The first one yields until the files are loaded, and the rest are as they were then. They are asked for in order.
function Kept.get(
	self: Kept,
	player: Player,
	number: any
): (buffer?, number, boolean, boolean?, number | false | nil, boolean?)
	local none = if self.options.store == nil then true else nil
	if self.gone[player] or type(number) ~= "number" or not self.asks:take(player.UserId, 1, self.options.clock()) then
		return nil, 0, false, none
	end
	local shelf = self.shelves[player] or load(self, player)
	if number == 1 and not shelf.busy then
		shelf.chunks = KeptFiles.pack(handedOut(shelf))
	end
	local count = #shelf.chunks
	local chunk = shelf.chunks[number]
	if number == count then
		shelf.chunks = {}
	end
	shelf.told, shelf.heard = shelf.most, true
	return chunk, count, shelf.held, none, shelf.most, if shelf.own ~= nil then shelf.own.held else nil
end

-- A player's machine has no room for so many more schematics, or to change one, for 0. Returns how many they may keep now:
-- the place is asked, for it may have given them more in the meantime.
function Kept.more(self: Kept, player: Player, adds: any): number | false | nil
	local shelf = self.shelves[player]
	if shelf == nil or not hasSchematics(shelf) or shelf.leaving then
		return nil
	end
	if not self.asks:take(player.UserId, 1, self.options.clock()) then
		return shelf.most
	end
	-- Whoever asks for less than one is over the limit.
	local wanted = if adds == 0 then 0 else 1
	if not KeptFiles.fits(shelf.most, shelf.schematics, wanted) and askNow(self, player, shelf) then
		local most = shelf.most
		if type(most) == "number" and shelf.schematics + wanted > most and self.options.full ~= nil then
			self.options.full(player, shelf.schematics, most)
		end
	end
	return shelf.most
end

-- Whether this is the copy that upstream makes of a save before it writes the next (SaveIO.backupFileFor). A long campaign's
-- take half of all the room there is.
local function isBackup(name: string): boolean
	return string.find(name, "^saves/.*%-backup%.[^/]*$") ~= nil
end

-- Makes a change, if there is room for it among all of the files. Returns whether there was. The copies of saves go before
-- anything else is refused, and one that has no room itself isn't missed.
local function change(shelf: Shelf, name: string, bytes: buffer?): boolean
	local old = shelf.files[name]
	local more = (if bytes ~= nil then 1 else 0) - (if old ~= nil then 1 else 0)
	local count = shelf.count + more
	local size = shelf.size
		+ (if bytes ~= nil then Store.sizeOf(name, bytes) else 0)
		- (if old ~= nil then Store.sizeOf(name, old) else 0)
	-- A file may always get smaller.
	local function full(): boolean
		return (size > Kept.MOST and size > shelf.size) or (count > Kept.MOST_FILES and count > shelf.count)
	end
	-- A copy, since a save that is under way has the old one.
	local files = table.clone(shelf.files)
	files[name] = bytes :: any
	if full() then
		if isBackup(name) then
			return true
		end
		local spare: { string } = {}
		for other in files do
			if isBackup(other) then
				table.insert(spare, other)
			end
		end
		table.sort(spare)
		for _, other in spare do
			size -= Store.sizeOf(other, files[other])
			count -= 1
			files[other] = nil
			if not full() then
				break
			end
		end
		if full() then
			return false
		end
	end
	shelf.files, shelf.count, shelf.size, shelf.changed = files, count, size, true
	shelf.schematics += if KeptFiles.isSchematic(name) then more else 0
	return true
end

-- What the changes of schematics that wait come to: those that go, and those that are written, each name once, as the last
-- change of it says. And how many of those are new, once the others are gone.
local function sum(shelf: Shelf): ({ string }, { Change }, number, number)
	local files = if shelf.own ~= nil then shelf.own.files else shelf.files
	local last: { [string]: number } = {}
	for i, one in shelf.waiting do
		last[one.name] = i
	end
	local gone: { string }, written: { Change } = {}, {}
	local count, adds = shelf.schematics, 0
	for i, one in shelf.waiting do
		local there = files[one.name] ~= nil
		if last[one.name] ~= i then
			continue
		elseif one.bytes ~= nil then
			table.insert(written, one)
			adds += if there then 0 else 1
		elseif there then
			table.insert(gone, one.name)
			count -= 1
		end
	end
	return gone, written, count, adds
end

-- Decides on the changes of schematics that wait. Those that go are first, whatever the order: one that is renamed, or that
-- takes another's place, needs no more room than there was. Yields if the place has to be asked and does.
local function decide(self: Kept, player: Player, shelf: Shelf)
	shelf.deciding = true
	while #shelf.waiting > 0 do
		local _, written, count, adds = sum(shelf)
		local asked = false
		if #written > 0 and not KeptFiles.fits(shelf.most, count, adds) then
			asked = askNow(self, player, shelf)
		end
		-- With what came in the meantime.
		local gone
		gone, written = sum(shelf)
		shelf.waiting = {}
		local before = shelf.files
		for _, name in gone do
			change(shelf, name, nil)
		end
		local most = shelf.most
		local refused: string? = nil
		-- Those that went, by what was in them, once something is refused.
		local went: { [string]: { string } }? = nil
		for _, one in written do
			local new = if shelf.files[one.name] == nil then 1 else 0
			if type(most) ~= "number" or KeptFiles.fits(most, shelf.schematics, new) then
				if not change(shelf, one.name, one.bytes) then
					self.options.refused(player, one.name)
				end
				continue
			end
			refused = refused or one.name
			-- If it is one of those that went, by another name, that one stays.
			if went == nil then
				local by: { [string]: { string } } = {}
				for _, name in gone do
					local what = buffer.tostring(before[name])
					by[what] = by[what] or {}
					table.insert(by[what], name)
				end
				went = by
			end
			local same = (went :: any)[buffer.tostring(one.bytes :: buffer)]
			local name = if same ~= nil then table.remove(same) else nil
			if name ~= nil then
				change(shelf, name, before[name])
			end
		end
		if refused ~= nil then
			self.options.refused(player, refused, most :: number)
			if asked and self.options.full ~= nil then
				self.options.full(player, shelf.schematics, most :: number)
			end
		end
	end
	shelf.deciding = false
end

-- The same where the place has the schematics itself: it is asked of each, one after the other, and what it refuses goes back to the
-- player's machine as it was, all at once. Yields until it has answered.
local function decideOwn(self: Kept, player: Player, shelf: Shelf, own: SchematicStore.Own)
	local store = self.options.schematics :: SchematicStore.SchematicStore
	shelf.deciding = true
	while #shelf.waiting > 0 do
		local gone, written = sum(shelf)
		shelf.waiting = {}
		local refused: { string } = {}
		-- Of the first that is refused.
		local why: string?, most: number? = nil, nil
		local function refuse(name: string, words: string?, limit: number?)
			if #refused == 0 then
				why, most = words, limit
			end
			table.insert(refused, name)
		end
		for _, name in gone do
			local ok, words = store:erase(player, own, name)
			if ok then
				shelf.schematics -= 1
			else
				refuse(name, words)
			end
		end
		local asked = false
		local full: number? = nil
		for _, one in written do
			local new = if own.files[one.name] == nil then 1 else 0
			if own.held and not asked and not KeptFiles.fits(shelf.most, shelf.schematics, new) then
				asked = askNow(self, player, shelf)
			end
			if type(shelf.most) == "number" and not KeptFiles.fits(shelf.most, shelf.schematics, new) then
				full = shelf.most
				refuse(one.name, nil, full)
				continue
			end
			local ok, words = store:write(player, own, one.name, one.bytes :: buffer)
			if ok then
				shelf.schematics += new
			else
				refuse(one.name, words)
			end
		end
		if full ~= nil and self.options.full ~= nil then
			self.options.full(player, shelf.schematics, full)
		end
		-- One that has changed again meanwhile is decided on anew.
		local again: { [string]: boolean } = {}
		for _, one in shelf.waiting do
			again[one.name] = true
		end
		local back: { Change } = {}
		for _, name in refused do
			if not again[name] then
				table.insert(back, { name = name, bytes = own.files[name] })
			end
		end
		if #back > 0 and self.options.back ~= nil and not shelf.leaving then
			self.options.back(player, back, why, most)
		end
	end
	shelf.deciding = false
end

-- Takes a chunk of what a player's machine has changed.
function Kept.take(self: Kept, player: Player, chunk: any)
	local shelf = self.shelves[player]
	if shelf == nil or shelf.leaving or type(chunk) ~= "buffer" or not (shelf.held or shelf.own ~= nil) then
		return
	end
	local broken = shelf.reader.broken
	local now = self.options.clock()
	-- A machine cuts what it sends into chunks of CHUNK bytes. One event of millions would be read at once.
	if buffer.len(chunk) > Frames.CHUNK or not self.bytes:take(player.UserId, buffer.len(chunk), now) then
		-- What follows makes no sense without it.
		shelf.reader.broken = true
	end
	local packets = shelf.reader:read(chunk)
	if not self.bytes:take(player.UserId, Kept.CHANGE * #packets, now) then
		shelf.reader.broken = true
		packets = {}
	end
	if shelf.reader.broken and not broken then
		self.options.refused(player, nil)
	end
	for _, packet in packets do
		local one: Change? = KeptFiles.change(packet)
		if one == nil then
			continue
		elseif KeptFiles.isSchematic(one.name) and (shelf.own ~= nil or self.options.mostSchematics ~= nil) then
			table.insert(shelf.waiting, one)
		elseif not shelf.held then
			-- Only their schematics are kept.
			continue
		elseif not change(shelf, one.name, one.bytes) then
			self.options.refused(player, one.name)
		end
	end
	if shelf.deciding then
		return
	elseif shelf.own ~= nil then
		decideOwn(self, player, shelf, shelf.own)
	else
		decide(self, player, shelf)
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
	get.OnServerInvoke = function(player: Player, number: unknown, adds: unknown): ...any
		if number == KeptFiles.MORE then
			return self:more(player, adds)
		end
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
