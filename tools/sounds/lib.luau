--!strict
-- Rodustry: original file (GPL-3.0).
-- Makes a place's sounds into few files, uploads them through Open Cloud's Assets API, and writes the module that tells the
-- client what is where. What reaches outside is given, so that tests/tools/SoundUpload.spec.luau can run it against a stand-in.
--
-- An account may upload few audio files a month, so the effects go many into one file, a sheet for each folder of theirs,
-- and the client plays a part of it (Sound.PlaybackRegion). A track is a file of its own.
--
-- Between two effects is silence, GAP seconds of it: a player that stops a little late mustn't be heard to begin the next. One
-- that goes round, as a machine's hum, has its own end before it and its own beginning after it instead, so that one that
-- jumps back a little late plays on where a jump would have gone, and nothing clicks.
local SoundData = require("../../src/core/gen/SoundData")
local Terms = require("./Terms")
local json = require("../json")
local serde = require("@lune/serde")
local upload = require("../upload/lib")

local lib = {}

lib.ASSETS = "upstream/mindustry/core/assets/"
lib.MADE = "build/sounds/made/"
lib.RATE = 44100
-- Seconds between two effects of a sheet, half of it on each side.
lib.GAP = 0.5
-- What Roblox takes (create.roblox.com/docs/audio/assets, read on 2026-12-24): under 20 MB, 7 minutes and 48 kHz.
lib.MOST_BYTES, lib.MOST_SECONDS, lib.MOST_RATE = 20 * 1000 * 1000 - 1, 7 * 60 - 1, 48000
-- How often it is asked whether an upload is done, once a second.
lib.ASKS = 60
-- A sound whose last LAST samples are louder than this, of 32767, goes round: one that ends has faded out by then.
local LAST, QUIET = 64, 160

export type Host = upload.Host & {
	-- Makes an audio file into a WAV of one channel, 16 bits and lib.RATE, or nil if there is nothing here that can.
	convert: (path: string) -> string?,
}

-- A sound's place in a file: nil for all of it. by says whose it is, for the credits, if it isn't Rodustry's own.
export type Part = { name: string, from: number?, seconds: number, by: string? }
export type File = { name: string, ending: string, bytes: string, seconds: number, parts: { Part } }

-- What is known of an upload, by its file's hash: its id once it is there, the operation while Roblox is at it, or why Roblox
-- won't have it.
export type Upload = { name: string, id: string?, operation: string?, refused: string? }
export type Known = { [string]: Upload }

-- The samples of a WAV of one channel, 16 bits and lib.RATE. Errors on any other file.
function lib.samples(path: string, file: string): buffer
	local bytes = buffer.fromstring(file)
	local size = buffer.len(bytes)
	if size < 12 or buffer.readstring(bytes, 0, 4) ~= "RIFF" or buffer.readstring(bytes, 8, 4) ~= "WAVE" then
		error(`{path}: no WAV file`, 0)
	end
	local at, fits = 12, false
	while at + 8 <= size do
		local kind, length = buffer.readstring(bytes, at, 4), buffer.readu32(bytes, at + 4)
		at += 8
		if kind == "fmt " then
			fits = buffer.readu16(bytes, at + 2) == 1
				and buffer.readu32(bytes, at + 4) == lib.RATE
				and buffer.readu16(bytes, at + 14) == 16
		elseif kind == "data" then
			if not fits then
				error(`{path}: a sheet takes WAVs of one channel, 16 bits and {lib.RATE} samples a second`, 0)
			end
			-- A program that writes into a pipe doesn't know the length, and says as much as there can be.
			length = math.min(length, size - at)
			length -= length % 2
			local out = buffer.create(length)
			buffer.copy(out, 0, bytes, at, length)
			return out
		end
		at += length + length % 2
	end
	return error(`{path}: a WAV file without samples`, 0)
end

