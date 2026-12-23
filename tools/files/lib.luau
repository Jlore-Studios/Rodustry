--!strict
-- Rodustry: original file (GPL-3.0).
-- How upstream's own files go into a Roblox place: as StringValues, which Rojo makes of .txt files. A file is a folder of
-- its name in the folder of its directory, and in it are its pieces, "t1" and on for text or "b1" and on for bytes, as
-- Base64: a StringValue holds no more than 200,000 characters, and only text. roblox/shared/GameFiles.luau reads them.
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")

local lib = {}

lib.SOURCE = "upstream/mindustry/core/assets"
lib.OUT = "build/files"
lib.MOST = 190000

-- What LICENSES.md allows and the port reads. A name that ends in "/" is all of a directory.
lib.FILES = {
	"basepartnames",
	"baseparts/",
	"bundles/",
	"contributors",
	"locales",
	"logicids.dat",
	"maps/",
	"sprites/error.png",
}
-- What upstream's packer makes (sh tools/sprites/run.sh): a place built without it does with less.
lib.MADE = { "sprites/block_colors.png" }

-- A file's pieces, by name.
function lib.pieces(bytes: string): { [string]: string }
	local out: { [string]: string } = {}
	local isText = utf8.len(bytes) ~= nil
		and string.find(bytes, "%z") == nil
		and string.find(bytes, "\r", 1, true) == nil
	local text = if isText then bytes else Base64Coder.encode(buffer.fromstring(bytes))
	local kind = if isText then "t" else "b"
	local at, number = 1, 0
	repeat
		local last = math.min(at + lib.MOST - 1, #text)
		-- A character isn't cut in two: the next piece begins at the start of one.
		while last < #text and bit32.band(string.byte(text, last + 1), 0xC0) == 0x80 do
			last -= 1
		end
		number += 1
		out[kind .. number] = string.sub(text, at, last)
		at = last + 1
	until at > #text
	return out
end

return lib
