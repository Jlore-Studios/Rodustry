--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts the sounds a place may have on Roblox, under the account or the group that owns the place, and what is where into the
-- place that rojo builds next. From the repository's root, after `sh tools/fetch-upstream.sh` (the music) and
-- `lune run tools/sounds/made` (the effects):
--
--   lune run tools/sounds pack                                  only packs, into build/sounds/pack: open its index.html to listen
--   ROBLOX_API_KEY=... lune run tools/sounds user 1234567       or: group 7654321
--
-- The key is one from create.roblox.com/dashboard/credentials with the Assets API's Read and Write. It goes to
-- apis.roblox.com alone, and is written nowhere. Whose place it is has to be the same as whose sounds they are: Roblox plays an
-- uploaded sound in no other place, unless its owner allows that.
--
-- What it takes: the files of upstream's whose entry in data/sounds/terms.json says yes, and the effects of
-- tools/sounds/made. An effect of upstream's in the place of a made one needs ffmpeg, to make it as the others are.
--
-- It writes build/sounds.json, which has what is uploaded, and build/RodustrySounds.luau. Stop it when you like: it goes on
-- from there. Keep build/sounds.json, since without it everything is uploaded anew. What Roblox refused isn't tried again
-- until its entry there is deleted. No audio file is ever committed.
local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local Terms = require("@self/Terms")
local lib = require("@self/lib")
local Made = require("@self/made/Sounds")

local KNOWN, MODULE, OUT = "build/sounds.json", "build/RodustrySounds.luau", "build/sounds/pack"
local CONVERTED = "build/sounds/converted.wav"

local kind, id = process.args[1], process.args[2]
local key = process.env.ROBLOX_API_KEY
if
	kind ~= "pack"
	and (
		(kind ~= "user" and kind ~= "group")
		or id == nil
		or string.match(id, "^%d+$") == nil
		or key == nil
		or key == ""
	)
then
	print("usage: ROBLOX_API_KEY=<key> lune run tools/sounds (user | group) <id>, or: lune run tools/sounds pack")
	process.exit(1)
end

for _, folder in { "build", "build/sounds" } do
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end
end

local host = {
	request = function(request)
		local ok, response = pcall(net.request, request :: any)
		if not ok then
			-- No answer is like a busy one.
			return { statusCode = 503, body = tostring(response), headers = {} }
		end
		return response :: any
	end,
	read = fs.readFile,
	exists = fs.isFile,
	hash = function(bytes)
		return serde.hash("sha256", bytes)
	end,
	wait = function(seconds)
		task.wait(seconds)
	end,
	log = function(text)
		print(`sounds: {text}`)
	end,
	save = function(known)
		fs.writeFile(KNOWN, serde.encode("json", known, true))
	end,
	loops = function(name)
		local made = Made.byName[name]
		return made ~= nil and made.loop
	end,
	convert = function(path)
		local arguments = { "-nostdin", "-v", "error", "-y", "-i", path, "-map_metadata", "-1", "-bitexact" }
		for _, argument in { "-ac", "1", "-ar", tostring(lib.RATE), "-c:a", "pcm_s16le", CONVERTED } do
			table.insert(arguments, argument)
		end
		local ran, result = pcall(process.exec, "ffmpeg", arguments)
		if not ran or not result.ok then
			return nil
		end
		local bytes = fs.readFile(CONVERTED)
		fs.removeFile(CONVERTED)
		return bytes
	end,
}

if not fs.isDir(lib.MADE) then
	print(`sounds: there are no effects in {lib.MADE}: lune run tools/sounds/made makes them. This goes on without`)
end
local files, lacking = lib.files(host :: any, Terms.read())
for _, why in lacking do
	print(`sounds: left out {why}`)
end
local known = if fs.isFile(KNOWN) then lib.known(fs.readFile(KNOWN)) else {}
local effects, tracks = 0, 0
for _, file in files do
	if file.ending == "ogg" then
		tracks += 1
	else
		effects += #file.parts
	end
end
local pending = lib.pending(host :: any, files, known)
print(
	`sounds: {effects} effects in {#files - tracks} files, and {tracks} tracks in one each: {#files} files, `
		.. `of which {#pending} are to be uploaded`
)
print(
	"sounds: in 30 days Roblox lets an account upload 2,000 audio files if it is ID verified, and 100 if not "
		.. "(docs/audio/assets). Another page of its (docs/cloud/guides/usage-assets) says 100 and 10"
)
if kind == "pack" then
	-- What an earlier run wrote is no part of this pack.
	if fs.isDir(OUT) then
		fs.removeDir(OUT)
	end
	fs.writeDir(OUT)
	for _, file in files do
		fs.writeFile(`{OUT}/{(string.gsub(file.name, "/", " "))}.{file.ending}`, file.bytes)
	end
	fs.writeFile(`{OUT}/index.html`, lib.page(files))
	print(`sounds: wrote them into {OUT}. Open {OUT}/index.html to listen`)
	process.exit(0)
end
local ok, count = pcall(lib.run, host :: any, key :: string, { kind = kind, id = id } :: any, files, known)
local module, named = lib.module(host :: any, files, known)
fs.writeFile(MODULE, module)
print(`sounds: {named} of {effects + tracks} sounds and tracks are on Roblox, and in {MODULE}. Build the place again.`)
if not ok then
	print(`sounds: stopped: {count}`)
	process.exit(1)
end
local refused = 0
for _, file in files do
	local upload = known[serde.hash("sha256", file.bytes)]
	refused += if upload ~= nil and upload.refused ~= nil then 1 else 0
end
print(
	`sounds: {count} files are new, {#lib.pending(host :: any, files, known)} not done, and Roblox won't have {refused}`
)