local function wav(samples: buffer): string
	local size = buffer.len(samples)
	local head = buffer.create(44)
	buffer.writestring(head, 0, "RIFF")
	buffer.writeu32(head, 4, 36 + size)
	buffer.writestring(head, 8, "WAVEfmt ")
	buffer.writeu32(head, 16, 16)
	buffer.writeu16(head, 20, 1)
	buffer.writeu16(head, 22, 1)
	buffer.writeu32(head, 24, lib.RATE)
	buffer.writeu32(head, 28, lib.RATE * 2)
	buffer.writeu16(head, 32, 2)
	buffer.writeu16(head, 34, 16)
	buffer.writestring(head, 36, "data")
	buffer.writeu32(head, 40, size)
	return buffer.tostring(head) .. buffer.tostring(samples)
end

-- An Ogg Vorbis file's length in seconds, and its samples a second: the last page says how many samples there were.
function lib.ogg(path: string, file: string): (number, number)
	local id = string.find(file, "\1vorbis", 1, true)
	local last: number? = nil
	local at: number? = string.find(file, "OggS", 1, true)
	while at ~= nil do
		last = at
		at = string.find(file, "OggS", at + 4, true)
	end
	if id == nil or last == nil then
		error(`{path}: no Ogg Vorbis file`, 0)
	end
	local bytes = buffer.fromstring(file)
	local rate = buffer.readu32(bytes, id - 1 + 12)
	local first = last :: number - 1
	return (buffer.readu32(bytes, first + 6) + buffer.readu32(bytes, first + 10) * 4294967296) / rate, rate
end

local function goesRound(samples: buffer): boolean
	local size = buffer.len(samples)
	for at = math.max(0, size - LAST * 2), size - 2, 2 do
		if math.abs(buffer.readi16(samples, at)) > QUIET then
			return true
		end
	end
	return false
end

-- One sheet of these effects, in their order.
local function sheet(name: string, effects: { { name: string, samples: buffer, by: string? } }): File
	local half = math.floor(lib.GAP * lib.RATE / 2) * 2
	local size = 0
	for _, effect in effects do
		size += buffer.len(effect.samples) + half * 2
	end
	local all = buffer.create(size)
	local parts: { Part } = {}
	local at = 0
	for _, effect in effects do
		local samples = effect.samples
		local length = buffer.len(samples)
		at += half
		buffer.copy(all, at, samples)
		if goesRound(samples) then
			for i = 0, half - 2, 2 do
				buffer.writei16(all, at + length + i, buffer.readi16(samples, i % length))
				buffer.writei16(all, at - 2 - i, buffer.readi16(samples, length - 2 - i % length))
			end
		end
		table.insert(parts, {
			name = effect.name,
			from = at / 2 / lib.RATE,
			seconds = length / 2 / lib.RATE,
			by = effect.by,
		})
		at += length + half
	end
	return { name = name, ending = "wav", bytes = wav(all), seconds = size / 2 / lib.RATE, parts = parts }
end

local function plain(path: string): string
	return (string.gsub(path, "%.%w+$", ""))
end

