--!strict
-- Rodustry: original file (GPL-3.0).
-- The entries of the menu in the server's world (Server.start's paused, docs/API.md): the names of the game's own, and tables for a
-- place's: { id = "shop", text = "Shop", icon = "cart" }. What a list may be, how the server tells its clients, and where a place's own stand.
--
--   Entries.check(paused, Server.PAUSED, Iconc.NAMES)     an error that says what is wrong, if something is
--   Entries.read(Entries.write(paused))      the same list, over two texts
--   Entries.ids(paused)                      the ids of the place's own, which a client may say were pressed
--   Entries.own(paused)                      the place's own, each with the game's entry that it stands before
local Entries = {}

-- How many a place may have of its own, and how many letters an id and a text.
Entries.MOST, Entries.MOST_ID, Entries.MOST_TEXT = 12, 32, 32

-- icon: a name of core/gen/Icon's, or nil for a button with a text alone.
export type Entry = { id: string, text: string, icon: string? }
export type List = { string | Entry }

local FIELDS = { id = true, text = true, icon = true }

local function fail(why: string)
	error(`Rodustry: the option "paused" {why}`, 0)
end

local function checkOwn(entry: any, all: { string }, icons: { string }, seen: { [string]: boolean })
	for field in entry do
		if FIELDS[field] == nil then
			fail(`has an entry with "{tostring(field)}": one of a place's own is \{ id, text, icon? }`)
		end
	end
	local id, text, icon = entry.id, entry.text, entry.icon
	if type(id) ~= "string" or #id > Entries.MOST_ID or string.match(id, "^[%w_%-]+$") == nil then
		fail(`has an entry whose id is no text of 1 to {Entries.MOST_ID} letters, digits, "_" and "-": {tostring(id)}`)
	elseif table.find(all, id) ~= nil then
		fail(`has an entry of the place's own with the id "{id}", which is one of the game's`)
	elseif seen[id] then
		fail(`has two entries with the id "{id}"`)
	end
	seen[id] = true
	local letters = if type(text) == "string" then utf8.len(text) else nil
	if letters == nil or letters > Entries.MOST_TEXT or string.match(text, "%S") == nil or string.match(text, "%c") then
		fail(`has the entry "{id}", whose text isn't one line of 1 to {Entries.MOST_TEXT} letters`)
	elseif icon ~= nil and (type(icon) ~= "string" or table.find(icons, icon) == nil) then
		fail(`has the entry "{id}" with an icon that there isn't: "{tostring(icon)}"`)
	end
end

-- all: the names of the game's. icons: those of the icons.
function Entries.check(list: List?, all: { string }, icons: { string })
	if list == nil then
		return
	end
	local seen: { [string]: boolean } = {}
	local count = 0
	for key, entry: any in list :: any do
		if type(key) ~= "number" then
			fail(`is a list, and has "{tostring(key)}" by name`)
		elseif type(entry) == "table" then
			checkOwn(entry, all, icons, seen)
			count += 1
		elseif type(entry) ~= "string" then
			fail(`has names and tables, not a {type(entry)}`)
		elseif table.find(all, entry) == nil then
			fail(`has no entry "{entry}"`)
		end
	end
	if count > Entries.MOST then
		fail(`has {Entries.MOST} entries of the place's own at most, not {count}`)
	end
end

-- The names and the ids, "settings,shop,quit", and what there is to the ids: a line for each, its fields between tabs. Nil without any.
function Entries.write(list: List): (string, string?)
	local names, own = {}, {}
	for i, entry: any in list do
		if type(entry) == "table" then
			names[i] = entry.id
			table.insert(own, `{entry.id}\t{entry.icon or ""}\t{entry.text}`)
		else
			names[i] = entry
		end
	end
	return table.concat(names, ","), if #own > 0 then table.concat(own, "\n") else nil
end

function Entries.read(names: string, own: string?): List
	local byId: { [string]: Entry } = {}
	for _, line in string.split(own or "", "\n") do
		local id, icon, text = string.match(line, "^([^\t]*)\t([^\t]*)\t(.*)$")
		if id ~= nil then
			byId[id] = { id = id, text = text :: string, icon = if icon ~= "" then icon else nil }
		end
	end
	local out: { any } = {}
	if names ~= "" then
		for i, name in string.split(names, ",") do
			out[i] = byId[name] or name
		end
	end
	return out
end

function Entries.ids(list: List?): { [string]: boolean }
	local out = {}
	for _, entry: any in (list or {}) :: any do
		if type(entry) == "table" then
			out[entry.id] = true
		end
	end
	return out
end

-- The game's entries keep the game's order, whatever the list's is. One of the place's own stands before the next of them in the list:
-- `before`, nil for one that has none after it (PausedDialog.own).
function Entries.own(list: List): { { id: string, text: string, icon: string?, before: string? } }
	local out = {}
	for i, entry: any in list do
		if type(entry) == "table" then
			local before: string? = nil
			for j = i + 1, #list do
				local next: any = list[j]
				if type(next) == "string" then
					before = next
					break
				end
			end
			table.insert(out, { id = entry.id, text = entry.text, icon = entry.icon, before = before })
		end
	end
	return out
end

return table.freeze(Entries)
