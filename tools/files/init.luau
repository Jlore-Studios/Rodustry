--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts upstream's own files (its texts, maps and base parts) where demo.project.json finds them, and with them the maps'
-- pictures. From the repository root, in half a minute:
--
--   lune run tools/files     writes build/files from upstream/. It isn't committed: a place without it runs with no texts.
local fs = require("@lune/fs")

local lib = require("@self/lib")
local previews = require("@self/previews")

if fs.isDir(lib.OUT) then
	fs.removeDir(lib.OUT)
end

local count, size = 0, 0
local function put(path: string, bytes: string)
	fs.writeDir(`{lib.OUT}/{path}`)
	for name, piece in lib.pieces(bytes) do
		fs.writeFile(`{lib.OUT}/{path}/{name}.txt`, piece)
	end
	count += 1
	size += #bytes
end
local function pack(path: string)
	local source = `{lib.SOURCE}/{path}`
	if fs.isDir(source) then
		for _, name in fs.readDir(source) do
			pack(`{path}/{name}`)
		end
		return
	end
	put(path, fs.readFile(source))
end

for _, name in lib.FILES do
	local list = lib.LISTS[name]
	if list ~= nil and not fs.isFile(`{lib.SOURCE}/{name}`) then
		put(
			name,
			list(function(folder: string): { string }
				return fs.readDir(`{lib.SOURCE}/{folder}`)
			end)
		)
	else
		pack((string.gsub(name, "/$", "")))
	end
end
for _, name in lib.MADE do
	if fs.isFile(`{lib.SOURCE}/{name}`) then
		pack(name)
	else
		print(
			`files: no {name}: sh tools/sprites/run.sh makes it. Run this again after it: without it there are no pictures of `
				.. `the maps either, and each player's game makes them itself, which takes some twenty seconds`
		)
	end
end
-- They need what upstream's packer makes: the blocks' colors.
if fs.isFile(`{lib.SOURCE}/{lib.MADE[1]}`) then
	for name, bytes in previews(lib.SOURCE) do
		put(`previews/{name}`, bytes)
	end
end
print(`files: wrote {count} files of {size // 1024} KB to {lib.OUT}`)
