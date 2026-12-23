--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's base parts for the specs of src/core/ai, from data/upstream/vectors/pathbases.json, which holds what Java's
-- Schematics read of each file. use() has BaseRegistry read them through a stand-in for game/Schematics and Core.files,
-- until the port has the first and the files.
local BaseRegistry: any = require("../src/core/ai/BaseRegistry")
local Core = require("../src/core/arc/Core")
local Num = require("../src/core/java/Num")
local Seq = require("../src/core/arc/struct/Seq")
local Vars: any = require("../src/core/Vars")
local World = require("../src/core/core/World")
local fs = require("@lune/fs")
local json = require("../tools/json")

local f32, idiv, int16 = Num.f32, Num.idiv, Num.int16

local baseparts = {}

baseparts.vectors = json.decode(fs.readFile("data/upstream/vectors/pathbases.json")) :: any

local files: { [string]: any } = {}
local names = {}
for _, file in baseparts.vectors.files do
	files["baseparts/" .. file.name] = file
	table.insert(names, file.name)
end

-- What a config is in the vectors: content by its name, "" for none, or false for what isn't content.
local function config(name: any): any
	if name and name ~= "" then
		local content = Vars.content
		return content:item(name)
			or content:liquid(name)
			or content:unit(name)
			or content:block(name)
			or error(`no content {name}`)
	end
	return nil
end

local Schematics = {}

function Schematics.read(fi: any): any
	local file = files[fi.path]
	local tiles = Seq.new()
	for i = 1, #file.tiles, 5 do
		tiles:add({
			block = Vars.content:block(baseparts.vectors.blocks[file.tiles[i] + 1]),
			x = file.tiles[i + 1],
			y = file.tiles[i + 2],
			rotation = file.tiles[i + 3],
			config = config(file.tiles[i + 4]),
		})
	end
	return { name = file.name, width = file.w, height = file.h, tiles = tiles }
end

-- A schematic a quarter turned, as Schematics.rotated does, but for the configs that are points.
local function rotated(input: any, direction: number): any
	local ox, oy = idiv(input.width, 2), idiv(input.height, 2)
	local tiles = Seq.new()
	for _, tile in input.tiles do
		local offset = tile.block.offset
		local wx = f32((tile.x - ox) * 8 + offset)
		local wy = f32((tile.y - oy) * 8 + offset)
		if direction >= 0 then
			wx, wy = -wy, wx
		else
			wx, wy = wy, -wx
		end
		tiles:add({
			block = tile.block,
			x = int16(World.toTile(f32(wx - offset)) + ox),
			y = int16(World.toTile(f32(wy - offset)) + oy),
			rotation = (tile.rotation + direction) % 4,
			config = tile.config,
		})
	end
	return { name = input.name, width = input.height, height = input.width, tiles = tiles }
end

function Schematics.rotate(input: any, times: number): any
	for _ = 1, math.abs(times) do
		input = rotated(input, if times > 0 then 1 else -1)
	end
	return input
end

-- Runs body with the parts in place, and takes them out again.
function baseparts.use(body: () -> ())
	local filesBefore, schematicsBefore = Core.files, BaseRegistry.schematics
	Core.files = {
		internal = function(_self: any, path: string): any
			return {
				path = path,
				readString = function(): string
					assert(path == "basepartnames", path)
					return table.concat(names, "\n")
				end,
			}
		end,
	}
	BaseRegistry.schematics = Schematics
	local ok, err = pcall(body)
	Core.files, BaseRegistry.schematics = filesBefore, schematicsBefore
	if not ok then
		error(err, 0)
	end
end

return baseparts