-- The files to upload, and why each file of upstream's that may be used isn't in them. The sheets first: without the effects a
-- game is more silent than without a track.
function lib.files(host: Host, terms: { Terms.Term }): ({ File }, { string })
	local out: { File }, lacking: { string } = {}, {}
	local byName: { [string]: Terms.Term } = {}
	for _, term in terms do
		byName[term.file] = term
	end
	-- A file of upstream's that may be used, and whose it is.
	local function theirs(path: string): (string?, string?)
		local name = plain(path)
		local term = byName[name]
		if term == nil or term.use ~= "yes" then
			return nil, nil
		elseif not host.exists(lib.ASSETS .. path) then
			table.insert(lacking, `{name}: there is no {lib.ASSETS}{path}: run sh tools/fetch-upstream.sh`)
			return nil, nil
		end
		local bytes = host.read(lib.ASSETS .. path)
		local allowed, why = Terms.allowed(terms, name, bytes)
		if not allowed then
			table.insert(lacking, why :: string)
			return nil, nil
		end
		return bytes, `{term.author}, {term.license}`
	end

	local folders: { string } = {}
	local effects: { [string]: { any } } = {}
	for _, data in SoundData.sounds do
		local name = plain(data.path)
		local bytes, by = theirs(data.path)
		if bytes ~= nil then
			bytes = host.convert(lib.ASSETS .. data.path)
			if bytes == nil then
				table.insert(lacking, `{name}: only ffmpeg can make it into what a sheet takes, and there is none here`)
			end
		end
		local made = `{lib.MADE}{data.name}.wav`
		if bytes == nil and host.exists(made) then
			bytes, by = host.read(made), nil
		end
		if bytes ~= nil then
			local folder = string.match(name, "^sounds/(.+)/[^/]+$") or "sounds"
			if effects[folder] == nil then
				effects[folder] = {}
				table.insert(folders, folder)
			end
			table.insert(effects[folder], { name = name, samples = lib.samples(name, bytes), by = by })
		end
	end
	table.sort(folders)
	local most = math.min(lib.MOST_BYTES - 44, math.floor(lib.MOST_SECONDS * lib.RATE) * 2)
	for _, folder in folders do
		local group, size, count = {}, 0, 0
		local function finish()
			if #group > 0 then
				count += 1
				table.insert(out, sheet(if count == 1 then folder else `{folder}{count}`, group))
				group, size = {}, 0
			end
		end
		for _, effect in effects[folder] do
			local length = buffer.len(effect.samples) + math.ceil(lib.GAP * lib.RATE) * 2
			if size + length > most then
				finish()
			end
			table.insert(group, effect)
			size += length
		end
		finish()
	end

	for _, data in SoundData.music do
		local bytes, by = theirs(data.path)
		if bytes ~= nil then
			local seconds, rate = lib.ogg(data.path, bytes)
			if #bytes > lib.MOST_BYTES or seconds > lib.MOST_SECONDS or rate > lib.MOST_RATE then
				table.insert(lacking, `{plain(data.path)}: Roblox takes no file this large, long or fine`)
				continue
			end
			local part: Part = { name = plain(data.path), from = nil, seconds = seconds, by = by }
			table.insert(out, {
				name = part.name,
				ending = "ogg",
				bytes = bytes,
				seconds = seconds,
				parts = { part },
			})
		end
	end
	return out, lacking
end

-- An upload's body, as multipart/form-data. The boundary must not be in the file.
function lib.body(creator: upload.Creator, file: File, boundary: string): string
	local others: { string } = {}
	for _, part in file.parts do
		if part.by ~= nil and table.find(others, part.by) == nil then
			table.insert(others, part.by)
		end
	end
	local request = serde.encode("json", {
		assetType = "Audio",
		displayName = string.sub(`Rodustry {(string.gsub(file.name, "/", " "))}`, 1, 50),
		description = if file.ending == "ogg"
			then `Mindustry's music, by {table.concat(others, "; ")}.`
			else "Sound effects of Rodustry (GPL-3.0), many in one file." .. (if #others > 0
				then ` Some by {table.concat(others, "; ")}.`
				else ""),
		creationContext = {
			creator = if creator.kind == "group" then { groupId = creator.id } else { userId = creator.id },
		},
	})
	local kind = if file.ending == "ogg" then "audio/ogg" else "audio/wav"
	return `--{boundary}\r\nContent-Disposition: form-data; name="request"\r\n\r\n{request}\r\n`
		.. `--{boundary}\r\nContent-Disposition: form-data; name="fileContent"; filename="audio.{file.ending}"\r\n`
		.. `Content-Type: {kind}\r\n\r\n{file.bytes}\r\n--{boundary}--\r\n`
end

-- The files that known has nothing for, or an upload that isn't done.
function lib.pending(host: Host, files: { File }, known: Known): { File }
	local out = {}
	for _, file in files do
		local have = known[host.hash(file.bytes)]
		if have == nil or have.operation ~= nil then
			table.insert(out, file)
		end
	end
	return out
end

