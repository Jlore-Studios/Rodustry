--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's base parts for the specs of src/core/ai, from data/upstream/vectors/pathbases.json, which holds each file's
-- bytes and what Java read in it. use() puts the files among the game's assets.
local Core = require("../src/core/arc/Core")
local FileSystem = require("../src/core/java/FileSystem")
local MockFiles = require("../src/core/arc/mock/MockFiles")
local Point2 = require("../src/core/arc/math/geom/Point2")
local base64 = require("./base64")
local fs = require("@lune/fs")
local json = require("../tools/json")

local baseparts = {}

baseparts.vectors = json.decode(fs.readFile("data/upstream/vectors/pathbases.json")) :: any

local assets: { [string]: buffer } = {}
local names = {}
for _, file in baseparts.vectors.files do
	assets["baseparts/" .. file.name] = base64(file.data)
	table.insert(names, file.name)
end
assets.basepartnames = buffer.fromstring(table.concat(names, "\n"))

local function point(p: any): string
	return `{p.x},{p.y}`
end

-- What a config is, as VectorsPathfinding.configName writes it.
function baseparts.config(config: any): string
	if config == nil then
		return ""
	elseif getmetatable(config) == Point2 :: any then
		return "@point " .. point(config)
	elseif type(config) == "boolean" or type(config) == "number" then
		return `@value {config}`
	elseif type(config) == "buffer" then
		return "@bytes " .. buffer.tostring(config)
	elseif config[1] ~= nil or next(config) == nil then
		local points = {}
		for i, p in config do
			points[i] = point(p)
		end
		return "@points " .. table.concat(points, ";")
	end
	return config.name
end

-- What Java wrote for a config, with its bytes as they are.
function baseparts.want(config: string): string
	local bytes = string.match(config, "^@bytes (.*)$")
	return if bytes == nil then config else "@bytes " .. buffer.tostring(base64(bytes))
end

-- The bytes of one of the files, or nil: what a host's own reader gives.
function baseparts.read(path: string): buffer?
	return assets[path]
end

-- Runs body with the parts in place, and takes them out again.
function baseparts.use(body: () -> ())
	local filesBefore, systemBefore = Core.files, FileSystem.current
	Core.files = MockFiles.new()
	FileSystem.current = FileSystem.memory(nil, assets)
	local ok, err = pcall(body)
	Core.files, FileSystem.current = filesBefore, systemBefore
	if not ok then
		error(err, 0)
	end
end

return baseparts
