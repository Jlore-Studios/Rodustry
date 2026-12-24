--!strict
-- Rodustry: original file (GPL-3.0).
-- The files a player keeps between visits, on their way between the player's machine and the server: which remotes carry
-- them, and as what. All of them go to the player at once, in as many chunks as they take; a change comes back as a name
-- and the file's bytes, or no bytes for a file that is gone.
local Frames = require("./Frames")
local Plain = require("./Plain")

local KeptFiles = {}

-- A RemoteFunction: the chunk of that number, from 1, how many there are, whether what the player changes is kept, whether
-- nobody's is, how many schematics they may keep (Most), and, if the place has the schematics in a store of its own, whether those
-- were loaded. Asked for MORE and a number of schematics, only the last: the
-- player wants to add so many, or to change one, for 0.
KeptFiles.GET = "RodustryKept"
KeptFiles.MORE = "more"
-- A RemoteEvent: the next chunk of the player's changes.
KeptFiles.KEEP = "RodustryKeep"

export type Files = { [string]: buffer }
export type Change = { name: string, bytes: buffer? }
-- How many schematics a player may keep: as many as they like, for nil. False while the place has yet to say.
export type Most = number | false | nil

-- What a schematic's name begins with. The game reads them from nowhere else.
KeptFiles.SCHEMATICS = "schematics/"

function KeptFiles.isSchematic(name: string): boolean
	return string.sub(name, 1, #KeptFiles.SCHEMATICS) == KeptFiles.SCHEMATICS
end

-- Whether there is room for so many new schematics where there are count, or to change one, for 0. Not for sure, while the
-- place has yet to say.
function KeptFiles.fits(most: Most, count: number, adds: number): boolean
	return most == nil or (most ~= false and count + adds <= most)
end

-- What a name can be: a path in the game's data directory, "saves/1.msav".
local MOST_NAME = 200

function KeptFiles.isName(name: any): boolean
	return type(name) == "string" and name ~= "" and #name <= MOST_NAME and utf8.len(name) ~= nil
end

-- All the files as chunks, at least one.
function KeptFiles.pack(files: Files): { buffer }
	local names: { string } = {}
	for name in files do
		table.insert(names, name)
	end
	table.sort(names)
	local packets = {}
	for _, name in names do
		table.insert(packets, buffer.fromstring(name))
		table.insert(packets, files[name])
	end
	local chunks = Frames.stream(packets)
	return if #chunks == 0 then { buffer.create(0) } else chunks
end

function KeptFiles.unpack(chunks: { buffer }): Files
	local reader = Frames.Reader.new()
	local files: Files = {}
	local name: string? = nil
	for _, chunk in chunks do
		for _, packet in reader:read(chunk) do
			if name == nil then
				name = buffer.tostring(packet)
			else
				files[name] = packet
				name = nil
			end
		end
	end
	return files
end

-- Changes as chunks.
function KeptFiles.packChanges(changes: { Change }): { buffer }
	local packets = {}
	for i, change in changes do
		packets[i] = Plain.encode({ name = change.name, bytes = change.bytes })
	end
	return Frames.stream(packets)
end

-- The change that a packet of these chunks is, or nil if it is none.
function KeptFiles.change(packet: buffer): Change?
	local change = Plain.decodeFlat(packet)
	if
		change == nil
		or not KeptFiles.isName(change.name)
		or (change.bytes ~= nil and type(change.bytes) ~= "buffer")
	then
		return nil
	end
	return { name = change.name, bytes = change.bytes }
end

return KeptFiles
