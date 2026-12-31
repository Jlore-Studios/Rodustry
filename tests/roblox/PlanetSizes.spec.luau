--!strict
-- Rodustry: original file (GPL-3.0).
-- PlanetMap.spec's counts for the map of the planets on a large screen, on a phone's and of Erekir.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local count = require("../../tools/planet/count")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign") :: any
local screens = require("./screens")
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

local function names(by: { [string]: number }): string
	local out = {}
	for name, much in by do
		table.insert(out, string.format("%s %.1f", name, much))
	end
	table.sort(out)
	return table.concat(out, ", ")
end

-- The map on a screen of that size. fine: how many pixels the atmosphere's picture has a side once the camera
-- stands, and moved: while it moves.
local function sized(width: number, height: number, fine: number, moved: number): () -> ()
	return screens.playing("window", function(it)
		local map = count.open(it, width, height)
		assert.truthy(map.rest() < 1000, "it never comes to rest")
		local air = map.scene.pictures[1]
		assert.equal(air.size, fine)
		for kind, most in { turned = 40, zoomed = 35 } :: { [any]: number } do
			local told = map.frames(kind, 40)
			assert.truthy(told.told <= most, `{kind}: {told.told} of {most} told a frame: {names(told.by)}`)
			assert.truthy(told.vertices <= 100, `{kind}: {told.vertices} vertices a frame`)
			assert.truthy(told.mostVertices <= count.FEW, `{kind}: {told.mostVertices} vertices in one frame`)
			assert.truthy(told.quiet >= 70, `{kind}: none in {told.quiet}% of frames only`)
			assert.equal(told.by["EditableMesh:AddTriangle"], nil)
		end
		-- The finer one would take too long for a picture that is to follow the camera.
		map.frames("turned", 140)
		assert.equal(air.size, moved)
		map.rest()
		assert.equal(air.size, fine)
	end)
end

return keep({ Core, OwnedCampaign, Vars, Time, FileSystem }, {
	["on a large screen it is told as little, and the atmosphere is finer once it stands"] = sized(
		2560,
		1440,
		256,
		128
	),

	["on a phone's it is told as little too"] = sized(812, 375, 64, 64),

	["what pulses on Erekir is told by itself, in a mesh of its own"] = screens.playing("window", function(it)
		local map = count.open(it, 1140, 520, "erekir")
		assert.truthy(map.rest() < 1000, "it never comes to rest")
		-- It was 590 vertices in a frame that stands, and 470 in one that is turned.
		for kind, most in { standing = 400, turned = 150, zoomed = 150 } :: { [any]: number } do
			local told = map.frames(kind, 60)
			assert.truthy(told.told <= 25, `{kind}: {told.told} told a frame: {names(told.by)}`)
			assert.truthy(told.vertices <= most, `{kind}: {told.vertices} vertices a frame`)
			assert.truthy((told.by["EditableMesh:SetColor"] or 0) > 0.5, `{kind}: nothing pulses`)
			map.rest()
		end
	end),

	["with everything researched no mesh is made anew for what pulses"] = screens.playing("window", function(it)
		local map = count.open(it, 1140, 520, "all")
		assert.truthy(map.rest() < 1000, "it never comes to rest")
		-- More than are taken for another planet's.
		local surface = map.scene.surface
		assert.truthy(surface.pulsing > 40, `{surface.pulsing} pulse`)
		-- What is under the pointer is another sector every few frames as it is turned, and that one doesn't pulse. It was a new mesh in each frame,
		-- with 1,900 vertices told while it turned and 2,800 while it stood.
		for kind, most in { standing = 2000, turned = 900, zoomed = 400 } :: { [any]: number } do
			local told = map.frames(kind, 60)
			for _, name in { "EditableMesh:AddTriangle", "EditableMesh:AddVertex", "EditableMesh:Destroy" } do
				assert.equal(told.by[name], nil, `{kind}: {name}`)
			end
			assert.truthy(told.vertices <= most, `{kind}: {told.vertices} vertices a frame`)
			map.rest()
		end
	end),
})
