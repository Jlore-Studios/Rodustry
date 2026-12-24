--!strict
-- Rodustry: original file (GPL-3.0).
-- The players' schematics in a place's own store, by the functions that it gives (Server.start's `schematics`, docs/API.md,
-- "Schematics in a store of your own"). Kept has them in place of the files of schematics/, and says what a player does:
--
--   SchematicStore.check(given)                 errors, saying why, if these can't be the place's functions
--   local store = SchematicStore.new(given, { clock = os.clock, wait = task.wait, newId = ... })
--   local own = store:list(player)              yields: what the place has of a player's, as files
--   store:write(player, own, name, bytes)       yields: has the place save or rename one. Returns whether it did, or why not
--   store:erase(player, own, name)              yields: has it delete one, the same way
--
-- A schematic goes over as the text that Mindustry's players copy and paste, and an id: the place's, for one that it lists,
-- or a new one. A player's machine knows it by a file's name, and the place never hears of that.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Base64Coder = require(
	core:WaitForChild("arc"):WaitForChild("util"):WaitForChild("serialization"):WaitForChild("Base64Coder")
) :: any
local Guard = require("./Guard")
local KeptFiles = require(shared:WaitForChild("KeptFiles")) :: any
local RateLimit = require(shared:WaitForChild("RateLimit")) :: any
local Zlib = require(core:WaitForChild("java"):WaitForChild("Zlib")) :: any

local SchematicStore = {}
SchematicStore.__index = SchematicStore

-- How many seconds the place has for an answer.
SchematicStore.PATIENCE = 30
-- How many schematics a player's machine gets, and how many bytes they take together: it has them all in memory.
SchematicStore.MOST, SchematicStore.MOST_BYTES = 1000, 4000000
-- The longest text of one, as the API's readSchematic has it.
SchematicStore.MOST_TEXT = 1000000
-- How often a player may have the place asked to save or delete one: a burst, for a tag that is renamed changes every one that has
-- it, and how many more each second.
SchematicStore.CHANGES, SchematicStore.CHANGES_PER_SECOND = 1000, 5
-- The longest reason that a player's screen shows, in letters.
SchematicStore.MOST_WHY = 300
-- What they read if the place gives none.
SchematicStore.NOT_SAVED = "This schematic couldn't be saved now. Try again later."
SchematicStore.NOT_DELETED = "This schematic couldn't be deleted now. Try again later."
SchematicStore.NOT_LOADED =
	"Your schematics couldn't be loaded, so none can be saved or changed now. They may be back on your next visit."
SchematicStore.TOO_LARGE = "This schematic is too large to be saved."
SchematicStore.NO_ROOM = "There is no room for more schematics. Delete some that you don't need."
SchematicStore.TOO_OFTEN = "You have changed too many schematics at once. Try again in a few minutes."
SchematicStore.NO_SCHEMATIC = "This is no schematic, or not all of one."

-- What the place gives. An id is a text, 1 to 64 letters, digits, "-" and "_". save, rename and delete return true, or false and
-- why, for the player to read. All may yield, and error when it can't be done now.
export type Functions = {
	-- The player's schematics, a list of { id, text }.
	list: (player: Player) -> { { id: string, text: string } },
	-- Keeps one, a new one or in place of the one with this id.
	save: (player: Player, id: string, name: string, text: string) -> (boolean, string?),
	-- Keeps one of which nothing changed but its name, which is in its text too. save hears of it, if nil.
	rename: ((player: Player, id: string, name: string, text: string) -> (boolean, string?))?,
	delete: (player: Player, id: string) -> (boolean, string?),
}

export type Host = {
	clock: () -> number,
	wait: (seconds: number) -> (),
	-- Another id each time, as list's are.
	newId: () -> string,
}

-- A player's: the files as their machine has them, whose ids they are, and whether the place has listed them.
export type Own = { files: { [string]: buffer }, ids: { [string]: string }, size: number, held: boolean }

export type SchematicStore = typeof(setmetatable({} :: { place: Functions, host: Host, changes: any }, SchematicStore))

-- The functions of a place, and whether it has to give each.
local FUNCTIONS: { [string]: boolean } = { list = true, save = true, rename = false, delete = true }

function SchematicStore.check(given: any)
	for name, value in given do
		if FUNCTIONS[name] == nil then
			error(
				`Rodustry: the option "schematics" has no "{tostring(name)}": it has list, save, rename and delete`,
				0
			)
		elseif type(value) ~= "function" then
			error(`Rodustry: the option "schematics" has a function for "{name}", not a {type(value)}`, 0)
		end
	end
	for _, name in { "list", "save", "delete" } do
		if given[name] == nil then
			error(`Rodustry: the option "schematics" needs a function "{name}"`, 0)
		end
	end
