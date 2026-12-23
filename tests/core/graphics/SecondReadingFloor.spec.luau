--!strict
-- Rodustry: original file (GPL-3.0).
-- FloorRenderer (src/core/graphics/FloorRenderer.luau) next to its Java, a second time: which chunks a camera whose edge
-- is a chunk's shows, by world-reading.json (tools/extract/VectorsWorldReading.java), and what loading a world logs.
local assert = require("../../assert")
local Core: any = require("../../../src/core/arc/Core")
local FloorRenderer = require("../../../src/core/graphics/FloorRenderer")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local Log = require("../../../src/core/arc/util/Log")
local Num = require("../../../src/core/java/Num")
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Camera = require("../../../src/core/arc/graphics/Camera")
local Vars: any = require("../../../src/core/Vars")

local cameras: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/world-reading.json")).floorRange

local f32 = Num.f32
local CHUNKS = 8

local function newFloor(): any
	local floor: any
	listeners.capture(function()
		floor = FloorRenderer.new()
	end)
	return floor
end

return keep({ Core, Vars, Log }, {
	["the chunks on screen are the ones Java's floats give"] = function()
		local floor = newFloor()
		floor.cache, floor.dirty = {}, {}
		for x = 1, CHUNKS do
			floor.cache[x], floor.dirty[x] = {}, {}
			for y = 1, CHUNKS do
				-- A mesh that is on screen wherever the camera is, so that only the range decides.
				floor.cache[x][y] = {
					{
						x = x - 1,
						y = y - 1,
						bounds = {
							overlaps = function()
								return true
							end,
						},
					},
				}
				floor.dirty[x][y] = false
			end
		end
		local layer: any = { id = 0, liquid = false }
		function layer.begin() end
		function layer.end_() end

		local got: any
		local batch: any = {}
		function batch.call(_self: any, mesh: any)
			got = {
				minx = math.min(got.minx, mesh.x),
				maxx = math.max(got.maxx, mesh.x),
				miny = math.min(got.miny, mesh.y),
				maxy = math.max(got.maxy, mesh.y),
			}
		end
		Core.batch = batch
		Core.camera = Camera.new()

		local failures = {}
		for i, case in cameras do
			local place, size = f32(case[1]), f32(case[2])
			-- maxx is the last chunk's, or past the end.
			local min, max = case[3], math.min(case[4], CHUNKS - 1)
			got = { minx = math.huge, maxx = -1, miny = math.huge, maxy = -1 }
			Core.camera.position:set(place, place)
			Core.camera:resize(size, size)
			floor:drawLayer(layer)
			if got.minx ~= min or got.maxx ~= max or got.miny ~= min or got.maxy ~= max then
				table.insert(
					failures,
					`camera {i}: {got.minx} to {got.maxx}, {got.miny} to {got.maxy}, Java {min} to {max}`
				)
			end
		end
		assert.equal(#cameras > 40, true)
		assert.none(failures, "differ from Java")
	end,

	["loading a world logs how long its mesh took"] = function()
		local floor = newFloor()
		local atlas = TextureAtlas.new()
		atlas:addRegion("error", Texture.new("error", 32, 32), 0, 0, 32, 32)
		atlas:setErrorRegion("error")
		Core.atlas = atlas
		Vars.world = {
			width = function()
				return 0
			end,
			height = function()
				return 0
			end,
		}
		local lines = {}
		Log.level = Log.LogLevel.debug
		Log.logger = function(level: any, text: string)
			table.insert(lines, `{level.name}: {text}`)
		end
		floor:reload()
		assert.equal(#lines, 1)
		assert.equal(string.match(lines[1], "^debug: Generated world mesh: [%d%.]+ms$") ~= nil, true, lines[1])
	end,
})
