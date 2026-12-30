--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map of the planets tells Roblox in a frame (tools/planet): next to nothing as it is turned or zoomed, where it was 2,000 properties and
-- methods, less as it stands, and its first frames share the work of its meshes. These are counts, the same on every machine.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local count = require("../../tools/planet/count")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local screens = require("./screens")
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDTH, HEIGHT = 1140, 520

local function names(by: { [string]: number }): string
	local out = {}
	for name, much in by do
		table.insert(out, string.format("%s %.1f", name, much))
	end
	table.sort(out)
	return table.concat(out, ", ")
end

return keep({ Core, Vars, Time, FileSystem }, {
	["a map that is turned moves the camera, and what lies on the planets stays"] = screens.playing(
		"window",
		function(it)
			local map = count.open(it, WIDTH, HEIGHT)
			-- Reading and making the meshes takes many frames, and none of them much. Before, one had 12,695.
			local first = map.opening(90)
			for n, frame in first do
				assert.truthy(frame.told < 7000, `frame {n} was told {frame.told}: {names(frame.by)}`)
			end
			-- The first shows the sky and the sectors' icons, and makes nothing.
			assert.equal(first[1].by["EditableMesh:AddTriangle"], nil)
			assert.truthy(first[1].told < 600, `the first was told {first[1].told}: {names(first[1].by)}`)
			assert.truthy(map.rest() < 1000, "it never comes to rest")

			for kind, most in { turned = 60, zoomed = 45, standing = 30 } :: { [any]: number } do
				local told = map.frames(kind, 40)
				assert.truthy(told.told <= most, `{kind}: {told.told} of {most} told a frame: {names(told.by)}`)
				assert.truthy(told.objects <= 30, `{kind}: {told.objects} objects a frame`)
				assert.equal(told.by["EditableMesh:AddTriangle"], nil)
				map.rest()
			end
		end
	),
})