end

function SchematicStore.new(place: Functions, host: Host): SchematicStore
	return setmetatable({
		place = place,
		host = host,
		changes = RateLimit.new(SchematicStore.CHANGES, SchematicStore.CHANGES_PER_SECOND),
	}, SchematicStore)
end

-- What a schematic's bytes say, as far as it matters here: its name, if it has one, and all else, which is the same text for one
-- that only has another name. Nil if they are no schematic's. What is very large has nothing else, so that nobody can have the
-- server inflate much.
local MOST_INFLATED = 262144
-- "msch" and the version, a byte.
local HEADER = 5

local function partsOf(bytes: buffer): (boolean, string?, string?)
	local length = buffer.len(bytes)
	if length <= HEADER or buffer.readstring(bytes, 0, 4) ~= "msch" then
		return false, nil, nil
	end
	local body, problem = Zlib.inflatePrefix(bytes, HEADER, length - HEADER, MOST_INFLATED)
	if problem ~= nil and problem ~= "too large" then
		return false, nil, nil
	end
	local name: string? = nil
	local rest: { string } = {}
	-- Its width and height, two bytes each, and how many tags it has. Then the tags: twice a text and its length.
	local ok = pcall(function()
		local at = 5
		local function text(): string
			local size = buffer.readu8(body, at) * 256 + buffer.readu8(body, at + 1)
			at += 2 + size
			return buffer.readstring(body, at - size, size)
		end
		for _ = 1, buffer.readu8(body, 4) do
			local tag, value = text(), text()
			if tag == "name" then
				name = value
			elseif value ~= "" and value ~= "[]" and value ~= "{}" then
				-- The game writes empty ones into a schematic that had none.
				table.insert(rest, `{#tag} {tag}{#value} {value}`)
			end
		end
		table.sort(rest)
		table.insert(rest, buffer.readstring(body, 0, 4))
		table.insert(rest, buffer.readstring(body, at, buffer.len(body) - at))
	end)
	if not ok or (name ~= nil and utf8.len(name) == nil) then
		return false, nil, nil
	end
	return true, name, if problem == nil then table.concat(rest) else nil
end

-- Asks the place, and waits for its answer, but not for ever. Returns whether there was one, and what it is.
local function ask(self: SchematicStore, what: string, ...: any): (boolean, any, any)
	local answered: any = nil
	local late = false
	Guard.ask(`schematics.{what}`, (self.place :: any)[what], function(ok: boolean, first: any, second: any)
		answered = { ok = ok, first = first, second = second }
		if late then
			warn(`Rodustry: the place's schematics.{what} answered too late, and counts as failed`)
		end
	end, ...)
	local clock = self.host.clock
	local till = clock() + SchematicStore.PATIENCE
	while answered == nil and clock() < till do
		self.host.wait(0.1)
	end
	if answered == nil then
		late = true
		warn(`Rodustry: the place's schematics.{what} had no answer in {SchematicStore.PATIENCE} seconds`)
		return false, nil, nil
	end
	return answered.ok, answered.first, answered.second
end

local function isId(id: any): boolean
	return type(id) == "string" and #id <= 64 and string.match(id, "^[%w_%-]+$") ~= nil
end

-- What is wrong with one that the place lists, or its bytes.
local function read(one: any, taken: { [string]: boolean }): (string?, buffer?)
	if type(one) ~= "table" then
		return `is a \{ id, text \}, not a {type(one)}`, nil
	elseif not isId(one.id) then
		return `has an id of 1 to 64 letters, digits, "-" and "_", not {tostring(one.id)}`, nil
	elseif taken[one.id] then
		return `has the id of another, {one.id}`, nil
	elseif type(one.text) ~= "string" then
		return `, {one.id}, has a text, not a {type(one.text)}`, nil
	elseif #one.text > SchematicStore.MOST_TEXT then
		return `, {one.id}, is longer than {SchematicStore.MOST_TEXT} letters`, nil
	end
	local ok, bytes: any = (pcall :: any)(Base64Coder.decode, (string.gsub(one.text, "%s+", "")))
	if not ok or not partsOf(bytes) then
		return `, {one.id}, is no schematic's text`, nil
	end
	return nil, bytes
end

