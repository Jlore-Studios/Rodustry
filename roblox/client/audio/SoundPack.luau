--!strict
-- Rodustry: original file (GPL-3.0).
-- Which sounds there are, as Assets is for sprites: whoever owns the place uploads sounds and names each by the file it
-- stands for, without its ending: "sounds/block/click", "music/game1" (SoundData has them all). The port ships none of
-- upstream's (LICENSES.md), and one that isn't in the pack is silent.
--
--   local pack = SoundPack.new({ ["sounds/block/click"] = { sound = "rbxassetid://...", seconds = 0.1 } })
--   HostFiles.new(kept, pack:files(resource, has))     the game's files, with a reference for each sound
--
-- tools/sounds uploads what may be used and writes the module RodustrySounds, whose text parse() reads: a line for each
-- sound, "name asset from seconds whose". Many are in one file there, so an entry can be a part of one.
local core = game:GetService("ReplicatedStorage"):WaitForChild("Rodustry"):WaitForChild("core")
local SoundData = require(core:WaitForChild("gen"):WaitForChild("SoundData")) :: any
local SoundEngine = require(
	game:GetService("ReplicatedStorage"):WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("SoundEngine")
) :: any

local SoundPack = {}
SoundPack.__index = SoundPack

export type Entry = {
	-- "rbxassetid://..." or any other content id.
	sound: string,
	-- How long it is.
	seconds: number,
	-- At which second of its file it begins, if other sounds are in there too.
	from: number?,
	-- Whose it is and under which license, if it isn't Rodustry's own.
	by: string?,
}

export type SoundPack = typeof(setmetatable({} :: { entries: { [string]: Entry } }, SoundPack))

function SoundPack.new(entries: { [string]: Entry }?): SoundPack
	return setmetatable({ entries = entries or {} }, SoundPack)
end

function SoundPack.parse(text: string): { [string]: Entry }
	local entries: { [string]: Entry } = {}
	for line in string.gmatch(text, "[^\n]+") do
		local name, id, from, length, by = string.match(line, "^(%S+) (%d+) (%S+) (%S+) ?(.*)$")
		local seconds = tonumber(length)
		if name == nil or seconds == nil or (from ~= "-" and tonumber(from) == nil) then
			error(`SoundPack.parse: not a sound's line: {line}`)
		end
		entries[name :: string] = {
			sound = `rbxassetid://{id}`,
			seconds = seconds,
			from = tonumber(from),
			by = if by ~= "" then by else nil,
		}
	end
	return entries
end

-- Whose the pack's sounds and music are, for the About screen, or nil if the pack is empty.
function SoundPack.credits(self: SoundPack): string?
	local lines, own = {}, 0
	for _, kind in
		{
			{ folder = "music/", title = "Music", one = "track", many = "tracks" },
			{ folder = "sounds/", title = "Sounds", one = "sound", many = "sounds" },
		}
	do
		local counts: { [string]: number } = {}
		local people: { string } = {}
		for name, entry in self.entries do
			if string.sub(name, 1, #kind.folder) ~= kind.folder then
				continue
			elseif entry.by == nil then
				own += 1
				continue
			end
			if counts[entry.by] == nil then
				table.insert(people, entry.by)
			end
			counts[entry.by] = (counts[entry.by] or 0) + 1
		end
		table.sort(people)
		for _, by in people do
			local count = counts[by]
			table.insert(
				lines,
				`{kind.title}: {count} {if count == 1 then kind.one else kind.many} of Mindustry's, by {by}.`
			)
		end
	end
	if own > 0 then
		table.insert(lines, `Sounds: {own} of Rodustry's own, in place of Mindustry's.`)
	end
	if #lines == 0 then
		return nil
	end
	table.insert(lines, "The rest of Mindustry's sounds and music isn't in this game.")
	return table.concat(lines, "\n")
end

-- What Speakers calls it.
local function nameOf(entry: Entry): string
	return if entry.from ~= nil then `{entry.sound} {entry.from} {entry.from + entry.seconds}` else entry.sound
end

-- The files of a host, with those of the sounds: what gives one, and what says whether it is there.
function SoundPack.files(
	self: SoundPack,
	resource: ((path: string) -> buffer?)?,
	has: ((path: string) -> boolean)?
): ((path: string) -> buffer?, (path: string) -> boolean)
	local known: { [string]: boolean } = {}
	for _, list in { SoundData.sounds, SoundData.music } do
		for _, data in list do
			known[data.path] = true
		end
	end
	local function get(path: string): buffer?
		if known[path] then
			local entry = self.entries[(string.gsub(path, "%.%w+$", ""))]
			return if entry ~= nil then SoundEngine.reference(nameOf(entry), entry.seconds) else buffer.create(0)
		end
		return if resource ~= nil then resource(path) else nil
	end
	return get,
		function(path: string): boolean
			return known[path] or (if has ~= nil then has(path) else get(path) ~= nil)
		end
end

return SoundPack