-- Uploads what is pending. Returns how many files are new on Roblox. Each step is saved at once, since an upload that is made
-- twice counts twice against what an account may upload: after an error, or a stop, this goes on where it was.
function lib.run(
	host: Host & { save: (known: any) -> () },
	key: string,
	creator: upload.Creator,
	files: { File },
	known: Known
): number
	local count = 0
	for _, file in lib.pending(host, files, known) do
		local hash = host.hash(file.bytes)
		local headers = { ["x-api-key"] = key }
		local operation: any
		local begun = known[hash]
		if begun ~= nil then
			-- Roblox forgets an operation after a while.
			local asking = { url = `{upload.OPERATION}{begun.operation}`, method = "GET" :: "GET", headers = headers }
			local ok, answer = pcall(upload.ask, host, asking)
			if ok then
				operation = answer
			elseif string.find(tostring(answer), "answered 404", 1, true) == nil then
				error(answer, 0)
			end
		end
		if operation == nil then
			local boundary = `rodustry-{hash}`
			operation = upload.ask(host, {
				url = upload.CREATE,
				method = "POST",
				headers = {
					["x-api-key"] = key,
					["content-type"] = `multipart/form-data; boundary={boundary}`,
				},
				body = lib.body(creator, file, boundary),
			})
			known[hash] = { name = file.name, operation = operation.path }
			host.save(known)
		end
		for _ = 1, lib.ASKS do
			if operation.done then
				break
			end
			host.wait(1)
			local path = known[hash].operation
			operation = upload.ask(host, { url = `{upload.OPERATION}{path}`, method = "GET", headers = headers })
		end
		if not operation.done then
			host.log(`{file.name}: Roblox is still at it. Run this again, and it asks for it`)
			continue
		end
		local response = operation.response
		local judged = if response ~= nil and response.moderationResult ~= nil
			then response.moderationResult.moderationState
			else nil
		if response ~= nil and response.assetId ~= nil and judged ~= "Rejected" then
			known[hash] = { name = file.name, id = tostring(response.assetId) }
			count += 1
			host.log(`{file.name}: {response.assetId}{if judged ~= nil then `, {judged}` else ""}`)
		else
			local why = operation.error or operation.status
			local reason = if judged == "Rejected"
				then "its moderators rejected it"
				elseif why ~= nil and why.message ~= nil then tostring(why.message)
				else "no reason given"
			known[hash] = { name = file.name, refused = reason }
			host.log(`{file.name}: Roblox won't have it: {reason}`)
		end
		host.save(known)
	end
	return count
end

local function short(number: number): string
	return (string.gsub(string.gsub(string.format("%.6f", number), "0+$", ""), "%.$", ""))
end

-- The module for the place, which SoundPack.parse reads, and how many sounds and tracks are in it.
function lib.module(host: Host, files: { File }, known: Known): (string, number)
	local lines = {}
	for _, file in files do
		local have = known[host.hash(file.bytes)]
		if have ~= nil and have.id ~= nil then
			for _, part in file.parts do
				local from = if part.from ~= nil then short(part.from) else "-"
				local by = if part.by ~= nil then ` {part.by}` else ""
				table.insert(lines, `{part.name} {have.id} {from} {short(part.seconds)}{by}`)
			end
		end
	end
	return `--!strict\n-- Rodustry: original file (GPL-3.0).\n`
		.. `-- Generated by tools/sounds: which Roblox asset each sound is in, from which second and how long, and whose it is.\n`
		.. `return [[\n{table.concat(lines, "\n")}\n]]\n`,
		#lines
end

-- A page to listen to the files with, a player for each sound.
function lib.page(files: { File }): string
	local rows = {}
	for _, file in files do
		local path = `{(string.gsub(file.name, "/", " "))}.{file.ending}`
		table.insert(rows, `<h2>{path}, {short(math.round(file.seconds))} s</h2>`)
		for _, part in file.parts do
			local region = if part.from ~= nil then `#t={short(part.from)},{short(part.from + part.seconds)}` else ""
			table.insert(
				rows,
				`<p>{part.name}{if part.by ~= nil then ` ({part.by})` else ""}<br>`
					.. `<audio controls preload="none" src="{path}{region}"></audio></p>`
			)
		end
	end
	return `<!DOCTYPE html>\n<meta charset="utf-8">\n<title>Rodustry's sounds</title>\n{table.concat(rows, "\n")}\n`
end

function lib.known(text: string): Known
	return json.decode(text)
end

return lib
