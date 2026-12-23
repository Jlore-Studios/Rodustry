--!strict
-- Rodustry: original file (GPL-3.0).
-- The save versions no file of upstream's is left of, and each version's reader on the others' files:
-- data/upstream/vectors/save-versions.json, from tools/extract/VectorsSaves.java's versions(). Upstream's own files of
-- versions 1, 2, 4, 5, 7 to 11 and 13 are tests/bundledmaps.luau's.

local fs = require("@lune/fs")

local savefiles = require("../../savefiles")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local InflaterInputStream = require("../../../src/core/java/InflaterInputStream")
local io = require("../../io")

-- VectorsSaves.OLD_BASES
local BASES = {
	"tests/src/test/resources/77.msav",
	"core/assets/maps/default/triad.msav",
	"core/assets/maps/default/glacier.msav",
	"core/assets/maps/serpulo/frozenForest.msav",
	"core/assets/maps/serpulo/fungalPass.msav",
}

local function inflated(path: string): buffer
	local input: any =
		InflaterInputStream.new(ByteArrayInputStream.new(buffer.fromstring(fs.readFile(`upstream/mindustry/{path}`))))
	local parts = {}
	local chunk = buffer.create(65536)
	while true do
		local count = input:read(chunk)
		if count == -1 then
			return buffer.fromstring(table.concat(parts))
		end
		table.insert(parts, buffer.readstring(chunk, 0, count))
	end
end

-- VectorsSaves.remade: a save's bytes with another version, and with some of its regions, by their place from 0,
-- replaced.
local function remade(save: buffer, version: number, regions: { [number]: buffer }): buffer
	local parts = { buffer.readstring(save, 0, 4), string.pack(">i4", version) }
	local input = DataInputStream.new(ByteArrayInputStream.new(save))
	input:readInt()
	input:readInt()
	local i = 0
	while input:available() > 0 do
		local region = buffer.create(input:readInt())
		input:readFully(region)
		region = regions[i] or region
		table.insert(parts, string.pack(">i4", buffer.len(region)))
		table.insert(parts, buffer.tostring(region))
		i += 1
	end
	return buffer.fromstring(table.concat(parts))
end

local function check(label: string, seed: number, save: buffer, want: any)
	savefiles.begin(seed)
	local ok, err = pcall(savefiles.load, save)
	savefiles.same(
		if ok then (savefiles.written()) else savefiles.plainCauses(savefiles.causes(err)),
		if type(want) == "string" then savefiles.plainCauses(want) else want,
		label
	)
end

return savefiles.inGame({
	["each version reads the others' files as Java's does"] = function()
		local files = {}
		for i, path in BASES do
			files[i - 1] = inflated(path)
		end
		for _, row in savefiles.vectors("versions") do
			if #row == 3 then
				local base: number, version: number = row[1], row[2]
				local save = remade(files[base], version, {})
				check(`{BASES[base + 1]} as version {version}`, version, save, row[3])
			end
		end
	end,

	["versions 2, 3, 11 and 12 read regions of their own form"] = function()
		for _, row in savefiles.vectors("versions") do
			if #row == 5 then
				local base: any, version: number, place: number = row[1], row[2], row[3]
				local seed = version
				local save
				if type(base) == "string" then
					seed = tonumber(string.match(base, "%d+")) :: number
					save = savefiles.write(savefiles.scene(seed))
				else
					save = inflated(BASES[base + 1])
				end
				local regions = { [place] = io.unhex(row[4]) }
				if version == 11 then
					-- Version 11 had the content before the patches.
					local at = 8 + 4 + string.unpack(">i4", buffer.readstring(save, 8, 4))
					at += 4 + string.unpack(">i4", buffer.readstring(save, at, 4))
					local length = string.unpack(">i4", buffer.readstring(save, at, 4))
					regions[1] = buffer.fromstring(buffer.readstring(save, at + 4, length))
				end
				check(`{base} as version {version}`, seed, remade(save, version, regions), row[5])
			end
		end
	end,
})
