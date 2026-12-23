--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts the game's images on Roblox, under the account or the group that owns the place, and their ids into the place that
-- rojo builds next. From the repository root, after `sh tools/sprites/run.sh` has made the images:
--
--   ROBLOX_API_KEY=... lune run tools/upload user 1234567       or: group 7654321
--
-- The key is one from create.roblox.com/dashboard/credentials with the Assets API's Read and Write. It goes to
-- apis.roblox.com alone, and is written nowhere.
--
-- It writes build/images.json, which has what is uploaded, and build/RodustryImages.luau. Stop it when you like: it goes on
-- from there. Keep build/images.json, since without it everything is uploaded anew. Without a key, `lune run tools/upload
-- pack` only writes the images into build/images, to look at.
local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local json = require("./json")
local lib = require("@self/lib")
local pictures = require("../roblox/client/Pictures")

local KNOWN, MODULE, IMAGES = "build/images.json", "build/RodustryImages.luau", "build/images"
local CURSORS = { "cursor", "drill", "hand", "ibeam", "repair", "target", "unload" }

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
	print("usage: ROBLOX_API_KEY=<key> lune run tools/upload (user | group) <id>, or: lune run tools/upload pack")
	process.exit(1)
end
if not fs.isDir(lib.SPRITES) then
	print("upload: there are no images yet: run sh tools/sprites/run.sh")
	process.exit(1)
end

local host: lib.Host = {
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
	log = print,
	save = function(known)
		fs.writeFile(KNOWN, serde.encode("json", known))
	end,
}

fs.writeDir("build")
local known: { [string]: string } = if fs.isFile(KNOWN) then json.decode(fs.readFile(KNOWN)) else {}
print("upload: packing the sprites")
local images = lib.images(host, json.decode(fs.readFile("data/upstream/sprites.json")), pictures, CURSORS)
if kind == "pack" then
	fs.writeDir(IMAGES)
	for _, image in images do
		-- A picture can be in a folder of the game's: "planets/...".
		local name = string.gsub(string.gsub(image.name, "%.png$", ""), "/", " ")
		fs.writeFile(`{IMAGES}/{name}.png`, image.png)
	end
	print(`upload: wrote {#images} images into {IMAGES}`)
	process.exit(0)
end
local ok, count, refused = pcall(lib.run, host, key :: string, { kind = kind, id = id } :: any, images, known)
local module, named = lib.module(host, images, known)
fs.writeFile(MODULE, module)
print(`upload: {named} of {#images} images are on Roblox, and in {MODULE}. Build the place again.`)
if not ok then
	print(`upload: stopped: {count}`)
	process.exit(1)
end
print(`upload: {count} were new, and Roblox wouldn't have {#(refused :: { string })}`)
