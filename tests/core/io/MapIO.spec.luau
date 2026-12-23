--!strict
-- Rodustry: original file (GPL-3.0).
-- MapIO's pictures against Java's: data/upstream/vectors/save-previews.json, from tools/extract/VectorsSaves.java's
-- previews(). The rest of MapIO is SaveIO.spec's and tests/bundledmaps.luau's.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local assert = require("../../assert")
local savefiles = require("../../savefiles")
local ColorMapper = require("../../../src/core/world/ColorMapper")
local Fi = require("../../../src/core/arc/files/Fi")
local MapIO = require("../../../src/core/io/MapIO")
local Vars = require("../../../src/core/Vars") :: any

-- Every how many files it takes, as one takes seconds: all of them matched when this was written.
local EVERY = 7

return savefiles.inGame({
	["draws upstream's maps, from their files and loaded, as Java does"] = function()
		local rows = savefiles.vectors("previews")
		ColorMapper.load()
		local world = Vars.world
		for at, file in savefiles.vectors("files") do
			local i, row = at - 1, rows[at]
			if i % EVERY == 0 then
				local copy = Fi.new("map.msav")
				copy:writeBytes(buffer.fromstring(fs.readFile(`upstream/mindustry/{file.path}`)), false)
				local map: any = MapIO.createMap(copy, false)
				Vars.logic:reset()
				local width = if i % 3 ~= 2 then map.width elseif i % 2 == 0 then map.width - 7 else map.width + 7
				world:resize(width, map.height)
				local ok, preview = pcall(MapIO.generatePreview, map)
				local ours: { any } = {
					if ok then savefiles.image(preview) else savefiles.causes(preview),
					map.spawns,
					savefiles.teams(map),
				}
				if #row > 3 then
					savefiles.begin(i)
					MapIO.loadMap(map)
					table.insert(ours, savefiles.image(MapIO.generatePreview(world.tiles)))
					local written = MapIO.writeImage(world.tiles)
					Vars.logic:reset()
					world:loadGenerator(written.width, written.height, function(tiles: any)
						tiles:fill()
						MapIO.readImage(written, tiles)
					end)
					local blocks = {}
					for _, tile in world.tiles do
						table.insert(blocks, `{tile:floorID()} {tile:overlayID()} {tile:blockID()},`)
					end
					table.insert(ours, savefiles.image(written))
					table.insert(ours, serde.hash("sha256", table.concat(blocks)))
				end
				assert.equal(ours, row, file.path)
			end
		end
	end,
})