-- What the place has of a player's. What of it can't be is a warning, and the rest is there. If it has no answer nothing is, and
-- nothing of theirs is changed in this visit.
function SchematicStore.list(self: SchematicStore, player: Player): Own
	local own: Own = { files = {}, ids = {}, size = 0, held = false }
	local ok, all = ask(self, "list", player)
	if not ok then
		return own
	elseif type(all) ~= "table" then
		warn(`Rodustry: the place's schematics.list returns a list of \{ id, text \}, not {tostring(all)}`)
		return own
	elseif #all == 0 and next(all) ~= nil then
		warn(`Rodustry: the place's schematics.list returns a list, and not a table by names`)
		return own
	end
	own.held = true
	local taken: { [string]: boolean } = {}
	local count = 0
	for i, one in ipairs(all) do
		local wrong, bytes = read(one, taken)
		if wrong ~= nil then
			warn(`Rodustry: schematic {i} of the place's schematics.list {wrong}: it is left out`)
			continue
		end
		local size = buffer.len(bytes :: buffer)
		if count == SchematicStore.MOST or own.size + size > SchematicStore.MOST_BYTES then
			warn(
				`Rodustry: the place's schematics.list has {#all} for {player.Name}, and only the first {count} have room: `
					.. `{SchematicStore.MOST} at most, of {SchematicStore.MOST_BYTES} bytes together`
			)
			break
		end
		taken[one.id] = true
		count += 1
		local name = `{KeptFiles.SCHEMATICS}{one.id}.msch`
		own.files[name], own.ids[name] = bytes :: buffer, one.id
		own.size += size
	end
	return own
end

-- Whether the place did it, and if not, why, in words for the player.
local function settled(what: string, ok: boolean, done: any, why: any, otherwise: string): (boolean, string?)
	if not ok then
		return false, otherwise
	elseif done == true then
		return true, nil
	elseif done ~= false and (done ~= nil or why == nil) then
		-- One that forgets to say it is told, for the player's schematic goes back to what it was.
		warn(`Rodustry: the place's schematics.{what} returns true, or false and why, not {tostring(done)}`)
	end
	if why == nil then
		return false, otherwise
	elseif type(why) ~= "string" or why == "" or utf8.len(why) == nil then
		warn(`Rodustry: the place's schematics.{what} gives its reason as a text, not {tostring(why)}`)
		return false, otherwise
	end
	local last = utf8.offset(why, SchematicStore.MOST_WHY + 1)
	return false, if last ~= nil then string.sub(why, 1, last - 1) else why
end

local function mayChange(self: SchematicStore, player: Player, own: Own): string?
	if not own.held then
		return SchematicStore.NOT_LOADED
	elseif not self.changes:take(player.UserId, 1, self.host.clock()) then
		return SchematicStore.TOO_OFTEN
	end
	return nil
end

function SchematicStore.write(
	self: SchematicStore,
	player: Player,
	own: Own,
	name: string,
	bytes: buffer
): (boolean, string?)
	local not_ = mayChange(self, player, own)
	if not_ ~= nil then
		return false, not_
	end
	local before = own.files[name]
	local size = own.size + buffer.len(bytes) - (if before ~= nil then buffer.len(before) else 0)
	-- Base64 has four letters for three bytes.
	if math.ceil(buffer.len(bytes) / 3) * 4 > SchematicStore.MOST_TEXT then
		return false, SchematicStore.TOO_LARGE
	elseif size > SchematicStore.MOST_BYTES and size > own.size then
		return false, SchematicStore.NO_ROOM
	end
	if before == nil then
		local count = 0
		for _ in own.files do
			count += 1
		end
		if count >= SchematicStore.MOST then
			return false, SchematicStore.NO_ROOM
		end
	end
	local is, title, rest = partsOf(bytes)
	if not is then
		return false, SchematicStore.NO_SCHEMATIC
	end
	local shown = title or string.match(name, "([^/]+)%.[^./]*$") or "unknown"
	local what = "save"
	if before ~= nil and self.place.rename ~= nil and rest ~= nil then
		local _, old, same = partsOf(before)
		if same == rest and old ~= title then
			what = "rename"
		end
	end
	local id = own.ids[name] or self.host.newId()
	local ok, done, why = ask(self, what, player, id, shown, Base64Coder.encode(bytes))
	local kept, words = settled(what, ok, done, why, SchematicStore.NOT_SAVED)
	if kept then
		own.files[name], own.ids[name], own.size = bytes, id, size
	end
	return kept, words
end

function SchematicStore.erase(self: SchematicStore, player: Player, own: Own, name: string): (boolean, string?)
	local not_ = mayChange(self, player, own)
	if not_ ~= nil then
		return false, not_
	end
	local ok, done, why = ask(self, "delete", player, own.ids[name])
	local gone, words = settled("delete", ok, done, why, SchematicStore.NOT_DELETED)
	if gone then
		own.size -= buffer.len(own.files[name])
		own.files[name], own.ids[name] = nil, nil
	end
	return gone, words
end

return SchematicStore
